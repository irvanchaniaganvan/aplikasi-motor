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

/// Creates cloud backups without updating rows already owned by this user.
class CloudVehicleBackupService {
  CloudVehicleBackupService(this._client);

  final SupabaseClient _client;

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
