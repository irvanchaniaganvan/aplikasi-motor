import 'package:flutter/material.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rawatin/main.dart' show ManageVehiclesDialog;
import 'package:rawatin/features/maintenance/domain/entities/maintenance_component.dart';
import 'package:rawatin/features/maintenance/domain/entities/maintenance_catalog.dart';
import 'package:rawatin/features/maintenance/domain/entities/motor_data.dart';
import 'package:rawatin/features/maintenance/domain/entities/service_record.dart';
import 'package:rawatin/features/maintenance/domain/entities/maintenance_motor_catalog.dart';
import 'package:rawatin/features/maintenance/domain/services/component_schedule_calculator.dart';
import 'package:rawatin/features/maintenance/domain/services/component_filter.dart';
import 'package:rawatin/features/maintenance/domain/repositories/motor_data_repository.dart';
import 'package:rawatin/features/maintenance/data/repositories/default_interval_repository.dart';
import 'package:rawatin/features/maintenance/data/services/motor_oil_spec_resolver.dart';
import 'package:rawatin/features/maintenance/domain/services/oil_schedule_calculator.dart';
import 'package:rawatin/features/maintenance/domain/services/record_component_service.dart';
import 'package:rawatin/features/maintenance/presentation/widgets/cost_summary_card.dart';
import 'package:rawatin/features/maintenance/domain/use_cases/load_motor_data.dart';
import 'package:rawatin/features/maintenance/domain/use_cases/save_motor_data.dart';
import 'package:rawatin/features/maintenance/presentation/pages/oil_reminder_page.dart';
import 'package:rawatin/features/maintenance/presentation/pages/history_view.dart';
import 'package:rawatin/features/maintenance/domain/entities/odometer_entry.dart';
import 'package:rawatin/features/trips/domain/entities/trip.dart';
import 'package:rawatin/features/trips/domain/repositories/trip_repository.dart';
import 'package:rawatin/features/maintenance/presentation/widgets/app_shell.dart';
import 'package:rawatin/features/maintenance/presentation/widgets/rawatin_floating_nav_bar.dart';
import 'package:rawatin/features/profile/domain/entities/driver_motor_profile.dart';
import 'package:rawatin/features/profile/domain/entities/motor_model_catalog.dart';
import 'package:rawatin/features/profile/presentation/pages/local_account_page.dart';
import 'package:rawatin/features/profile/presentation/pages/account_profile_page.dart';
import 'package:rawatin/features/profile/data/services/cloud_auth_service.dart';
import 'package:rawatin/features/profile/presentation/pages/profile_setup_page.dart';
import 'package:rawatin/features/profile/data/repositories/local_profile_repository.dart';
import 'package:rawatin/features/maintenance/data/repositories/local_motor_data_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

Future<void> _selectDropdown(
  WidgetTester tester,
  String hint,
  String option,
) async {
  final index = switch (hint) {
    'Pilih jenis motor' => 0,
    'Pilih pendingin' => 1,
    'Pilih rem depan' => 2,
    _ => throw ArgumentError('Dropdown tidak dikenal: $hint'),
  };
  final dropdown = find.byType(DropdownButtonFormField<String>).at(index);
  tester.testTextInput.hide();
  await tester.pumpAndSettle();
  await tester.ensureVisible(dropdown);
  await tester.pumpAndSettle();
  await tester.tap(dropdown);
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

class _MemoryMotorDataRepository implements MotorDataRepository {
  MotorData? data;

  @override
  Future<void> clear() async => data = null;

  @override
  Future<MotorData?> load() async => data;

  @override
  Future<void> save(MotorData value) async => data = value;
}

class _MemoryTripRepository implements TripRepository {
  final List<Trip> trips = [];

  @override
  Future<List<Trip>> load(String vehicleId) async =>
      trips.where((trip) => trip.vehicleId == vehicleId).toList();

  @override
  Future<void> save(Trip trip) async => trips.add(trip);

  @override
  Future<void> delete(String vehicleId, String tripId) async =>
      trips.removeWhere((trip) => trip.id == tripId);
}

void main() {
  test('profil lama dimigrasikan ke koleksi kendaraan', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({
          'profile.driver_name': 'Irvan',
          'profile.motor_brand': 'Honda',
          'profile.motor_model': 'BeAT',
          'profile.motor_year': 2024,
          'profile.motor_type': 'matic',
        });
    final repository = LocalProfileRepository(SharedPreferencesAsync());
    final vehicles = await repository.loadAll();
    expect(vehicles, hasLength(1));
    expect(vehicles.single.id, isNotEmpty);
    expect(vehicles.single.model, 'BeAT');
    expect(await repository.loadSelectedProfileId(), vehicles.single.id);

    await repository.saveVehicle(
      const DriverMotorProfile(
        id: 'vehicle-2',
        driverName: 'Irvan',
        brand: 'Yamaha',
        model: 'Gear 125',
        year: 2025,
        motorType: 'matic',
        cooling: 'udara',
      ),
    );
    final savedVehicles = await repository.loadAll();
    expect(savedVehicles, hasLength(2));
    expect(
      savedVehicles.map((vehicle) => vehicle.model),
      containsAll(['BeAT', 'Gear 125']),
    );
    expect(await repository.loadSelectedProfileId(), 'vehicle-2');
  });

  test('data servis tersimpan terpisah untuk setiap kendaraan', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final first = LocalMotorDataRepository(
      SharedPreferencesAsync(),
      vehicleId: 'one',
    );
    final second = LocalMotorDataRepository(
      SharedPreferencesAsync(),
      vehicleId: 'two',
    );
    await first.save(
      const MotorData(
        currentOdometer: 1000,
        lastOilOdometer: 500,
        oilInterval: 3000,
      ),
    );
    expect((await second.load()), isNull);
    await second.save(
      const MotorData(
        currentOdometer: 9000,
        lastOilOdometer: 8500,
        oilInterval: 4000,
      ),
    );
    expect((await first.load())?.currentOdometer, 1000);
    expect((await second.load())?.currentOdometer, 9000);
  });

  test('jadwal komponen dihitung dari kilometer servis terakhir', () {
    final schedule = const ComponentScheduleCalculator().calculate(
      currentOdometer: 3500,
      intervalKm: 3000,
      lastServicedKm: 1000,
    );
    expect(schedule?.targetKm, 4000);
    expect(schedule?.remainingKm, 500);
    expect(schedule?.status, ComponentScheduleStatus.soon);
  });

  test('komponen tanpa catatan belum punya status jadwal', () {
    final schedule = const ComponentScheduleCalculator().calculate(
      currentOdometer: 5000,
      intervalKm: 3000,
    );
    expect(schedule?.status, ComponentScheduleStatus.noData);
  });

  test(
    'jadwal part memakai tanggal dan kilometer yang lebih dulu jatuh tempo',
    () {
      final schedule = const ComponentScheduleCalculator().calculate(
        currentOdometer: 2000,
        intervalKm: 5000,
        lastServicedKm: 1000,
        intervalMonths: 1,
        lastServicedAt: DateTime(2026, 1, 1),
        today: DateTime(2026, 2, 1),
      );
      expect(schedule?.status, ComponentScheduleStatus.due);
      expect(schedule?.daysRemaining, 0);
    },
  );

  test(
    'migrasi menjaga jadwal oli lama dan memetakannya sebagai oli mesin',
    () {
      final data = MotorData.fromJson({
        'currentOdometer': 12000,
        'lastOilOdometer': 10000,
        'oilInterval': 3000,
        'oilIntervalMonths': 3,
        'lastOilChangeDate': '2026-01-10T00:00:00.000',
      });
      expect(data.lastOilOdometer, 10000);
      expect(data.oilInterval, 3000);
      expect(data.componentStates.single.componentId, 'oli-mesin');
      expect(data.componentStates.single.lastServicedKm, 10000);
    },
  );

  test(
    'servis part hanya reset part terpilih dan log odometer meningkat saja',
    () {
      const data = MotorData(
        currentOdometer: 5000,
        lastOilOdometer: 3000,
        oilInterval: 3000,
        componentStates: [
          ComponentMaintenanceState(
            componentId: 'oli-mesin',
            componentName: 'Oli mesin',
            lastServicedKm: 3000,
          ),
          ComponentMaintenanceState(
            componentId: 'busi',
            componentName: 'Busi',
            lastServicedKm: 1000,
          ),
        ],
      );
      const part = MaintenanceComponent(
        id: 'busi',
        name: 'Busi',
        action: 'ganti',
        intervalKm: 8000,
      );
      final result = const RecordComponentService().record(
        data: data,
        component: part,
        odometer: 4500,
        date: DateTime(2026, 3, 1),
      );
      expect(
        result.componentStates
            .firstWhere((state) => state.componentId == 'oli-mesin')
            .lastServicedKm,
        3000,
      );
      expect(
        result.componentStates
            .firstWhere((state) => state.componentId == 'busi')
            .lastServicedKm,
        4500,
      );
      expect(result.odometerLogs, isEmpty);
      expect(result.serviceHistory.single.item, 'Busi');
    },
  );

  test('filter model menentukan part dari transmisi dan pendingin', () {
    final decoded = MaintenanceMotorCatalog.fromJson(
      jsonDecode(
        File('data/motor/data/maintenance_motor_catalog.json')
            .readAsStringSync(),
      ) as Map<String, dynamic>,
    );
    final parts = [
      const MaintenanceComponent(
        id: 'oli-gardan',
        name: 'Oli gardan',
        action: 'ganti',
        intervalKm: 1,
      ),
      const MaintenanceComponent(
        id: 'v-belt',
        name: 'V-belt',
        action: 'ganti',
        intervalKm: 1,
      ),
      const MaintenanceComponent(
        id: 'roller',
        name: 'Roller',
        action: 'ganti',
        intervalKm: 1,
      ),
      const MaintenanceComponent(
        id: 'rantai-gear-set',
        name: 'Rantai/gear set',
        action: 'ganti',
        intervalKm: 1,
      ),
      const MaintenanceComponent(
        id: 'coolant',
        name: 'Coolant',
        action: 'ganti',
        intervalKm: 1,
      ),
    ];
    final maticCool = MaintenanceMotor(
      id: 'x',
      name: 'x',
      transmission: 'cvt_matic',
      cooling: 'cair',
      parts: parts.map((part) => part.id!).toList(),
    );
    final maticAir = MaintenanceMotor(
      id: 'x',
      name: 'x',
      transmission: 'cvt_matic',
      cooling: 'udara',
      parts: parts.map((part) => part.id!).toList(),
    );
    final manualCool = MaintenanceMotor(
      id: 'x',
      name: 'x',
      transmission: 'manual',
      cooling: 'cair',
      parts: parts.map((part) => part.id!).toList(),
    );
    final semiManual = MaintenanceMotor(
      id: 'x',
      name: 'x',
      transmission: 'semi_manual',
      cooling: 'udara',
      parts: parts.map((part) => part.id!).toList(),
    );
    expect(
      filterPartsForMotor(
        parts: parts,
        motor: maticCool,
      ).map((part) => part.id),
      containsAll(['oli-gardan', 'v-belt', 'roller', 'coolant']),
    );
    expect(
      filterPartsForMotor(
        parts: parts,
        motor: maticCool,
      ).map((part) => part.id),
      isNot(contains('rantai-gear-set')),
    );
    expect(
      filterPartsForMotor(parts: parts, motor: maticAir).map((part) => part.id),
      isNot(contains('coolant')),
    );
    expect(
      filterPartsForMotor(
        parts: parts,
        motor: manualCool,
      ).map((part) => part.id),
      containsAll(['rantai-gear-set', 'coolant']),
    );
    final semiManualParts = filterPartsForMotor(
      parts: parts,
      motor: semiManual,
    ).map((part) => part.id);
    expect(semiManualParts, contains('rantai-gear-set'));
    expect(semiManualParts, isNot(contains('v-belt')));
    expect(semiManualParts, isNot(contains('oli-gardan')));
    expect(decoded.motors, hasLength(6));
    final nmaxTurbo = decoded.motors.singleWhere(
      (motor) => motor.id == 'yamaha-nmax-turbo-yecvt',
    );
    expect(nmaxTurbo.transmission, 'matic');
    expect(nmaxTurbo.cooling, 'cair');
    expect(nmaxTurbo.parts, isNot(contains('roller')));
    expect(nmaxTurbo.parts, contains('oli-gardan'));
    expect(nmaxTurbo.parts, isNot(contains('rantai-gear-set')));

    final nmaxTurboVisible = filterPartsForMotor(
      parts: parts,
      motor: nmaxTurbo,
    ).map((part) => part.id);
    expect(nmaxTurboVisible, containsAll(['oli-gardan', 'v-belt', 'coolant']));
    expect(nmaxTurboVisible, isNot(contains('roller')));
  });

  test('override interval memakai nilai pengguna', () {
    final schedule = const ComponentScheduleCalculator().calculate(
      currentOdometer: 4500,
      intervalKm: 4000,
      lastServicedKm: 1000,
    );
    expect(schedule?.targetKm, 5000);
    expect(schedule?.remainingKm, 500);
    expect(schedule?.status, ComponentScheduleStatus.soon);
  });

  test('jadwal CVT tanpa interval belum dikonfigurasi, bukan aman', () {
    final component = MaintenanceComponent.fromJson({
      'id': 'v-belt',
      'nama': 'V-belt',
      'aksi': 'ganti',
      'intervalKm': 0,
      'intervalKmDariPengguna': true,
      'untuk': ['matic'],
    });
    final schedule = const ComponentScheduleCalculator().calculate(
      currentOdometer: 25000,
      intervalKm: component.intervalKm,
      lastServicedKm: 20000,
    );

    expect(component.userIntervalKmOnly, isTrue);
    expect(schedule, isNull);
  });

  test('penyaringan komponen mengikuti jenis motor dan kondisi motor', () {
    const components = [
      MaintenanceComponent(
        name: 'Oli mesin',
        action: 'ganti',
        intervalKm: 3000,
      ),
      MaintenanceComponent(
        name: 'Oli gardan',
        action: 'ganti',
        intervalKm: 6000,
        appliesTo: ['matic'],
      ),
      MaintenanceComponent(
        name: 'Rantai',
        action: 'ganti',
        intervalKm: 25000,
        appliesTo: ['bebek', 'sport'],
      ),
      MaintenanceComponent(name: 'Kampas rem', action: 'cek', intervalKm: 4000),
      MaintenanceComponent(
        name: 'Minyak rem',
        action: 'ganti',
        intervalKm: 24000,
        requirement: 'rem_cakram',
      ),
      MaintenanceComponent(
        name: 'Coolant',
        action: 'ganti',
        intervalKm: 12000,
        requirement: 'pendingin_cair',
      ),
    ];

    final matic = filterMaintenanceComponents(
      components: components,
      motorType: 'matic',
      cooling: 'cair',
      frontBrake: 'cakram',
    );
    expect(
      matic.map((component) => component.name),
      containsAll([
        'Oli mesin',
        'Oli gardan',
        'Kampas rem',
        'Minyak rem',
        'Coolant',
      ]),
    );
    expect(matic.map((component) => component.name), isNot(contains('Rantai')));

    final bebek = filterMaintenanceComponents(
      components: components,
      motorType: 'bebek',
      cooling: 'udara',
      frontBrake: 'tromol',
    );
    expect(
      bebek.map((component) => component.name),
      containsAll(['Oli mesin', 'Rantai', 'Kampas rem']),
    );
    expect(
      bebek.map((component) => component.name),
      isNot(contains('Oli gardan')),
    );
    expect(
      bebek.map((component) => component.name),
      isNot(contains('Minyak rem')),
    );
    expect(
      bebek.map((component) => component.name),
      isNot(contains('Coolant')),
    );
  });

  test('pendingin oli tidak memunculkan komponen coolant', () {
    const coolantOnly = [
      MaintenanceComponent(
        name: 'Coolant',
        action: 'ganti',
        intervalKm: 12000,
        requirement: 'pendingin_cair',
      ),
    ];
    expect(
      filterMaintenanceComponents(
        components: coolantOnly,
        motorType: 'sport',
        cooling: 'oli',
        frontBrake: null,
      ),
      isEmpty,
    );
    expect(
      filterMaintenanceComponents(
        components: coolantOnly,
        motorType: 'sport',
        cooling: 'cair',
        frontBrake: null,
      ),
      hasLength(1),
    );
    expect(
      filterMaintenanceComponents(
        components: coolantOnly,
        motorType: 'sport',
        cooling: null,
        frontBrake: null,
      ),
      isEmpty,
    );
  });

  test('komponen dengan aksi cek dikenali sebagai pemeriksaan', () {
    const component = MaintenanceComponent(
      name: 'Kampas rem',
      action: 'cek',
      intervalKm: 4000,
    );
    expect(component.isInspection, isTrue);
  });

  testWidgets('katalog interval default dapat dimuat dari asset', (
    tester,
  ) async {
    final catalog = await const DefaultIntervalRepository().load();
    expect(catalog.components, isNotEmpty);
    expect(
      catalog.components.any((component) => component.name == 'Oli mesin'),
      isTrue,
    );
    expect(
      catalog.components.any(
        (component) => component.requirement == 'rem_cakram',
      ),
      isTrue,
    );
    final cvtParts = catalog.components
        .where((component) => component.userIntervalKmOnly)
        .toList();
    expect(
      cvtParts.map((component) => component.id),
      containsAll(['v-belt', 'roller', 'pulley']),
    );
    expect(cvtParts, hasLength(3));
    expect(cvtParts.every((component) => component.intervalKm == 0), isTrue);
    expect(
      cvtParts.every((component) => component.intervalMonths == null),
      isTrue,
    );
    final motors = await const DefaultIntervalRepository().loadMotors();
    expect(
      filterPartsForMotor(
        parts: cvtParts,
        motor: motors.motors.first,
      ).map((component) => component.id),
      containsAll(['v-belt', 'roller', 'pulley']),
    );
  });

  testWidgets('halaman akun membedakan masuk dan buat akun', (tester) async {
    LocalAccountMode? submittedMode;
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAccountPage(
          initialMode: LocalAccountMode.signIn,
          initialEmail: 'irvan@example.com',
          onSubmit: (mode, email, password) async {
            submittedMode = mode;
            return null;
          },
        ),
      ),
    );

    expect(find.text('Selamat datang kembali.'), findsOneWidget);
    expect(find.text('Masuk'), findsWidgets);

    await tester.tap(find.text('Buat akun').first);
    await tester.pumpAndSettle();
    expect(find.text('Buat akun baru.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(1), '1234');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Buat akun'));
    await tester.tap(find.widgetWithText(FilledButton, 'Buat akun'));
    await tester.pumpAndSettle();

    expect(submittedMode, LocalAccountMode.create);
  });

  testWidgets('kata sandi akun dapat ditampilkan dan disembunyikan', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAccountPage(
          initialEmail: 'irvan@example.com',
          onSubmit: (mode, email, password) async => null,
        ),
      ),
    );

    EditableText passwordEditor() => tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const ValueKey('account-password-input')),
        matching: find.byType(EditableText),
      ),
    );
    expect(passwordEditor().obscureText, isTrue);

    await tester.tap(
      find.byKey(const ValueKey('toggle-account-password-visibility')),
    );
    await tester.pumpAndSettle();
    expect(passwordEditor().obscureText, isFalse);

    await tester.tap(
      find.byKey(const ValueKey('toggle-account-password-visibility')),
    );
    await tester.pumpAndSettle();
    expect(passwordEditor().obscureText, isTrue);
  });

  testWidgets('halaman akun tetap bisa digulir pada layar pendek', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 520);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAccountPage(
          initialEmail: 'irvan@example.com',
          onSubmit: (mode, email, password) async => null,
        ),
      ),
    );
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(
      find.textContaining('Mode demo: akun dan data hanya tersimpan'),
    );
  });

  testWidgets('halaman akun menampilkan error dan mencegah submit ganda', (
    tester,
  ) async {
    final completer = Completer<String?>();
    var submitCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAccountPage(
          initialEmail: 'irvan@example.com',
          onSubmit: (mode, email, password) {
            submitCount++;
            return completer.future;
          },
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('account-password-input')),
      'sandi123',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pump();
    expect(find.text('Memproses…'), findsOneWidget);
    expect(submitCount, 1);

    await tester.tap(find.text('Memproses…'));
    await tester.pump();
    expect(submitCount, 1);

    completer.complete('Email atau kata sandi tidak cocok.');
    await tester.pumpAndSettle();
    expect(find.text('Email atau kata sandi tidak cocok.'), findsOneWidget);
  });

  testWidgets('halaman akun cloud menjelaskan login lintas perangkat', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAccountPage(
          cloudAuthEnabled: true,
          initialMode: LocalAccountMode.create,
          onSubmit: (mode, email, password) async => null,
        ),
      ),
    );

    expect(
      find.text('Buat akun Rawatin untuk masuk dari perangkat lain.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Konfirmasi email mungkin diperlukan.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Kendaraan dan perawatan disinkronkan saat login.'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Foto dan nota hanya diunggah setelah persetujuanmu.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('halaman masuk cloud menampilkan fitur lupa kata sandi', (
    tester,
  ) async {
    String? submittedRecoveryLink;
    String? submittedNewPassword;
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAccountPage(
          cloudAuthEnabled: true,
          initialMode: LocalAccountMode.signIn,
          initialEmail: 'irvan@example.com',
          onSubmit: (mode, email, password) async => null,
          onRequestPasswordReset: (email) async => null,
          onCompletePasswordReset: (email, recoveryLink, newPassword) async {
            submittedRecoveryLink = recoveryLink;
            submittedNewPassword = newPassword;
            return null;
          },
        ),
      ),
    );

    expect(find.text('Lupa kata sandi?'), findsOneWidget);
    await tester.tap(find.text('Lupa kata sandi?'));
    await tester.pumpAndSettle();
    expect(find.text('Atur ulang kata sandi'), findsOneWidget);
    expect(find.text('Kirim tautan'), findsOneWidget);

    await tester.tap(find.text('Kirim tautan'));
    await tester.pumpAndSettle();
    expect(find.text('Tautan reset dari email atau browser'), findsOneWidget);
    expect(find.text('Kata sandi baru'), findsOneWidget);

    const recoveryLink =
        'https://aqrsdwwobvmivoceoplk.supabase.co/auth/v1/verify?token_hash=test&type=recovery';
    await tester.enterText(
      find.byKey(const ValueKey('recovery-link-input')),
      recoveryLink,
    );
    await tester.enterText(
      find.byKey(const ValueKey('recovery-new-password-input')),
      'sandiBaru123!',
    );
    await tester.tap(find.text('Simpan kata sandi baru'));
    await tester.pumpAndSettle();

    expect(submittedRecoveryLink, recoveryLink);
    expect(submittedNewPassword, 'sandiBaru123!');
    expect(
      find.text(
        'Kata sandi berhasil diubah. Silakan masuk dengan kata sandi baru.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('halaman akun cloud menawarkan login Google dan Apple', (
    tester,
  ) async {
    final selectedProviders = <CloudIdentityProvider>[];
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAccountPage(
          cloudAuthEnabled: true,
          onSubmit: (mode, email, password) async => null,
          onOAuthSignIn: (provider) async {
            selectedProviders.add(provider);
            return null;
          },
        ),
      ),
    );

    expect(find.text('Lanjutkan dengan Google'), findsOneWidget);
    expect(find.text('Lanjutkan dengan Apple'), findsOneWidget);
    await tester.ensureVisible(find.text('Lanjutkan dengan Google'));
    await tester.tap(find.text('Lanjutkan dengan Google'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lanjutkan dengan Apple'));
    await tester.tap(find.text('Lanjutkan dengan Apple'));
    await tester.pumpAndSettle();

    expect(selectedProviders, [
      CloudIdentityProvider.google,
      CloudIdentityProvider.apple,
    ]);
  });

  testWidgets('halaman Profil & akun menampilkan email dan status provider', (
    tester,
  ) async {
    var linkedGoogle = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AccountProfilePage(
          email: 'irvanchaniagan11@gmail.com',
          displayName: 'Irvan',
          emailVerified: true,
          googleConnected: false,
          appleConnected: true,
          googleEmail: null,
          appleEmail: 'private@appleid.com',
          supportsGoogle: true,
          supportsApple: true,
          passwordSignInAvailable: true,
          signInMethodCount: 2,
          onLinkGoogle: () async {
            linkedGoogle = true;
            return true;
          },
          onUnlinkGoogle: () async => true,
          onUnlinkApple: () async => true,
          onSaveDisplayName: (_) async => true,
          onChangePassword: (_) async => true,
          onSignOut: () async => true,
          onReauthenticate: (_) async => true,
          onLinkApple: () async {
            return false;
          },
        ),
      ),
    );

    expect(find.text('irvanchaniagan11@gmail.com'), findsNWidgets(2));
    expect(find.text('Terhubung'), findsOneWidget);
    expect(find.text('Belum terhubung'), findsOneWidget);
    expect(find.text('Hubungkan'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -420));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Hubungkan'));
    await tester.pumpAndSettle();
    expect(linkedGoogle, isTrue);
    expect(find.text('Terhubung'), findsNWidgets(2));
  });

  testWidgets('Profil & akun memakai hero gelap dan identitas akun aktif', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AccountProfilePage(
          email: 'irvan@example.com',
          displayName: 'Irvan Chaniagan',
          emailVerified: true,
        ),
      ),
    );

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
    expect(scaffold.backgroundColor, const Color(0xFF101114));
    expect(find.text('Halo, Irvan Chaniagan'), findsOneWidget);
    expect(find.text('irvan@example.com'), findsNWidgets(2));
    expect(find.text('Email terverifikasi'), findsOneWidget);
    expect(find.text('Ubah nama'), findsOneWidget);
  });

  testWidgets('hero profil menyesuaikan avatar di viewport sempit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: AccountProfilePage(
          email: 'pengendara@example.com',
          displayName: 'Pengendara',
        ),
      ),
    );

    expect(tester.getSize(find.byType(ListView)).width, 320);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is SizedBox && widget.width == 96 && widget.height == 96,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('panel privasi gelap tetap menampilkan aksi tautan', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: AccountProfilePage(email: 'akun@example.com')),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -1800));
    await tester.pumpAndSettle();
    expect(find.text('Kebijakan Privasi'), findsOneWidget);
    expect(find.text('Ketentuan Layanan'), findsOneWidget);
    expect(find.text('Tautan belum dikonfigurasi'), findsNWidgets(2));
  });

  testWidgets('avatar menjelaskan kustomisasi foto yang belum tersedia', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AccountProfilePage(
          email: 'akun@example.com',
          displayName: 'Pengguna Rawatin',
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Informasi foto profil'));
    await tester.pumpAndSettle();
    expect(find.text('Foto profil'), findsOneWidget);
    expect(find.textContaining('belum dapat diubah'), findsOneWidget);
  });

  testWidgets('edit nama profil memakai callback penyimpanan yang ada', (
    tester,
  ) async {
    String? savedName;
    await tester.pumpWidget(
      MaterialApp(
        home: AccountProfilePage(
          email: 'akun@example.com',
          displayName: 'Nama lama',
          onSaveDisplayName: (name) async {
            savedName = name;
            return true;
          },
        ),
      ),
    );

    await tester.ensureVisible(find.text('Ubah nama'));
    await tester.tap(find.text('Ubah nama'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Nama baru');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedName, 'Nama baru');
    expect(find.textContaining('Halo, Nama baru'), findsOneWidget);
  });

  testWidgets(
    'ubah password dan keluar tetap memakai callback dengan konfirmasi',
    (tester) async {
      String? changedPassword;
      var signedOut = false;
      await tester.pumpWidget(
        MaterialApp(
          home: AccountProfilePage(
            email: 'akun@example.com',
            onChangePassword: (password) async {
              changedPassword = password;
              return true;
            },
            onSignOut: () async {
              signedOut = true;
              return true;
            },
          ),
        ),
      );

      await tester.ensureVisible(find.text('Ubah kata sandi'));
      await tester.tap(find.text('Ubah kata sandi'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'password-uji');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(changedPassword, 'password-uji');

      await tester.ensureVisible(find.text('Keluar'));
      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      expect(find.text('Keluar dari akun?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(signedOut, isFalse);

      await tester.ensureVisible(find.text('Keluar'));
      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
      await tester.pumpAndSettle();
      expect(signedOut, isTrue);
    },
  );

  testWidgets('cara masuk terakhir tidak bisa diputuskan', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AccountProfilePage(
          email: 'akun@example.com',
          googleConnected: true,
          supportsGoogle: true,
          supportsApple: false,
          passwordSignInAvailable: false,
          signInMethodCount: 1,
        ),
      ),
    );

    final disconnect = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Putuskan'),
    );
    expect(disconnect.onPressed, isNull);
    expect(find.textContaining('cara masuk terakhir'), findsOneWidget);
  });

  testWidgets('provider desktop menjelaskan ketersediaan Android dan iOS', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AccountProfilePage(
          email: 'akun@example.com',
          supportsGoogle: false,
          supportsApple: false,
        ),
      ),
    );
    expect(find.text('Tersedia di perangkat Android & iOS'), findsNWidgets(2));
    expect(find.text('Hubungkan'), findsNothing);
  });

  testWidgets(
    'Profil & akun tetap dapat digulir pada layar sempit dan teks besar',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(1.8)),
          child: MaterialApp(
            home: AccountProfilePage(
              email: 'nama.pengguna.dengan.alamat.email.panjang@example.com',
              displayName: 'Nama pengguna Rawatin yang cukup panjang',
              supportsGoogle: true,
              supportsApple: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(ListView), findsOneWidget);
      expect(find.text('Zona berbahaya'), findsNothing);
      expect(
        find.text('Halo, Nama pengguna Rawatin yang cukup panjang'),
        findsOneWidget,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -1800));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'halaman Profil & akun menyediakan ruang scroll di bagian bawah',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AccountProfilePage(email: 'akun@example.com')),
      );

      final list = tester.widget<ListView>(find.byType(ListView));
      expect(list.padding, const EdgeInsets.fromLTRB(20, 20, 20, 40));
    },
  );

  testWidgets('konfirmasi hapus akun mensyaratkan HAPUS dan kata sandi', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var reauthenticated = false;
    var deleted = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AccountProfilePage(
          email: 'akun@example.com',
          accountDeletionAvailable: true,
          onReauthenticate: (password) async {
            reauthenticated = password == 'secret123';
            return reauthenticated;
          },
          onDeleteAccount: () async {
            deleted = true;
            return true;
          },
        ),
      ),
    );
    final deleteAction = find.widgetWithText(OutlinedButton, 'Hapus akun');
    await tester.ensureVisible(deleteAction);
    await tester.tap(deleteAction);
    await tester.pumpAndSettle();
    final confirmButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Hapus akun').last,
    );
    expect(confirmButton.onPressed, isNull);
    await tester.enterText(find.byType(TextField).at(0), 'secret123');
    await tester.enterText(find.byType(TextField).at(1), 'HAPUS');
    await tester.pumpAndSettle();
    final enabledButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Hapus akun').last,
    );
    expect(enabledButton.onPressed, isNotNull);
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus akun').last);
    await tester.pumpAndSettle();
    expect(reauthenticated, isTrue);
    expect(deleted, isTrue);
  });

  testWidgets('Hubungkan nonaktif dan menampilkan spinner saat memuat', (
    tester,
  ) async {
    var completeLink = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AccountProfilePage(
          email: 'akun@example.com',
          supportsGoogle: true,
          supportsApple: false,
          onLinkGoogle: () async {
            await Future<void>.delayed(const Duration(seconds: 1));
            completeLink = true;
            return true;
          },
        ),
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -420));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Hubungkan'));
    await tester.pump();
    final button = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('connect-Google')),
    );
    expect(button.onPressed, isNull);
    expect(find.byKey(const ValueKey('loading-Google')), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(completeLink, isTrue);
  });

  testWidgets(
    'hapus akun menjelaskan backend belum tersedia setelah konfirmasi',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: AccountProfilePage(
            email: 'akun@example.com',
            onReauthenticate: (_) async => true,
          ),
        ),
      );
      final deleteAction = find.widgetWithText(OutlinedButton, 'Hapus akun');
      await tester.dragUntilVisible(
        deleteAction,
        find.byType(ListView),
        const Offset(0, -350),
      );
      await tester.tap(deleteAction, warnIfMissed: false);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      expect(find.text('Hapus akun Rawatin?'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'kata-sandi-uji');
      await tester.enterText(find.byType(TextField).at(1), 'HAPUS');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Hapus akun'));
      await tester.pumpAndSettle();
      expect(find.text('Penghapusan belum tersedia'), findsOneWidget);
      expect(find.textContaining('data kamu tidak dihapus'), findsOneWidget);
    },
  );

  testWidgets('menu akun membuka Profil & akun tanpa item provider lama', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RawatinAccountMenu(
            profile: null,
            onOpenAccountProfile: () {},
            onBackupVehicles: () {},
            onRestoreVehicles: () {},
            onUploadAttachments: () {},
            onSignOut: () {},
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Menu akun'));
    await tester.pumpAndSettle();

    expect(find.text('Profil & akun'), findsOneWidget);
    expect(find.text('Cadangkan ke cloud'), findsOneWidget);
    expect(find.text('Pulihkan dari cloud'), findsOneWidget);
    expect(find.text('Unggah foto & nota ke cloud'), findsOneWidget);
    expect(find.text('Keluar'), findsOneWidget);
    expect(find.textContaining('Hubungkan Google'), findsNothing);
    expect(find.textContaining('Hubungkan Apple'), findsNothing);
  });

  testWidgets('meminta biodata pengendara dan detail motor', (tester) async {
    DriverMotorProfile? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileSetupPage(
          catalog: const MotorModelCatalog(brands: []),
          onSave: (profile) async => saved = profile,
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField).at(0), 'Irvan');
    await tester.enterText(find.byType(TextFormField).at(1), 'Yamaha');
    await tester.enterText(find.byType(TextFormField).at(2), 'Gear 125');
    await tester.enterText(find.byType(TextFormField).at(3), '2024');
    await _selectDropdown(tester, 'Pilih jenis motor', 'Matic');
    await _selectDropdown(tester, 'Pilih pendingin', 'Udara');
    await tester.ensureVisible(find.text('Detail tambahan'));
    await tester.tap(find.text('Detail tambahan'));
    await tester.pumpAndSettle();
    await _selectDropdown(tester, 'Pilih rem depan', 'Tromol');
    await tester.ensureVisible(find.text('Simpan dan lanjutkan'));
    await tester.tap(find.text('Simpan dan lanjutkan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(saved?.driverName, 'Irvan');
    expect(saved?.brand, 'Yamaha');
    expect(saved?.model, 'Gear 125');
    expect(saved?.year, 2024);
    expect(saved?.motorType, 'matic');
    expect(saved?.cooling, 'udara');
    expect(saved?.frontBrake, 'tromol');
  });

  test('katalog model motor kosong dapat dibaca', () {
    expect(MotorModelCatalog.fromJson({'brands': []}).brands, isEmpty);
  });

  testWidgets(
    'dialog Kelola kendaraan aman di layar sempit dan daftar panjang',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final vehicles = List.generate(
        20,
        (index) => DriverMotorProfile(
          id: 'vehicle-$index',
          driverName: 'Irvan',
          brand: 'Honda',
          model: 'BeAT $index',
          year: 2024,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ManageVehiclesDialog(vehicles: vehicles)),
        ),
      );
      expect(find.text('Kelola kendaraanmu'), findsOneWidget);
      expect(find.text('Honda BeAT 0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'katalog oli menampilkan sebagai verified hanya spesifikasi lolos audit',
    () {
      final modelJson = jsonDecode(
        File('data/model_motor.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final models = MotorModelCatalog.fromJson(modelJson).brands
          .expand((brand) => brand.models);
      final maintenanceJson = jsonDecode(
        File('data/motor/data/maintenance_motor_catalog.json')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      final maintenanceMotors = MaintenanceMotorCatalog.fromJson(
        maintenanceJson,
      ).motors;

      for (final model in models) {
        final id = switch (model.name) {
          'Fazzio Hybrid' => 'yamaha-fazzio',
          'Gear 125' => 'yamaha-mio-gear-2024',
          _ => null,
        };
        if (id == null) continue;

        final maintenance = maintenanceMotors.singleWhere(
          (motor) => motor.id == id,
        );
        expect(
          model.oilSpec?.verified,
          maintenance.oilSpec?.verified,
          reason: id,
        );
      }

      final catalogModels = MotorModelCatalog.fromJson(modelJson).brands
          .expand((brand) => brand.models)
          .toList();
      final manualClaimFazzio = catalogModels
          .singleWhere((model) => model.name == 'Fazzio Hybrid')
          .oilSpec!;
      final beat = catalogModels.singleWhere((model) => model.name == 'BeAT');
      final vario = catalogModels.singleWhere(
        (model) => model.name == 'Vario 125 Techno',
      );
      expect(manualClaimFazzio.jaso, 'JASO MA atau MB');
      expect(manualClaimFazzio.verified, isTrue);
      expect(beat.oilSpec?.verified, isTrue);
      expect(beat.oilSpec?.volume, '0.65 L');
      expect(vario.oilSpec?.verified, isTrue);
      expect(vario.oilSpec?.volume, '0.8 L');
    },
  );

  test(
    'spesifikasi oli Honda terverifikasi cocok lewat nama dan kode model',
    () {
      final json = jsonDecode(
        File('data/model_motor.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final catalog = MotorModelCatalog.fromJson(json);
      final expected = <String, (String, String)>{
        for (final code in [
          'KVY',
          'K25',
          'K25G',
          'K61',
          'K81',
          'KYT',
          'K16',
          'K93',
        ])
          code: ('JASO MB', '0.7 L'),
        for (final code in ['K0J', 'K1A', 'K1AL', 'K2F', 'K2FP'])
          code: ('JASO MB', '0.65 L'),
        for (final code in [
          'KZR',
          'K60',
          'K60R',
          'K2V',
          'K2VB',
          'K59',
          'K59J',
          'K97',
          'K0W',
          'K2S',
          'K1Z',
          'K0WL',
          'K3V',
          'K0B',
        ])
          code: ('JASO MB', code == 'K0B' ? '1.3 L' : '0.8 L'),
        for (final code in ['KVB', 'KVBS', 'K46', 'KZL'])
          code: ('JASO MB', '0.7 L'),
        for (final code in ['KWW', 'KWB', 'AFS110', 'K03', 'K07', 'K47'])
          code: ('JASO MA', '0.8 L'),
        for (final code in ['KPH', 'KTM', 'KYZ', 'K41'])
          code: ('JASO MA', '0.7 L'),
        for (final code in ['K0G', 'K2E', 'K2W']) code: ('JASO MA', '0.8 L'),
        for (final code in ['K18', 'K18H', 'K84', 'KYE'])
          code: ('JASO MA', '1.0 L'),
        for (final code in [
          'K56',
          'K56F',
          'K56W',
          'K15',
          'K15G',
          'K15M',
          'K15P',
          'K3B',
          'KPP',
          'K45A',
          'K45G',
          'K45N',
          'K45R',
        ])
          code: ('JASO MA', '1.1 L'),
        for (final code in ['KZZ', 'K1T']) code: ('JASO MA', '1.4 L'),
        for (final code in ['K64', 'K64J', 'K64N']) code: ('JASO MA', '1.9 L'),
      };

      for (final entry in expected.entries) {
        final spec = MotorOilSpecResolver.resolveFromCatalog(
          catalog,
          brand: 'Honda',
          model: entry.key,
        );
        expect(spec, isNotNull, reason: entry.key);
        expect(spec!.verified, isTrue, reason: entry.key);
        expect(spec.jaso, entry.value.$1, reason: entry.key);
        expect(spec.volume, entry.value.$2, reason: entry.key);
        expect(spec.sae, '10W-30', reason: entry.key);
      }

      final beatByName = MotorOilSpecResolver.resolveFromCatalog(
        catalog,
        brand: 'Honda',
        model: 'BeAT Karburator',
      );
      expect(beatByName?.verified, isTrue);
      expect(beatByName?.volume, '0.7 L');
      expect(
        MotorOilSpecResolver.resolveFromCatalog(
          catalog,
          brand: 'Honda',
          model: 'Monkey',
        )?.verified,
        isNot(true),
      );
      expect(
        MotorOilSpecResolver.resolveFromCatalog(
          catalog,
          brand: 'Honda',
          model: 'Honda PCX 125 / 150 CBU',
        )?.verified,
        isNot(true),
      );
    },
  );

  test('katalog Honda memiliki semua model dan alias yang diminta', () {
    final json = jsonDecode(
      File('data/model_motor.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final honda = MotorModelCatalog.fromJson(json).brands
        .singleWhere((brand) => brand.name == 'Honda');
    expect(honda.models.length, greaterThan(25));
    expect(
      honda.models.where((model) => model.name.startsWith('Vario 160')),
      hasLength(2),
    );
    final vario = honda.models.singleWhere(
      (model) => model.name == 'Vario 125 Techno',
    );
    expect(vario.aliases, containsAll(['KZR', 'Vario Techno 125']));
    expect(vario.cooling, 'cair');
    expect(
      honda.models
          .singleWhere((model) => model.name == 'Vario 125 2022+')
          .generation,
      contains('K2V'),
    );
    expect(
      honda.models.where((model) => model.name == 'Vario 125 eSP LED'),
      hasLength(2),
    );
    for (final code in ['KZR', 'K60', 'K60R', 'K2V', 'K2VB']) {
      expect(
        honda.models.any((model) => model.searchLabel.contains(code)),
        isTrue,
        reason: 'Kode generasi $code harus ikut terindeks pencarian',
      );
    }
    final revoCarb = honda.models.singleWhere(
      (model) => model.name == 'Revo Karburator',
    );
    final revoFi = honda.models.singleWhere((model) => model.name == 'Revo FI');
    expect(revoCarb.aliases, contains('Absolute Revo 110'));
    expect(revoCarb.aliases, contains('Revo Fit karbu'));
    expect(revoFi.aliases, contains('Revo X'));
    expect(revoCarb.generation, contains('110 cc'));
    expect(revoFi.searchLabel, contains('AFS110'));
    expect(revoCarb.oilSpec?.verified, isTrue);
    expect(revoFi.oilSpec?.verified, isTrue);
    expect(
      honda.models.singleWhere((model) => model.name == 'CB150X').notes,
      'Pendingin disimpulkan',
    );
  });

  test('katalog Yamaha mencakup generasi, kode, dan konfigurasi penting', () {
    final json = jsonDecode(
      File('data/model_motor.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final yamaha = MotorModelCatalog.fromJson(json).brands
        .singleWhere((brand) => brand.name == 'Yamaha');
    expect(yamaha.models, hasLength(44));

    for (final code in [
      '1KP',
      '2SX',
      '5TL',
      '14D',
      '54P',
      'B3B',
      '2PH',
      'B3W',
      '1YD',
      '1UB',
      'B65',
      'B3F',
      'BBP',
      '2DP',
      'B6H',
      'BY8',
      'B5D',
      'B8R',
      'BEJ',
      'BJK',
      '1S7',
      '2PV',
      '3C1',
      '1PA',
      '2TP',
      'BK8',
      'BK6',
      'B3M',
      'B17',
      'B7G',
      'BG7',
      'B7D',
      'B1V',
      '1WD',
      'B04',
      'B3P',
      'B9T',
    ]) {
      expect(
        yamaha.models.any((model) => model.searchLabel.contains(code)),
        isTrue,
        reason: 'Kode Yamaha $code harus dapat dicari',
      );
    }

    MotorModel model(String name) =>
        yamaha.models.singleWhere((item) => item.name == name);
    expect(
      model('Jupiter MX 135 (Auto-Clutch / Non-Kopling Tangan)').transmission,
      'semi_manual',
    );
    expect(model('Jupiter MX 135 (Kopling Manual Gen 1)').rearBrake, 'tromol');
    expect(
      model('New Jupiter MX 135 (Kopling Manual 5-Speed)').rearBrake,
      'cakram',
    );
    expect(model('Vixion (Gen 1)').rearBrake, 'tromol');
    expect(model('New Vixion Lightning / Advance').rearBrake, 'cakram');
    expect(model('Aerox Alpha (Standard & CyberCity)').rearBrake, 'cakram');
    expect(
      model('Aerox Alpha Turbo / Turbo Ultimate').notes,
      contains('YECVT'),
    );
    expect(model('NMAX TURBO / Tech MAX').notes, contains('YECVT'));
    expect(model('Lexi LX 155').rearBrake, 'tromol');
    expect(model('Lexi LX 155').cooling, 'cair');

    final fazzio = model('Fazzio Hybrid');
    expect(fazzio.oilSpec?.verified, isTrue);
    expect(fazzio.oilSpec?.sae, '10W-40');
    expect(fazzio.oilSpec?.jaso, 'JASO MA atau MB');
    expect(fazzio.oilSpec?.volume, '0.8 L');
    final gear = model('Gear 125');
    expect(gear.oilSpec?.verified, isTrue);
    expect(gear.oilSpec?.sae, '10W-40');
    expect(gear.oilSpec?.jaso, 'JASO MB');
    expect(gear.oilSpec?.volume, '0.8 L');
    for (final other in yamaha.models.where(
      (item) => item.name != 'Fazzio Hybrid' && item.name != 'Gear 125',
    )) {
      expect(other.oilSpec, isNull, reason: other.name);
    }
  });

  test('katalog Suzuki menerima pendingin oli', () {
    final model = MotorModel.fromJson({
      'name': 'Gixxer SF 250',
      'jenis': 'sport',
      'pendingin': 'oli',
      'sumber': 'media otomotif; cek situs resmi pabrikan',
    });
    expect(model.cooling, 'oli');
  });

  test('alias dan generasi model masuk dalam pencarian', () {
    final catalog = MotorModelCatalog.fromJson({
      'brands': [
        {
          'name': 'Honda',
          'models': [
            {
              'name': 'Vario 125',
              'generasi': 'Techno / FI 2012-2015',
              'alias': ['KZR', 'Vario Techno 125'],
              'jenis': 'matic',
              'pendingin': 'cair',
              'sumber': 'media otomotif; cek situs resmi pabrikan',
            },
          ],
        },
      ],
    });
    final model = catalog.brands.single.models.single;
    expect(model.searchLabel, contains('KZR'));
    expect(model.searchLabel, contains('Techno / FI 2012-2015'));
  });

  test('katalog memisahkan varian Vario 160 dan konfigurasi remnya', () {
    final json = jsonDecode(
      File('data/model_motor.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final models = MotorModelCatalog.fromJson(json).brands
        .singleWhere((brand) => brand.name == 'Honda')
        .models;
    final cbs = models.singleWhere((model) => model.name == 'Vario 160 CBS');
    final abs = models.singleWhere((model) => model.name == 'Vario 160 ABS');

    expect(cbs.frontBrake, 'cakram');
    expect(cbs.rearBrake, 'tromol');
    expect(cbs.brakeSystem, 'CBS');
    expect(cbs.brakeVerified, isTrue);
    expect(abs.frontBrake, 'cakram');
    expect(abs.rearBrake, 'cakram');
    expect(abs.brakeSystem, 'ABS');
    expect(abs.brakeVerified, isFalse);
  });

  test('kode dan alias lama Vario 125 dipulihkan sebagai Techno KZR', () {
    final json = jsonDecode(
      File('data/model_motor.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final honda = MotorModelCatalog.fromJson(json).brands
        .singleWhere((brand) => brand.name == 'Honda');
    final restored = honda.models.singleWhere(
      (model) =>
          model.name == 'Vario 125 Techno' ||
          model.aliases.contains('Vario 125 Old'),
    );
    final current = honda.models.singleWhere(
      (model) => model.generation?.contains('K2V') ?? false,
    );
    expect(restored.generation, contains('KZR'));
    expect(current.name, 'Vario 125 2022+');
    expect(current.rearBrake, 'tromol');
  });

  testWidgets('pencarian model menemukan alias KZR', (tester) async {
    const catalog = MotorModelCatalog(
      brands: [
        MotorBrand(
          name: 'Honda',
          models: [
            MotorModel(
              name: 'Vario 125',
              motorType: 'matic',
              cooling: 'cair',
              source: 'media otomotif; cek situs resmi pabrikan',
              generation: 'Techno / FI 2012-2015',
              aliases: ['KZR', 'Vario Techno 125'],
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileSetupPage(catalog: catalog, onSave: (_) async {}),
      ),
    );
    await tester.tap(find.text('Cari atau pilih merek'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Honda'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cari atau pilih model'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'KZR');
    await tester.pumpAndSettle();
    expect(find.text('Vario 125 (Techno / FI 2012-2015)'), findsOneWidget);
  });

  testWidgets('sistem rem menyesuaikan merek yang dipilih', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const catalog = MotorModelCatalog(
      brands: [
        MotorBrand(
          name: 'Honda',
          models: [
            MotorModel(
              name: 'Model Honda',
              motorType: 'matic',
              cooling: 'udara',
              source: 'uji',
            ),
          ],
        ),
        MotorBrand(
          name: 'Yamaha',
          models: [
            MotorModel(
              name: 'Model Yamaha',
              motorType: 'matic',
              cooling: 'udara',
              source: 'uji',
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileSetupPage(catalog: catalog, onSave: (_) async {}),
      ),
    );

    await tester.tap(find.text('Cari atau pilih merek'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Honda'));
    await tester.pumpAndSettle();
    expect(find.text('Sistem pengereman'), findsNothing);
    await tester.ensureVisible(find.text('Detail tambahan'));
    await tester.tap(find.text('Detail tambahan'));
    await tester.pumpAndSettle();
    expect(find.text('Sistem pengereman'), findsOneWidget);
    expect(brakeSystemOptionsForBrand('Honda').keys, ['CBS', 'ABS']);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileSetupPage(catalog: catalog, onSave: (_) async {}),
      ),
    );
    await tester.tap(find.text('Cari atau pilih merek'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yamaha'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Detail tambahan'));
    await tester.tap(find.text('Detail tambahan'));
    await tester.pumpAndSettle();
    expect(find.text('Sistem pengereman'), findsOneWidget);
    expect(brakeSystemOptionsForBrand('Yamaha').keys, ['ABS', 'UBS']);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileSetupPage(catalog: catalog, onSave: (_) async {}),
      ),
    );
    await tester.tap(find.text('Cari atau pilih merek'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lainnya'));
    await tester.pumpAndSettle();
    expect(find.text('Sistem pengereman'), findsNothing);
    expect(brakeSystemOptionsForBrand('Suzuki'), isEmpty);
  });

  testWidgets('model terpilih mengisi jenis dan pendingin otomatis', (
    tester,
  ) async {
    DriverMotorProfile? saved;
    const catalog = MotorModelCatalog(
      brands: [
        MotorBrand(
          name: 'Yamaha',
          models: [
            MotorModel(
              name: 'Gear 125',
              motorType: 'matic',
              cooling: 'udara',
              source: 'uji',
              frontBrake: 'cakram',
              rearBrake: 'tromol',
              brakeSystem: 'UBS',
              brakeVerified: true,
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileSetupPage(
          catalog: catalog,
          onSave: (profile) async => saved = profile,
        ),
      ),
    );
    await tester.tap(find.text('Cari atau pilih merek'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yamaha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cari atau pilih model'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gear 125'));
    await tester.pumpAndSettle();
    expect(find.text('Otomatis'), findsNWidgets(2));
    await tester.enterText(find.byType(TextFormField).at(0), 'Irvan');
    await tester.enterText(find.byType(TextFormField).at(1), '2024');
    await tester.ensureVisible(find.text('Simpan dan lanjutkan'));
    await tester.tap(find.text('Simpan dan lanjutkan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(saved?.brand, 'Yamaha');
    expect(saved?.model, 'Gear 125');
    expect(saved?.motorType, 'matic');
    expect(saved?.cooling, 'udara');
    expect(saved?.frontBrake, 'cakram');
    expect(saved?.rearBrake, 'tromol');
    expect(saved?.brakeSystem, 'UBS');
  });

  testWidgets(
    'edit profil mempertahankan motor tersimpan tanpa memilih ulang',
    (tester) async {
      DriverMotorProfile? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: ProfileSetupPage(
            initialProfile: const DriverMotorProfile(
              id: 'motor-1',
              driverName: 'Irvan',
              brand: 'Yamaha',
              model: 'Gear 125',
              year: 2024,
              motorType: 'matic',
              cooling: 'udara',
              frontBrake: 'cakram',
              rearBrake: 'tromol',
              brakeSystem: 'UBS',
            ),
            onSave: (profile) async => saved = profile,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Yamaha'), findsOneWidget);
      expect(find.text('Gear 125'), findsOneWidget);
      await tester.ensureVisible(find.text('Simpan dan lanjutkan'));
      await tester.tap(find.text('Simpan dan lanjutkan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(saved?.brand, 'Yamaha');
      expect(saved?.model, 'Gear 125');
      expect(saved?.rearBrake, 'tromol');
      expect(saved?.brakeSystem, 'UBS');
    },
  );

  testWidgets('koreksi manual mengalahkan nilai otomatis untuk profil', (
    tester,
  ) async {
    DriverMotorProfile? saved;
    const catalog = MotorModelCatalog(
      brands: [
        MotorBrand(
          name: 'Yamaha',
          models: [
            MotorModel(
              name: 'Model uji',
              motorType: 'matic',
              cooling: 'udara',
              source: 'uji',
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileSetupPage(
          catalog: catalog,
          onSave: (profile) async => saved = profile,
        ),
      ),
    );
    await tester.tap(find.text('Cari atau pilih merek'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yamaha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cari atau pilih model'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Model uji'));
    await tester.pumpAndSettle();
    await _selectDropdown(tester, 'Pilih jenis motor', 'Sport');
    await _selectDropdown(tester, 'Pilih pendingin', 'Cair');
    expect(find.text('Manual'), findsNWidgets(2));
    await tester.enterText(find.byType(TextFormField).at(0), 'Irvan');
    await tester.enterText(find.byType(TextFormField).at(1), '2024');
    await tester.ensureVisible(find.text('Detail tambahan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Detail tambahan'));
    await tester.pumpAndSettle();
    await _selectDropdown(tester, 'Pilih rem depan', 'Cakram');
    await tester.ensureVisible(find.text('Simpan dan lanjutkan'));
    await tester.tap(find.text('Simpan dan lanjutkan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(saved?.motorType, 'sport');
    expect(saved?.cooling, 'cair');
  });

  testWidgets('opsi Lainnya membuka isian manual', (tester) async {
    DriverMotorProfile? saved;
    const catalog = MotorModelCatalog(
      brands: [
        MotorBrand(
          name: 'Yamaha',
          models: [
            MotorModel(
              name: 'Model uji',
              motorType: 'matic',
              cooling: 'udara',
              source: 'uji',
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileSetupPage(
          catalog: catalog,
          onSave: (profile) async => saved = profile,
        ),
      ),
    );
    await tester.tap(find.text('Cari atau pilih merek'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lainnya'));
    await tester.pumpAndSettle();
    expect(find.text('Merek motor'), findsWidgets);
    await tester.enterText(find.byType(TextFormField).at(0), 'Irvan');
    await tester.enterText(find.byType(TextFormField).at(1), 'Honda');
    await tester.enterText(find.byType(TextFormField).at(2), 'Vario');
    await tester.enterText(find.byType(TextFormField).at(3), '2024');
    await _selectDropdown(tester, 'Pilih jenis motor', 'Matic');
    await _selectDropdown(tester, 'Pilih pendingin', 'Cair');
    await tester.ensureVisible(find.text('Detail tambahan'));
    await tester.tap(find.text('Detail tambahan'));
    await tester.pumpAndSettle();
    await _selectDropdown(tester, 'Pilih rem depan', 'Cakram');
    await tester.ensureVisible(find.text('Simpan dan lanjutkan'));
    await tester.tap(find.text('Simpan dan lanjutkan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(saved?.brand, 'Honda');
    expect(saved?.model, 'Vario');
    expect(saved?.motorType, 'matic');
    expect(saved?.cooling, 'cair');
  });

  testWidgets(
    'halaman komponen menyaring sesuai profil dan menampilkan aksi cek',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repository = _MemoryMotorDataRepository()
        ..data = const MotorData(
          currentOdometer: 12000,
          lastOilOdometer: 10000,
          oilInterval: 3000,
          componentStates: [
            ComponentMaintenanceState(
              componentName: 'Oli mesin',
              lastServicedKm: 10000,
            ),
            ComponentMaintenanceState(
              componentName: 'Kampas rem',
              lastServicedKm: 8000,
            ),
          ],
        );
      const catalog = MaintenanceCatalog(
        source: 'uji',
        components: [
          MaintenanceComponent(
            name: 'Oli mesin',
            action: 'ganti',
            intervalKm: 3000,
          ),
          MaintenanceComponent(
            name: 'Oli gardan',
            action: 'ganti',
            intervalKm: 6000,
            appliesTo: ['matic'],
          ),
          MaintenanceComponent(
            name: 'V-belt',
            action: 'ganti',
            intervalKm: 20000,
            appliesTo: ['matic'],
          ),
          MaintenanceComponent(
            name: 'Air radiator/coolant',
            action: 'ganti',
            intervalKm: 12000,
            requirement: 'pendingin_cair',
          ),
          MaintenanceComponent(
            name: 'Minyak rem',
            action: 'ganti',
            intervalKm: 24000,
            requirement: 'rem_cakram',
          ),
          MaintenanceComponent(
            name: 'Rantai & gear set',
            action: 'ganti',
            intervalKm: 25000,
            appliesTo: ['bebek', 'sport'],
          ),
          MaintenanceComponent(
            name: 'Kampas rem',
            action: 'cek',
            intervalKm: 4000,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: OilReminderPage(
            loadMotorData: LoadMotorData(repository),
            saveMotorData: SaveMotorData(repository),
            catalog: catalog,
            profile: const DriverMotorProfile(
              driverName: 'Irvan',
              brand: 'Honda',
              model: 'Scoopy',
              year: 2024,
              motorType: 'matic',
              cooling: 'cair',
              frontBrake: 'cakram',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Semua'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Interval adalah perkiraan umum'),
        findsOneWidget,
      );
      expect(find.text('Oli gardan'), findsOneWidget);
      expect(find.text('V-belt'), findsOneWidget);
      expect(find.text('Air radiator/coolant'), findsOneWidget);
      expect(find.text('Minyak rem'), findsOneWidget);
      expect(find.text('Rantai & gear set'), findsNothing);
      expect(find.text('Pemeriksaan'), findsOneWidget);
      expect(find.textContaining('Lengkapi jadwal'), findsWidgets);
      expect(find.textContaining('Perlu dicek'), findsNothing);
      // Hanya komponen yang punya riwayat yang menampilkan gauge interval.
      expect(find.text('Interval terpakai'), findsNWidgets(2));
      expect(find.text('Semua · 6'), findsOneWidget);
      expect(find.text('Perlu perhatian · 1'), findsOneWidget);
      expect(find.text('Lengkapi jadwal · 4'), findsOneWidget);
      expect(find.text('Aman · 1'), findsOneWidget);
    },
  );

  testWidgets('tab Perawatan terpisah dari Perjalanan di navigasi mobile', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _MemoryMotorDataRepository()
      ..data = const MotorData(
        currentOdometer: 12000,
        lastOilOdometer: 10000,
        oilInterval: 3000,
      );
    await tester.pumpWidget(
      MaterialApp(
        home: OilReminderPage(
          loadMotorData: LoadMotorData(repository),
          saveMotorData: SaveMotorData(repository),
          catalog: const MaintenanceCatalog(
            source: 'uji',
            components: [
              MaintenanceComponent(
                name: 'Oli gardan',
                action: 'ganti',
                intervalKm: 6000,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(RawatinFloatingNavBar), findsOneWidget);
    expect(find.text('Perawatan'), findsOneWidget);
    expect(find.text('Perjalanan'), findsOneWidget);
    await tester.tap(find.text('Perawatan').last);
    await tester.pumpAndSettle();
    expect(find.text('Jadwal perawatan'), findsOneWidget);
    expect(
      tester
          .widget<RawatinFloatingNavBar>(find.byType(RawatinFloatingNavBar))
          .selected,
      AppSection.care,
    );

    await tester.tap(find.text('Perjalanan').last);
    await tester.pumpAndSettle();
    expect(find.text('Mulai perjalanan'), findsOneWidget);
    expect(
      tester
          .widget<RawatinFloatingNavBar>(find.byType(RawatinFloatingNavBar))
          .selected,
      AppSection.trips,
    );
  });

  testWidgets('sidebar desktop menandai tab Perawatan dengan benar', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _MemoryMotorDataRepository()
      ..data = const MotorData(
        currentOdometer: 12000,
        lastOilOdometer: 10000,
        oilInterval: 3000,
      );
    await tester.pumpWidget(
      MaterialApp(
        home: OilReminderPage(
          loadMotorData: LoadMotorData(repository),
          saveMotorData: SaveMotorData(repository),
          catalog: const MaintenanceCatalog(source: 'uji', components: []),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Perawatan').first);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Jadwal perawatan'), findsOneWidget);
    final careTile = tester.widget<ListTile>(
      find.ancestor(
        of: find.text('Perawatan').first,
        matching: find.byType(ListTile),
      ),
    );
    expect(careTile.selected, isTrue);
  });

  testWidgets(
    'detail komponen menampilkan info servis dan hapus terkonfirmasi',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = _MemoryMotorDataRepository()
        ..data = MotorData(
          currentOdometer: 35000,
          lastOilOdometer: 0,
          oilInterval: 3000,
          componentStates: const [
            ComponentMaintenanceState(
              componentName: 'Ban',
              lastServicedKm: 29000,
              intervalKmOverride: 10000,
            ),
          ],
          serviceHistory: [
            ServiceRecord(
              date: DateTime(2026, 5, 1),
              odometer: 20000,
              item: 'Ban',
              workshop: 'Bengkel Lama',
              cost: 150000,
            ),
            ServiceRecord(
              date: DateTime(2026, 11, 15),
              odometer: 29000,
              item: 'Ban',
              workshop: 'Planet Ban',
              cost: 280000,
              notes: 'Ganti ban belakang',
            ),
          ],
        );
      await tester.pumpWidget(
        MaterialApp(
          home: OilReminderPage(
            loadMotorData: LoadMotorData(repository),
            saveMotorData: SaveMotorData(repository),
            catalog: const MaintenanceCatalog(
              source: 'uji',
              components: [
                MaintenanceComponent(
                  name: 'Ban',
                  action: 'ganti',
                  intervalKm: 10000,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perawatan').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Detail · Riwayat').first);
      await tester.pumpAndSettle();

      expect(find.text('Interval: tiap 10.000 km'), findsOneWidget);
      expect(find.textContaining('Terakhir: 29.000 km'), findsOneWidget);
      expect(
        find.textContaining('Perkiraan berikutnya: 39.000 km'),
        findsOneWidget,
      );
      expect(find.text('Bengkel: Planet Ban'), findsOneWidget);
      expect(find.text('Biaya: Rp280.000'), findsOneWidget);
      expect(find.text('Ganti ban belakang'), findsOneWidget);

      await tester.tap(find.byTooltip('Hapus catatan servis').first);
      await tester.pumpAndSettle();
      expect(find.text('Hapus catatan servis?'), findsOneWidget);
      await tester.tap(find.text('Hapus').last);
      await tester.pumpAndSettle();

      expect(repository.data!.serviceHistory, hasLength(1));
      expect(repository.data!.serviceHistory.single.workshop, 'Bengkel Lama');
      expect(repository.data!.componentStates.single.lastServicedKm, 20000);
      expect(find.textContaining('Terakhir: 20.000 km'), findsOneWidget);
      expect(find.text('Bengkel: Planet Ban'), findsNothing);
    },
  );

  testWidgets(
    'dapat mengedit catatan riwayat servis langsung dari detail komponen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = _MemoryMotorDataRepository()
        ..data = MotorData(
          currentOdometer: 30000,
          lastOilOdometer: 29000,
          oilInterval: 3000,
          componentStates: const [
            ComponentMaintenanceState(
              componentName: 'Ban',
              lastServicedKm: 29000,
              intervalKmOverride: 10000,
            ),
          ],
          serviceHistory: [
            ServiceRecord(
              date: DateTime(2026, 11, 15),
              odometer: 29000,
              item: 'Ban',
              workshop: '',
              cost: 0,
              notes: '',
            ),
          ],
        );
      await tester.pumpWidget(
        MaterialApp(
          home: OilReminderPage(
            loadMotorData: LoadMotorData(repository),
            saveMotorData: SaveMotorData(repository),
            catalog: const MaintenanceCatalog(
              source: 'uji',
              components: [
                MaintenanceComponent(
                  name: 'Ban',
                  action: 'ganti',
                  intervalKm: 10000,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perawatan').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Detail · Riwayat').first);
      await tester.pumpAndSettle();

      expect(find.text('Riwayat servis'), findsOneWidget);
      expect(find.text('Biaya: Rp0'), findsNothing);
      expect(find.byTooltip('Edit catatan servis'), findsOneWidget);

      await tester.tap(find.byTooltip('Edit catatan servis').first);
      await tester.pumpAndSettle();

      expect(find.text('Edit catatan servis'), findsOneWidget);

      final textFields = find.byType(TextField);
      expect(textFields, findsAtLeastNWidgets(4));

      await tester.enterText(textFields.at(1), '280000');
      await tester.enterText(textFields.at(2), 'Planet Ban');
      await tester.enterText(textFields.at(3), 'Ganti ban belakang baru');

      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();

      expect(find.text('Edit catatan servis'), findsNothing);
      expect(
        find.text('Catatan servis Ban berhasil diperbarui.'),
        findsOneWidget,
      );

      expect(repository.data!.serviceHistory, hasLength(1));
      final updatedRecord = repository.data!.serviceHistory.single;
      expect(updatedRecord.cost, 280000);
      expect(updatedRecord.workshop, 'Planet Ban');
      expect(updatedRecord.notes, 'Ganti ban belakang baru');

      expect(find.text('Biaya: Rp280.000'), findsOneWidget);
      expect(find.text('Bengkel: Planet Ban'), findsOneWidget);
      expect(find.text('Ganti ban belakang baru'), findsOneWidget);
    },
  );

  testWidgets(
    'filter Perawatan menyaring komponen dan aksi Atur interval membuka editor',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = _MemoryMotorDataRepository()
        ..data = MotorData(
          currentOdometer: 10000,
          lastOilOdometer: 9000,
          oilInterval: 3000,
          componentStates: const [
            ComponentMaintenanceState(
              componentName: 'Ban',
              lastServicedKm: 9000,
              intervalKmOverride: 10000,
            ),
          ],
          serviceHistory: [
            ServiceRecord(
              date: DateTime(2026, 11, 1),
              odometer: 9000,
              item: 'Ban',
            ),
          ],
        );
      await tester.pumpWidget(
        MaterialApp(
          home: OilReminderPage(
            loadMotorData: LoadMotorData(repository),
            saveMotorData: SaveMotorData(repository),
            catalog: const MaintenanceCatalog(
              source: 'uji',
              components: [
                MaintenanceComponent(
                  name: 'Ban',
                  action: 'ganti',
                  intervalKm: 10000,
                ),
                MaintenanceComponent(
                  name: 'Busi',
                  action: 'ganti',
                  intervalKm: 8000,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perawatan').last);
      await tester.pumpAndSettle();

      expect(find.text('Semua · 2'), findsOneWidget);
      expect(find.text('Perlu perhatian · 0'), findsOneWidget);
      expect(find.text('Lengkapi jadwal · 1'), findsOneWidget);
      expect(find.text('Aman · 1'), findsOneWidget);
      expect(find.text('Ban'), findsOneWidget);
      expect(find.text('Busi'), findsOneWidget);

      await tester.tap(find.text('Lengkapi jadwal · 1'));
      await tester.pumpAndSettle();
      expect(find.text('Ban'), findsNothing);
      expect(find.text('Busi'), findsOneWidget);

      await tester.tap(find.text('Aman · 1'));
      await tester.pumpAndSettle();
      expect(find.text('Ban'), findsOneWidget);
      expect(find.text('Busi'), findsNothing);

      await tester.tap(find.byTooltip('Atur interval').first);
      await tester.pumpAndSettle();
      expect(find.text('Atur interval · Ban'), findsOneWidget);
    },
  );

  testWidgets('komponen CVT meminta interval km sebelum jadwal ditampilkan', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _MemoryMotorDataRepository()
      ..data = const MotorData(
        currentOdometer: 24000,
        lastOilOdometer: 0,
        oilInterval: 3000,
      );
    const cvtComponents = [
      MaintenanceComponent(
        id: 'v-belt',
        name: 'V-belt',
        action: 'ganti',
        intervalKm: 0,
        appliesTo: ['matic'],
        userIntervalKmOnly: true,
      ),
      MaintenanceComponent(
        id: 'roller',
        name: 'Roller',
        action: 'ganti',
        intervalKm: 0,
        appliesTo: ['matic'],
        userIntervalKmOnly: true,
      ),
      MaintenanceComponent(
        id: 'pulley',
        name: 'Pulley CVT',
        action: 'ganti',
        intervalKm: 0,
        appliesTo: ['matic'],
        userIntervalKmOnly: true,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: OilReminderPage(
          loadMotorData: LoadMotorData(repository),
          saveMotorData: SaveMotorData(repository),
          catalog: const MaintenanceCatalog(
            source: 'uji',
            components: cvtComponents,
          ),
          profile: const DriverMotorProfile(
            driverName: 'Irvan',
            brand: 'Honda',
            model: 'Scoopy',
            year: 2024,
            motorType: 'matic',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Perawatan').last);
    await tester.pumpAndSettle();

    expect(find.text('V-belt'), findsOneWidget);
    expect(find.text('Roller'), findsOneWidget);
    expect(find.text('Pulley CVT'), findsOneWidget);
    expect(find.text('Atur interval km'), findsWidgets);
    expect(find.text('Aman'), findsNothing);

    final configureButton = find.widgetWithText(
      FilledButton,
      'Atur interval km',
    );
    await tester.ensureVisible(configureButton.first);
    await tester.tap(configureButton.first);
    await tester.pumpAndSettle();
    expect(find.text('Atur interval · V-belt'), findsOneWidget);
    expect(find.text('Bulan (opsional)'), findsNothing);

    await tester.enterText(find.byType(TextField).first, '20000');
    await tester.tap(find.text('Simpan').last);
    await tester.pumpAndSettle();
    expect(repository.data!.componentStates, hasLength(1));
    expect(repository.data!.componentStates.single.intervalKmOverride, 20000);
    expect(
      repository.data!.componentStates.single.intervalMonthsOverride,
      isNull,
    );
  });

  testWidgets('Beranda menggabungkan jadwal belum lengkap dengan aksi khusus', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _MemoryMotorDataRepository()
      ..data = const MotorData(
        currentOdometer: 12000,
        lastOilOdometer: 10000,
        oilInterval: 3000,
      );

    await tester.pumpWidget(
      MaterialApp(
        home: OilReminderPage(
          loadMotorData: LoadMotorData(repository),
          saveMotorData: SaveMotorData(repository),
          catalog: const MaintenanceCatalog(
            source: 'uji',
            components: [
              MaintenanceComponent(
                id: 'v-belt',
                name: 'V-belt',
                action: 'ganti',
                intervalKm: 0,
                appliesTo: ['matic'],
                userIntervalKmOnly: true,
              ),
              MaintenanceComponent(
                id: 'busi',
                name: 'Busi',
                action: 'ganti',
                intervalKm: 8000,
              ),
            ],
          ),
          profile: const DriverMotorProfile(
            driverName: 'Irvan',
            brand: 'Honda',
            model: 'Scoopy',
            year: 2024,
            motorType: 'matic',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Jadwal belum dilengkapi (2)'), findsOneWidget);
    await tester.ensureVisible(find.text('Jadwal belum dilengkapi (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jadwal belum dilengkapi (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Atur interval km'), findsOneWidget);
    expect(find.byTooltip('Catat servis pertama'), findsOneWidget);
    expect(find.text('Atur interval kilometer'), findsNothing);
  });

  testWidgets(
    'halaman Perawatan dapat dimuat ulang lewat tombol refresh dan pull-to-refresh',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = _MemoryMotorDataRepository()
        ..data = const MotorData(
          currentOdometer: 10000,
          lastOilOdometer: 8000,
          oilInterval: 3000,
          componentStates: [
            ComponentMaintenanceState(
              componentName: 'Oli mesin',
              lastServicedKm: 8000,
              intervalKmOverride: 3000,
            ),
          ],
        );
      await tester.pumpWidget(
        MaterialApp(
          home: OilReminderPage(
            loadMotorData: LoadMotorData(repository),
            saveMotorData: SaveMotorData(repository),
            catalog: const MaintenanceCatalog(
              source: 'uji',
              components: [
                MaintenanceComponent(
                  name: 'Oli mesin',
                  action: 'ganti',
                  intervalKm: 3000,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perawatan').last);
      await tester.pumpAndSettle();

      expect(find.text('Jadwal perawatan'), findsOneWidget);
      expect(find.byTooltip('Muat ulang data'), findsOneWidget);
      expect(find.byType(RefreshIndicator), findsOneWidget);
      expect(find.text('Aman'), findsWidgets);

      repository.data = const MotorData(
        currentOdometer: 12000,
        lastOilOdometer: 8000,
        oilInterval: 3000,
        componentStates: [
          ComponentMaintenanceState(
            componentName: 'Oli mesin',
            lastServicedKm: 8000,
            intervalKmOverride: 3000,
          ),
        ],
      );

      await tester.tap(find.byTooltip('Muat ulang data'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('Data perawatan diperbarui.'), findsOneWidget);
      expect(find.text('Waktunya ganti'), findsWidgets);

      repository.data = const MotorData(
        currentOdometer: 8500,
        lastOilOdometer: 8000,
        oilInterval: 3000,
        componentStates: [
          ComponentMaintenanceState(
            componentName: 'Oli mesin',
            lastServicedKm: 8000,
            intervalKmOverride: 3000,
          ),
        ],
      );
      await tester.fling(
        find.byType(SingleChildScrollView),
        const Offset(0, 300),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.text('Data perawatan diperbarui.'), findsOneWidget);
      expect(find.text('Aman'), findsWidgets);
    },
  );

  testWidgets('angka status Beranda membuka jadwal dengan filter status', (
    tester,
  ) async {
    final repository = _MemoryMotorDataRepository()
      ..data = const MotorData(
        currentOdometer: 15000,
        lastOilOdometer: 10000,
        oilInterval: 3000,
        componentStates: [
          ComponentMaintenanceState(
            componentName: 'Oli mesin',
            lastServicedKm: 10000,
          ),
          ComponentMaintenanceState(
            componentName: 'Oli gardan',
            lastServicedKm: 12000,
          ),
          ComponentMaintenanceState(
            componentName: 'Busi',
            lastServicedKm: 14000,
          ),
        ],
      );
    const catalog = MaintenanceCatalog(
      source: 'uji',
      components: [
        MaintenanceComponent(
          name: 'Oli mesin',
          action: 'ganti',
          intervalKm: 3000,
        ),
        MaintenanceComponent(
          name: 'Oli gardan',
          action: 'ganti',
          intervalKm: 6000,
        ),
        MaintenanceComponent(name: 'Busi', action: 'ganti', intervalKm: 4000),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OilReminderPage(
          loadMotorData: LoadMotorData(repository),
          saveMotorData: SaveMotorData(repository),
          catalog: catalog,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Waktunya'));
    await tester.pumpAndSettle();
    expect(find.text('Jadwal perawatan'), findsOneWidget);
    expect(find.text('Oli mesin'), findsOneWidget);
    expect(find.text('Oli gardan'), findsNothing);
    expect(find.text('Status: Waktunya'), findsOneWidget);
  });

  testWidgets('kartu oli menyediakan jalan langsung untuk ubah interval', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _MemoryMotorDataRepository()
      ..data = const MotorData(
        currentOdometer: 11500,
        lastOilOdometer: 10000,
        oilInterval: 2000,
      );
    await tester.pumpWidget(
      MaterialApp(
        home: OilReminderPage(
          loadMotorData: LoadMotorData(repository),
          saveMotorData: SaveMotorData(repository),
          catalog: const MaintenanceCatalog(
            source: 'uji',
            components: [
              MaintenanceComponent(
                name: 'Oli mesin',
                action: 'ganti',
                intervalKm: 3000,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Ubah interval ganti oli'));
    await tester.tap(find.text('Ubah interval ganti oli'));
    await tester.pumpAndSettle();
    expect(find.text('Atur interval · Oli mesin'), findsOneWidget);
    expect(find.text('Kilometer'), findsOneWidget);
  });

  testWidgets('form catat komponen menerima KM servis dan interval km/tahun', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _MemoryMotorDataRepository()
      ..data = const MotorData(
        currentOdometer: 35909,
        lastOilOdometer: 0,
        oilInterval: 3000,
      );
    const catalog = MaintenanceCatalog(
      source: 'uji',
      components: [
        MaintenanceComponent(
          name: 'Ban depan',
          action: 'ganti',
          intervalKm: 20000,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OilReminderPage(
          loadMotorData: LoadMotorData(repository),
          saveMotorData: SaveMotorData(repository),
          catalog: catalog,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Semua').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Catat servis').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '35.820');
    await tester.tap(find.text('Atur interval penggantian'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), '25000');
    await tester.enterText(find.byType(TextField).at(2), '2');
    await tester.tap(find.text('Bulan').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tahun').last);
    await tester.pumpAndSettle();
    tester.testTextInput.hide();
    await tester.pump();
    await tester.ensureVisible(find.text('Simpan'));
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Catat servis di KM sebelumnya?'), findsOneWidget);
    expect(find.text('KM motor sekarang'), findsOneWidget);
    expect(find.text('35.909 km'), findsOneWidget);
    expect(find.text('KM saat servis'), findsOneWidget);
    expect(find.text('35.820 km'), findsOneWidget);
    expect(
      find.text(
        'Riwayat servis tetap dicatat. Odometer utama tidak akan berubah.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Periksa angka'));
    await tester.pumpAndSettle();

    expect(repository.data!.serviceHistory, isEmpty);
    expect(repository.data!.currentOdometer, 35909);

    await tester.ensureVisible(find.text('Simpan'));
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tetap catat servis'));
    await tester.pumpAndSettle();

    final tireState = repository.data!.componentStates.single;
    expect(tireState.lastServicedKm, 35820);
    expect(tireState.intervalKmOverride, 25000);
    expect(tireState.intervalMonthsOverride, 24);
    expect(repository.data!.currentOdometer, 35909);
  });

  testWidgets(
    'form Oli gardan tidak memakai label khusus ban atau interval oli',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = _MemoryMotorDataRepository()
        ..data = const MotorData(
          currentOdometer: 34987,
          lastOilOdometer: 0,
          oilInterval: 3000,
        );
      const catalog = MaintenanceCatalog(
        source: 'uji',
        components: [
          MaintenanceComponent(
            name: 'Oli gardan',
            action: 'ganti',
            intervalKm: 6000,
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: OilReminderPage(
            loadMotorData: LoadMotorData(repository),
            saveMotorData: SaveMotorData(repository),
            catalog: catalog,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Semua').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Catat servis').first);
      await tester.pumpAndSettle();

      expect(find.text('Catat ganti Oli gardan'), findsOneWidget);
      expect(find.text('KM motor saat diservis'), findsOneWidget);
      expect(find.text('Atur interval penggantian'), findsOneWidget);
      expect(find.textContaining('ban'), findsNothing);
      expect(find.text('Atur interval penggantian oli'), findsNothing);
    },
  );

  testWidgets('komponen pemeriksaan memakai label cek, bukan ganti', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _MemoryMotorDataRepository()
      ..data = const MotorData(
        currentOdometer: 6000,
        lastOilOdometer: 0,
        oilInterval: 3000,
        componentStates: [
          ComponentMaintenanceState(
            componentName: 'Kampas rem',
            lastServicedKm: 1000,
          ),
        ],
      );
    const catalog = MaintenanceCatalog(
      source: 'uji',
      components: [
        MaintenanceComponent(
          name: 'Kampas rem',
          action: 'cek',
          intervalKm: 4000,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OilReminderPage(
          loadMotorData: LoadMotorData(repository),
          saveMotorData: SaveMotorData(repository),
          catalog: catalog,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semua').first);
    await tester.pumpAndSettle();

    expect(find.text('Catat cek'), findsOneWidget);
    expect(find.text('Catat servis'), findsNothing);
    await tester.tap(find.text('Catat cek'));
    await tester.pumpAndSettle();
    expect(find.text('Catat cek Kampas rem'), findsOneWidget);
    expect(find.text('Atur interval pemeriksaan'), findsOneWidget);
  });

  test('menghitung jadwal oli tanpa bergantung pada antarmuka', () {
    final result = const OilScheduleCalculator().calculate(
      const MotorData(
        currentOdometer: 11500,
        lastOilOdometer: 10000,
        oilInterval: 2000,
      ),
    );

    expect(result.nextOdometer, 12000);
    expect(result.distanceRemaining, 500);
    expect(result.isDue, isFalse);
  });

  test('jadwal jatuh tempo jika batas waktu tercapai lebih dulu', () {
    final result = const OilScheduleCalculator().calculate(
      MotorData(
        currentOdometer: 10000,
        lastOilOdometer: 9500,
        oilInterval: 2000,
        lastOilChangeDate: DateTime(2026, 1, 1),
        oilIntervalMonths: 3,
      ),
      today: DateTime(2026, 4, 1),
    );

    expect(result.status, OilScheduleStatus.due);
    expect(result.daysRemaining, 0);
  });

  test('status segera saat jarak servis berada dalam ambang', () {
    final result = const OilScheduleCalculator().calculate(
      const MotorData(
        currentOdometer: 11500,
        lastOilOdometer: 10000,
        oilInterval: 2000,
      ),
    );
    expect(result.status, OilScheduleStatus.soon);
  });

  test(
    'data motor lama tetap terbaca dan field baru bermigrasi sebagai kosong',
    () {
      final restored = MotorData.fromJson({
        'currentOdometer': 12500,
        'lastOilOdometer': 10000,
        'oilInterval': 2000,
      });
      expect(restored.currentOdometer, 12500);
      expect(restored.oilIntervalMonths, isNull);
      expect(restored.odometerLogs, isEmpty);
      expect(restored.serviceHistory, isEmpty);
    },
  );

  test('riwayat servis menyimpan biaya, bengkel, dan path nota', () {
    final original = ServiceRecord(
      date: DateTime(2026, 3, 8),
      odometer: 12500,
      item: 'Oli mesin',
      workshop: 'Bengkel Rawatin',
      cost: 85000,
      notes: 'Pakai oli sesuai buku manual',
      receiptPath: r'C:\Rawatin\nota-1.jpg',
    );
    final restored = ServiceRecord.fromJson(original.toJson());

    expect(restored.date, original.date);
    expect(restored.workshop, 'Bengkel Rawatin');
    expect(restored.cost, 85000);
    expect(restored.notes, contains('buku manual'));
    expect(restored.receiptPath, r'C:\Rawatin\nota-1.jpg');
  });

  test('data riwayat lama tanpa nota tetap kompatibel', () {
    final restored = ServiceRecord.fromJson({
      'date': '2026-03-08T00:00:00.000',
      'odometer': 12500,
      'item': 'Oli mesin',
      'workshop': '',
      'cost': 0,
      'notes': '',
    });

    expect(restored.receiptPath, isNull);
    expect(restored.toJson()['receiptPath'], isNull);
  });

  test('ringkasan biaya memformat rupiah tanpa desimal', () {
    expect(formatRupiah(0), 'Rp0');
    expect(formatRupiah(85000), 'Rp85.000');
    expect(formatRupiah(1250000), 'Rp1.250.000');
  });

  testWidgets('menghitung jadwal dan mencatat ganti oli', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repository = _MemoryMotorDataRepository();
    const catalog = MaintenanceCatalog(
      source: 'uji',
      components: [
        MaintenanceComponent(
          name: 'Oli mesin',
          action: 'ganti',
          intervalKm: 3000,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OilReminderPage(
          loadMotorData: LoadMotorData(repository),
          saveMotorData: SaveMotorData(repository),
          catalog: catalog,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Update KM'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '11500');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pengaturan motor').last);
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(1), '10000');
    await tester.enterText(fields.at(2), '2000');
    await tester.ensureVisible(find.text('Simpan data motor'));
    await tester.tap(find.text('Simpan data motor'));
    await tester.pumpAndSettle();

    expect(find.textContaining('500 km lagi'), findsOneWidget);
    expect(find.text('Segera'), findsOneWidget);

    await tester.ensureVisible(find.text('Catat ganti oli').first);
    await tester.tap(find.text('Catat ganti oli').first);
    await tester.pumpAndSettle();
    expect(find.text('Odometer sekarang: 11.500 km'), findsOneWidget);
    expect(find.text('KM motor saat diservis'), findsOneWidget);
    expect(find.text('Atur interval penggantian ban'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '10000');
    tester.testTextInput.hide();
    await tester.pump();
    await tester.ensureVisible(find.text('Simpan'));
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Catat servis di KM sebelumnya?'), findsOneWidget);
    await tester.tap(find.text('Tetap catat servis'));
    await tester.pumpAndSettle();

    expect(find.text('Oli mesin berhasil dicatat.'), findsOneWidget);
    expect(find.textContaining('500 km lagi'), findsOneWidget);
    expect(repository.data?.serviceHistory, hasLength(1));
    expect(repository.data?.lastOilOdometer, 10000);
  });

  testWidgets('Beranda menampilkan status dengan teks dan ikon', (
    tester,
  ) async {
    final repository = _MemoryMotorDataRepository()
      ..data = const MotorData(
        currentOdometer: 11500,
        lastOilOdometer: 10000,
        oilInterval: 2000,
      );
    await tester.pumpWidget(
      MaterialApp(
        home: OilReminderPage(
          loadMotorData: LoadMotorData(repository),
          saveMotorData: SaveMotorData(repository),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Update KM'), findsOneWidget);
    expect(find.text('Semua aman'), findsOneWidget);
    expect(find.byIcon(Icons.info_outline_rounded), findsWidgets);
  });

  testWidgets('Update KM membuka bottom sheet dengan nilai terakhir', (
    tester,
  ) async {
    final repository = _MemoryMotorDataRepository()
      ..data = const MotorData(
        currentOdometer: 11500,
        lastOilOdometer: 10000,
        oilInterval: 2000,
      );
    await tester.pumpWidget(
      MaterialApp(
        home: OilReminderPage(
          loadMotorData: LoadMotorData(repository),
          saveMotorData: SaveMotorData(repository),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update KM'));
    await tester.pumpAndSettle();
    expect(find.text('Update KM'), findsNWidgets(2));
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller?.text,
      '11500',
    );
  });

  testWidgets(
    'KM lebih rendah meminta konfirmasi dan bisa disimpan sebagai koreksi',
    (tester) async {
      final originalLog = OdometerEntry(
        kilometers: 37000,
        date: DateTime(2026, 12, 8),
        source: 'manual',
      );
      final repository = _MemoryMotorDataRepository()
        ..data = MotorData(
          currentOdometer: 37000,
          lastOilOdometer: 35000,
          oilInterval: 3000,
          odometerLogs: [originalLog],
        );
      await tester.pumpWidget(
        MaterialApp(
          home: OilReminderPage(
            loadMotorData: LoadMotorData(repository),
            saveMotorData: SaveMotorData(repository),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update KM'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '35720');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(find.text('Koreksi kilometer?'), findsOneWidget);
      expect(
        find.textContaining('catatan sebelumnya (37.000 km)'),
        findsOneWidget,
      );
      expect(repository.data!.currentOdometer, 37000);

      await tester.tap(find.text('Simpan koreksi'));
      await tester.pumpAndSettle();

      expect(repository.data!.currentOdometer, 35720);
      expect(repository.data!.odometerLogs, hasLength(2));
      expect(repository.data!.odometerLogs.first, same(originalLog));
      expect(repository.data!.odometerLogs.last.kilometers, 35720);
      expect(repository.data!.odometerLogs.last.source, 'koreksi');
      expect(
        MotorData.fromJson(repository.data!.toJson()).currentOdometer,
        35720,
      );
    },
  );

  testWidgets('membatalkan koreksi KM tidak mengubah data tersimpan', (
    tester,
  ) async {
    final repository = _MemoryMotorDataRepository()
      ..data = const MotorData(
        currentOdometer: 37000,
        lastOilOdometer: 36000,
        oilInterval: 3000,
      );
    await tester.pumpWidget(
      MaterialApp(
        home: OilReminderPage(
          loadMotorData: LoadMotorData(repository),
          saveMotorData: SaveMotorData(repository),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Update KM'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '35720');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Periksa lagi'));
    await tester.pumpAndSettle();

    expect(repository.data!.currentOdometer, 37000);
    expect(repository.data!.odometerLogs, isEmpty);
  });

  testWidgets(
    'pengaturan oli memilih dasar pengingat dan hanya menampilkan interval terkait',
    (tester) async {
      final repository = _MemoryMotorDataRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: OilReminderPage(
            loadMotorData: LoadMotorData(repository),
            saveMotorData: SaveMotorData(repository),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Pengaturan motor').last);
      await tester.pumpAndSettle();

      expect(find.text('Dasar pengingat'), findsOneWidget);
      expect(find.text('Interval jarak'), findsOneWidget);
      expect(find.text('Interval waktu'), findsOneWidget);

      await tester.tap(find.text('Jarak'));
      await tester.pumpAndSettle();
      expect(find.text('Interval jarak'), findsOneWidget);
      expect(find.text('Interval waktu'), findsNothing);

      await tester.tap(find.text('Waktu'));
      await tester.pumpAndSettle();
      expect(find.text('Interval jarak'), findsNothing);
      expect(find.text('Interval waktu'), findsOneWidget);
    },
  );

  testWidgets('menolak kilometer servis yang melebihi odometer saat ini', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repository = _MemoryMotorDataRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: OilReminderPage(
          loadMotorData: LoadMotorData(repository),
          saveMotorData: SaveMotorData(repository),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Pengaturan motor').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '10000');
    await tester.enterText(find.byType(TextFormField).at(1), '12000');
    await tester.ensureVisible(find.text('Simpan data motor'));
    await tester.tap(find.text('Simpan data motor'));
    await tester.pumpAndSettle();

    expect(
      find.text('Angka ini tidak boleh melebihi kilometer saat ini.'),
      findsOneWidget,
    );
  });

  testWidgets('halaman Riwayat mengelompokkan catatan dan bisa difilter', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryView(
            data: MotorData(
              currentOdometer: 30000,
              lastOilOdometer: 29000,
              oilInterval: 3000,
              serviceHistory: [
                ServiceRecord(
                  date: DateTime(2026, 9, 15),
                  odometer: 29000,
                  item: 'Ganti oli mesin',
                  workshop: 'Bengkel Jaya',
                  cost: 85000,
                ),
              ],
              odometerLogs: [
                OdometerEntry(
                  kilometers: 30000,
                  date: DateTime(2026, 8, 2),
                  source: 'manual',
                ),
              ],
            ),
            tripRepository: _MemoryTripRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Semua · 2'), findsOneWidget);
    expect(find.text('Servis · 1'), findsOneWidget);
    expect(find.text('KM · 1'), findsOneWidget);
    expect(find.text('SEP 2026'), findsOneWidget);
    expect(find.text('AGU 2026'), findsOneWidget);
    // Satu di ringkasan biaya, satu di timeline.
    expect(find.text('Ganti oli mesin'), findsNWidgets(2));
    expect(find.text('Kilometer diperbarui'), findsOneWidget);

    await tester.tap(find.text('Servis · 1'));
    await tester.pumpAndSettle();
    expect(find.text('Ganti oli mesin'), findsNWidgets(2));
    expect(find.text('Kilometer diperbarui'), findsNothing);
    expect(find.text('AGU 2026'), findsNothing);

    await tester.tap(find.text('KM · 1'));
    await tester.pumpAndSettle();
    // Entri servis hilang dari timeline; ringkasan biaya tetap menampilkannya.
    expect(find.text('Ganti oli mesin'), findsOneWidget);
    expect(find.text('Kilometer diperbarui'), findsOneWidget);
    expect(find.text('SEP 2026'), findsNothing);

    await tester.tap(find.text('Semua · 2'));
    await tester.pumpAndSettle();
    expect(find.text('Ganti oli mesin'), findsNWidgets(2));
    expect(find.text('Kilometer diperbarui'), findsOneWidget);
    expect(find.text('SEP 2026'), findsOneWidget);
    expect(find.text('AGU 2026'), findsOneWidget);
  });

  testWidgets('halaman Riwayat tetap rapi di layar 360 dp', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryView(
            data: MotorData(
              currentOdometer: 30000,
              lastOilOdometer: 29000,
              oilInterval: 3000,
              serviceHistory: [
                ServiceRecord(
                  date: DateTime(2026, 9, 15),
                  odometer: 29000,
                  item: 'Ganti oli mesin dan filter udara',
                  workshop: 'Bengkel Jaya Motor',
                  cost: 1250000,
                  notes: 'Pakai oli sintetik 10W-40.',
                ),
              ],
              odometerLogs: [
                OdometerEntry(
                  kilometers: 30000,
                  date: DateTime(2026, 9, 2),
                  source: 'manual',
                ),
              ],
            ),
            tripRepository: _MemoryTripRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // Satu di ringkasan biaya, satu di timeline.
    expect(find.text('Ganti oli mesin dan filter udara'), findsNWidgets(2));
    expect(find.text('SEP 2026'), findsOneWidget);
    expect(find.text('Semua · 2'), findsOneWidget);
    expect(find.text('Servis · 1'), findsOneWidget);
    expect(find.text('KM · 1'), findsOneWidget);
  });
}
