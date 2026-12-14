import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../maintenance/domain/entities/motor_data.dart';
import '../../domain/entities/driver_motor_profile.dart';

class CloudVehicleBackupResult {
  const CloudVehicleBackupResult({
    required this.uploaded,
    required this.alreadyInCloud,
  });

  final int uploaded;
  final int alreadyInCloud;
}

class CloudVehicleRestoreResult {
  const CloudVehicleRestoreResult({
    required this.restored,
    required this.alreadyOnDevice,
  });

  final List<CloudVehicleBackupRecord> restored;
  final int alreadyOnDevice;
}

class CloudVehicleSyncResult {
  const CloudVehicleSyncResult({
    required this.importedRecords,
    required this.uploaded,
    required this.conflicts,
  });

  final List<CloudVehicleBackupRecord> importedRecords;
  int get imported => importedRecords.length;
  final int uploaded;
  final int conflicts;
}

class CloudVehicleBackupRecord {
  const CloudVehicleBackupRecord({
    required this.profile,
    required this.maintenance,
  });

  final DriverMotorProfile profile;
  final MotorData? maintenance;
}

/// Creates cloud backups without updating rows already owned by this user.
class CloudVehicleBackupService {
  CloudVehicleBackupService(this._client);

  final SupabaseClient _client;

  /// Merges records that exist on only one side; equal IDs with different
  /// content are reported, never overwritten in either direction.
  Future<CloudVehicleSyncResult> syncMissingRecords({
    required List<DriverMotorProfile> localVehicles,
    required Future<MotorData?> Function(String vehicleId) loadMaintenance,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('Masuk ke akun Rawatin sebelum menyinkronkan data.');
    }

    final rows = await _client
        .from('vehicles')
        .select('local_id, profile, maintenance')
        .eq('user_id', userId);
    final cloudById = <String, Map<String, dynamic>>{
      for (final row in rows)
        if (row['local_id'] is String) row['local_id'] as String: row,
    };
    final localById = {
      for (final vehicle in localVehicles) vehicle.id: vehicle,
    };
    final cloudOnly = <CloudVehicleBackupRecord>[];
    final localOnly = <DriverMotorProfile>[];
    var conflicts = 0;

    for (final vehicle in localVehicles) {
      final cloudRow = cloudById.remove(vehicle.id);
      if (cloudRow == null) {
        localOnly.add(vehicle);
        continue;
      }
      final cloudRecord = cloudBackupRecordFromJson(cloudRow);
      final localMaintenance = await loadMaintenance(vehicle.id);
      if (!cloudBackupJsonEquals(
            profileForCloudBackup(vehicle),
            profileForCloudBackup(cloudRecord.profile),
          ) ||
          !cloudBackupJsonEquals(
            maintenanceForCloudBackup(localMaintenance),
            maintenanceForCloudBackup(cloudRecord.maintenance),
          )) {
        conflicts++;
      }
    }

    for (final entry in cloudById.entries) {
      if (!localById.containsKey(entry.key)) {
        cloudOnly.add(cloudBackupRecordFromJson(entry.value));
      }
    }

    // Inserts only missing rows. Existing cloud data is deliberately immutable
    // in this automatic flow until conflict resolution is designed.
    if (localOnly.isNotEmpty) {
      await backup(vehicles: localOnly, loadMaintenance: loadMaintenance);
    }

    return CloudVehicleSyncResult(
      importedRecords: cloudOnly,
      uploaded: localOnly.length,
      conflicts: conflicts,
    );
  }

  Future<CloudVehicleBackupResult> backup({
    required List<DriverMotorProfile> vehicles,
    required Future<MotorData?> Function(String vehicleId) loadMaintenance,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('Masuk ke akun Rawatin sebelum membuat cadangan.');
    }

    final existingRows = await _client
        .from('vehicles')
        .select('local_id')
        .eq('user_id', userId);
    final existingIds = existingRows
        .map((row) => row['local_id'])
        .whereType<String>()
        .toSet();
    final missing = vehicles
        .where((vehicle) => !existingIds.contains(vehicle.id))
        .toList(growable: false);

    if (missing.isNotEmpty) {
      final rows = <Map<String, Object?>>[];
      for (final vehicle in missing) {
        final maintenance = await loadMaintenance(vehicle.id);
        rows.add({
          'user_id': userId,
          'local_id': vehicle.id,
          'profile': profileForCloudBackup(vehicle),
          'maintenance': maintenanceForCloudBackup(maintenance),
        });
      }

      // Ignore duplicate keys to make retries/races safe; never update a row.
      await _client
          .from('vehicles')
          .upsert(rows, onConflict: 'user_id,local_id', ignoreDuplicates: true);
    }

    return CloudVehicleBackupResult(
      uploaded: missing.length,
      alreadyInCloud: vehicles.length - missing.length,
    );
  }

  Future<CloudVehicleRestoreResult> restore({
    required Set<String> localVehicleIds,
  }) async {
    if (_client.auth.currentUser?.id == null) {
      throw StateError('Masuk ke akun Rawatin sebelum memulihkan cadangan.');
    }
    final rows = await _client
        .from('vehicles')
        .select('local_id, profile, maintenance');
    final restored = <CloudVehicleBackupRecord>[];
    var alreadyOnDevice = 0;
    for (final row in rows) {
      final localId = row['local_id'];
      if (localId is! String || localId.isEmpty) {
        throw const FormatException('ID kendaraan cloud tidak valid.');
      }
      if (localVehicleIds.contains(localId)) {
        alreadyOnDevice++;
        continue;
      }
      restored.add(cloudBackupRecordFromJson(row));
    }
    return CloudVehicleRestoreResult(
      restored: restored,
      alreadyOnDevice: alreadyOnDevice,
    );
  }
}

bool cloudBackupJsonEquals(Object? left, Object? right) =>
    jsonEncode(_canonicalize(left)) == jsonEncode(_canonicalize(right));

Object? _canonicalize(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return {for (final key in keys) key: _canonicalize(value[key])};
  }
  if (value is List) return value.map(_canonicalize).toList(growable: false);
  return value;
}

CloudVehicleBackupRecord cloudBackupRecordFromJson(Map<String, dynamic> row) {
  final localId = row['local_id'];
  final rawProfile = row['profile'];
  final rawMaintenance = row['maintenance'];
  if (localId is! String || localId.isEmpty || rawProfile is! Map) {
    throw const FormatException('Profil kendaraan cloud tidak valid.');
  }
  final profileJson = Map<String, dynamic>.from(rawProfile);
  profileJson['id'] = localId;
  // Paths reference files on the old device and must never be restored.
  profileJson.remove('photoPath');
  final maintenance = rawMaintenance == null
      ? null
      : rawMaintenance is Map
      ? _maintenanceFromCloudBackup(Map<String, dynamic>.from(rawMaintenance))
      : throw const FormatException('Data perawatan cloud tidak valid.');
  return CloudVehicleBackupRecord(
    profile: profileFromCloudBackup(profileJson),
    maintenance: maintenance,
  );
}

MotorData _maintenanceFromCloudBackup(Map<String, dynamic> json) {
  final rawHistory = json['serviceHistory'];
  if (rawHistory is List) {
    json['serviceHistory'] = rawHistory
        .map((item) {
          if (item is! Map) {
            throw const FormatException('Riwayat servis cloud tidak valid.');
          }
          final record = Map<String, dynamic>.from(item);
          record.remove('receiptPath');
          return record;
        })
        .toList(growable: false);
  }
  return MotorData.fromJson(json);
}

DriverMotorProfile profileFromCloudBackup(Map<String, dynamic> json) {
  if (json['driverName'] is! String ||
      json['brand'] is! String ||
      json['model'] is! String ||
      json['year'] is! int) {
    throw const FormatException('Profil kendaraan cloud tidak lengkap.');
  }
  final purchaseDateRaw = json['purchaseDate'];
  final purchaseDate = purchaseDateRaw is String
      ? DateTime.tryParse(purchaseDateRaw)
      : null;
  if (purchaseDateRaw != null && purchaseDate == null) {
    throw const FormatException('Tanggal pembelian cloud tidak valid.');
  }
  return DriverMotorProfile(
    id: json['id'] as String,
    driverName: json['driverName'] as String,
    brand: json['brand'] as String,
    model: json['model'] as String,
    year: json['year'] as int,
    motorType: json['motorType'] as String?,
    cooling: json['cooling'] as String?,
    frontBrake: json['frontBrake'] as String?,
    rearBrake: json['rearBrake'] as String?,
    brakeSystem: json['brakeSystem'] as String?,
    motorVariant: json['motorVariant'] as String?,
    maintenanceMotorId: json['maintenanceMotorId'] as String?,
    transmission: json['transmission'] as String?,
    nickname: json['nickname'] as String?,
    purchaseDate: purchaseDate,
  );
}

Map<String, Object?> profileForCloudBackup(DriverMotorProfile profile) => {
  'id': profile.id,
  'driverName': profile.driverName,
  'brand': profile.brand,
  'model': profile.model,
  'year': profile.year,
  'motorType': profile.motorType,
  'cooling': profile.cooling,
  'frontBrake': profile.frontBrake,
  'rearBrake': profile.rearBrake,
  'brakeSystem': profile.brakeSystem,
  'motorVariant': profile.motorVariant,
  'maintenanceMotorId': profile.maintenanceMotorId,
  'transmission': profile.transmission,
  'nickname': profile.nickname,
  'purchaseDate': profile.purchaseDate?.toIso8601String(),
};

Map<String, Object?>? maintenanceForCloudBackup(MotorData? data) {
  if (data == null) return null;
  final json = Map<String, Object?>.from(data.toJson());
  json['serviceHistory'] = data.serviceHistory
      .map((record) {
        final item = Map<String, Object?>.from(record.toJson());
        item.remove('receiptPath');
        return item;
      })
      .toList(growable: false);
  return json;
}
