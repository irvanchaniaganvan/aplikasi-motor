import '../entities/maintenance_component.dart';
import '../entities/maintenance_motor_catalog.dart';

List<MaintenanceComponent> filterPartsForMotor({
  required List<MaintenanceComponent> parts,
  required MaintenanceMotor motor,
}) {
  return parts
      .where((part) {
        if (!motor.parts.contains(part.id)) {
          return false;
        }
        final isCvtPart = const {
          'oli-gardan',
          'v-belt',
          'roller',
          'pulley',
        }.contains(part.id);
        if (isCvtPart &&
            motor.transmission != 'TODO_VERIFY' &&
            !const {'matic', 'cvt_matic'}.contains(motor.transmission)) {
          return false;
        }
        if (part.id == 'rantai-gear-set' &&
            motor.transmission != 'TODO_VERIFY' &&
            !const {'semi_manual', 'manual'}.contains(motor.transmission)) {
          return false;
        }
        if (part.id == 'coolant' && motor.cooling != 'cair') {
          return false;
        }
        return true;
      })
      .toList(growable: false);
}

/// Menyaring komponen sesuai jenis motor, pendingin, dan rem depan.
///
/// Nilai yang belum diisi pada profil tidak memfilter komponen, supaya
/// pengguna lama tetap bisa melihat jadwal sampai profilnya dilengkapi.
List<MaintenanceComponent> filterMaintenanceComponents({
  required List<MaintenanceComponent> components,
  String? motorType,
  String? cooling,
  String? frontBrake,
  String? transmission,
}) {
  return components
      .where((component) {
        final matchesType =
            motorType == null ||
            component.appliesTo.isEmpty ||
            component.appliesTo.contains('semua') ||
            component.appliesTo.contains(motorType);
        if (!matchesType) return false;

        final isCvtPart = const {
          'oli-gardan',
          'v-belt',
          'roller',
          'pulley',
        }.contains(component.id);
        if (transmission != null &&
            isCvtPart &&
            !const {'matic', 'cvt_matic'}.contains(transmission)) {
          return false;
        }
        if (transmission != null &&
            component.id == 'rantai-gear-set' &&
            !const {'semi_manual', 'manual'}.contains(transmission)) {
          return false;
        }

        return switch (component.requirement) {
          null => true,
          'pendingin_cair' => cooling == 'cair',
          'rem_cakram' => frontBrake == null || frontBrake == 'cakram',
          _ => false,
        };
      })
      .toList(growable: false);
}
