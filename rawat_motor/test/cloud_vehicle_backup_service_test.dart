import 'package:flutter_test/flutter_test.dart';
import 'package:rawatin/features/maintenance/domain/entities/motor_data.dart';
import 'package:rawatin/features/maintenance/domain/entities/service_record.dart';
import 'package:rawatin/features/profile/data/services/cloud_vehicle_backup_service.dart';
import 'package:rawatin/features/profile/data/services/cloud_attachment_service.dart';
import 'package:rawatin/features/profile/data/repositories/local_profile_repository.dart';
import 'package:rawatin/features/profile/domain/entities/driver_motor_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  test('metadata lampiran privat membaca jenis file yang dikenal', () {
    final attachment = CloudAttachment.fromJson({
      'local_id': 'vehicle-1',
      'attachment_type': 'vehicle_photo',
      'attachment_key': 'profile_photo',
      'object_path': 'user-1/vehicle-1/vehiclePhoto/profile_photo.jpg',
      'content_type': 'image/jpeg',
    });

    expect(attachment.type, CloudAttachmentType.vehiclePhoto);
    expect(attachment.vehicleId, 'vehicle-1');
    expect(
      () => CloudAttachment.fromJson({
        'local_id': 'vehicle-1',
        'attachment_type': 'unknown',
        'attachment_key': 'x',
        'object_path': 'x',
        'content_type': 'image/jpeg',
      }),
      throwsFormatException,
    );
  });

  test('profil untuk cloud tidak menyertakan path foto lokal', () {
    final profile = DriverMotorProfile(
      id: 'vehicle-1',
      driverName: 'Irvan',
      brand: 'Honda',
      model: 'BeAT',
      year: 2024,
      photoPath: r'C:\private\motor.png',
    );

    final json = profileForCloudBackup(profile);

    expect(json['id'], 'vehicle-1');
    expect(json.containsKey('photoPath'), isFalse);
  });

  test(
    'maintenance cloud menyertakan catatan namun menghapus path nota lokal',
    () {
      final data = MotorData(
        currentOdometer: 12000,
        lastOilOdometer: 10000,
        oilInterval: 3000,
        serviceHistory: [
          ServiceRecord(
            date: DateTime(2026, 1, 1),
            odometer: 10000,
            item: 'Oli mesin',
            receiptPath: r'C:\private\receipt.jpg',
          ),
        ],
      );

      final json = maintenanceForCloudBackup(data)!;
      final record = (json['serviceHistory'] as List).single as Map;

      expect(json['currentOdometer'], 12000);
      expect(record['item'], 'Oli mesin');
      expect(record.containsKey('receiptPath'), isFalse);
    },
  );

  test('maintenance kosong tetap null', () {
    expect(maintenanceForCloudBackup(null), isNull);
  });

  test('serialisasi cloud stabil untuk perbandingan konflik', () {
    final first = profileForCloudBackup(
      const DriverMotorProfile(
        id: 'vehicle-1',
        driverName: 'Irvan',
        brand: 'Honda',
        model: 'BeAT',
        year: 2024,
      ),
    );
    final reordered = <String, Object?>{};
    for (final key in first.keys.toList().reversed) {
      reordered[key] = first[key];
    }

    expect(cloudBackupJsonEquals(first, reordered), isTrue);
    reordered['year'] = 2025;
    expect(cloudBackupJsonEquals(first, reordered), isFalse);
  });

  test('cloud JSON memulihkan profil dan mengabaikan path file lokal', () {
    final record = cloudBackupRecordFromJson({
      'local_id': 'vehicle-cloud-1',
      'profile': {
        'id': 'stale-id',
        'driverName': 'Irvan',
        'brand': 'Yamaha',
        'model': 'Gear',
        'year': 2024,
        'photoPath': r'C:\old-device\photo.png',
      },
      'maintenance': {
        'currentOdometer': 12000,
        'lastOilOdometer': 10000,
        'oilInterval': 3000,
        'serviceHistory': [
          {
            'date': '2026-01-01T00:00:00.000',
            'odometer': 10000,
            'item': 'Oli mesin',
            'receiptPath': r'C:\old-device\receipt.png',
          },
        ],
      },
    });

    expect(record.profile.id, 'vehicle-cloud-1');
    expect(record.profile.photoPath, isNull);
    expect(record.maintenance!.currentOdometer, 12000);
    expect(record.maintenance!.serviceHistory.single.receiptPath, isNull);
  });

  test('cloud JSON invalid ditolak agar tidak menulis profil parsial', () {
    expect(
      () => cloudBackupRecordFromJson({
        'local_id': 'vehicle-bad',
        'profile': {'driverName': 'Irvan'},
        'maintenance': null,
      }),
      throwsFormatException,
    );
  });

  test(
    'import menambahkan profil baru tanpa menimpa profil lokal yang sama',
    () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData({
            'rawatin.profiles.v1': '[{"id":"vehicle-local","driverName":"Nama lokal","brand":"Honda","model":"BeAT","year":2022}]',
            'rawatin.selected_profile.v1': 'vehicle-local',
          });
      final repository = LocalProfileRepository(SharedPreferencesAsync());

      final vehicles = await repository.importVehiclesIfMissing([
        const DriverMotorProfile(
          id: 'vehicle-local',
          driverName: 'Nama dari cloud',
          brand: 'Yamaha',
          model: 'Gear',
          year: 2025,
        ),
        const DriverMotorProfile(
          id: 'vehicle-new',
          driverName: 'Irvan',
          brand: 'Yamaha',
          model: 'Gear',
          year: 2024,
        ),
      ]);

      expect(vehicles, hasLength(2));
      expect(
        vehicles
            .firstWhere((vehicle) => vehicle.id == 'vehicle-local')
            .driverName,
        'Nama lokal',
      );
      expect(await repository.loadSelectedProfileId(), 'vehicle-local');
      expect(vehicles.any((vehicle) => vehicle.id == 'vehicle-new'), isTrue);
    },
  );
}
