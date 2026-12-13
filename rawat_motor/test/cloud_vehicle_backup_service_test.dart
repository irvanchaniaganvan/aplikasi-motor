import 'package:flutter_test/flutter_test.dart';
import 'package:rawatin/features/maintenance/domain/entities/motor_data.dart';
import 'package:rawatin/features/maintenance/domain/entities/service_record.dart';
import 'package:rawatin/features/profile/data/services/cloud_vehicle_backup_service.dart';
import 'package:rawatin/features/profile/domain/entities/driver_motor_profile.dart';

void main() {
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
}
