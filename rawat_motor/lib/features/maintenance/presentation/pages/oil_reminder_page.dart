import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:image_picker/image_picker.dart';

import '../../../../core/brand/brand.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/rawatin_page_transition.dart';
import '../../../../core/utils/date_labels.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/vehicle_age.dart';
import '../../data/repositories/default_interval_repository.dart';
import '../../domain/entities/maintenance_component.dart';
import '../../domain/entities/maintenance_catalog.dart';
import '../../domain/entities/maintenance_motor_catalog.dart';
import '../../domain/entities/motor_data.dart';
import '../../domain/entities/odometer_entry.dart';
import '../../domain/entities/service_record.dart';
import '../../domain/services/component_filter.dart';
import '../../domain/services/component_schedule_calculator.dart';
import '../../domain/services/maintenance_notification_service.dart';
import '../../domain/services/record_component_service.dart';
import '../../domain/services/oil_schedule_calculator.dart';
import '../../domain/use_cases/load_motor_data.dart';
import '../../domain/use_cases/save_motor_data.dart';
import '../../../profile/domain/entities/driver_motor_profile.dart';
import '../../../profile/data/services/supabase_config.dart';
import '../../../profile/presentation/widgets/vehicle_avatar.dart';
import '../../../profile/presentation/widgets/vehicle_photo_viewer.dart';
import '../../../../core/services/vehicle_photo_service.dart';
import '../../../trips/data/repositories/local_trip_repository.dart';
import '../../../trips/presentation/pages/trip_record_page.dart';
import 'history_view.dart';
import 'oil_guide_page.dart';
import './ai_assistant_page.dart';
import '../../data/services/ai_service_factory.dart';
import '../../data/services/account_ai_personalization_repository.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/ai_assistant_card.dart';
import '../widgets/ai_orb.dart';
import '../widgets/common_widgets.dart';
import '../widgets/part_widgets.dart';
import '../widgets/app_shell.dart';
import '../widgets/rawatin_floating_nav_bar.dart';
import '../widgets/dashboard_widgets.dart';
import '../widgets/cost_summary_card.dart';

class OilReminderPage extends StatefulWidget {
  const OilReminderPage({
    required this.loadMotorData,
    required this.saveMotorData,
    this.profile,
    this.onEditProfile,
    this.onSignOut,
    this.onBackupVehicles,
    this.onRestoreVehicles,
    this.onUploadAttachments,
    this.onOpenAccountProfile,
    this.onSelectVehicle,
    this.onAddVehicle,
    this.onManageVehicles,
    this.vehicles = const [],
    this.vehicleCount = 1,
    this.catalog,
    super.key,
  });

  final LoadMotorData loadMotorData;
  final SaveMotorData saveMotorData;
  final DriverMotorProfile? profile;
  final VoidCallback? onEditProfile;
  final VoidCallback? onSignOut;
  final VoidCallback? onBackupVehicles;
  final VoidCallback? onRestoreVehicles;
  final VoidCallback? onUploadAttachments;
  final VoidCallback? onOpenAccountProfile;
  final ValueChanged<DriverMotorProfile>? onSelectVehicle;
  final VoidCallback? onAddVehicle;
  final VoidCallback? onManageVehicles;
  final int vehicleCount;
  final List<DriverMotorProfile> vehicles;

  /// Katalog opsional untuk pengujian atau pemuatan awal.
  final MaintenanceCatalog? catalog;

  @override
  State<OilReminderPage> createState() => _OilReminderPageState();
}

class _OilReminderPageState extends State<OilReminderPage> {
  final _formKey = GlobalKey<FormState>();
  final _currentController = TextEditingController();
  final _lastOilController = TextEditingController();
  final _intervalController = TextEditingController(text: '3000');
  final _monthsController = TextEditingController(text: '3');
  MotorData? _motorData;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isRefreshing = false;
  ReminderBasis _reminderBasis = ReminderBasis.whicheverFirst;
  AppSection _selectedSection = AppSection.home;
  ComponentScheduleStatus? _dashboardStatusFilter;
  String _partsFilter = 'Semua';
  List<MaintenanceComponent> _components = const [];
  List<MaintenanceMotor> _maintenanceMotors = const [];
  bool _catalogFailed = false;
  bool _reminderShown = false;
  final _notificationService = MaintenanceNotificationService();

  @override
  void initState() {
    super.initState();
    _loadSavedData();
    final catalog = widget.catalog;
    if (catalog != null) {
      _components = catalog.components;
    } else {
      _loadDefaultIntervals();
    }
  }

  Future<void> _loadDefaultIntervals() async {
    try {
      final catalog = await const DefaultIntervalRepository().load();
      final motors = await const DefaultIntervalRepository().loadMotors();
      if (!mounted) return;
      setState(() {
        _components = catalog.components;
        _maintenanceMotors = motors.motors;
      });
      _showLocalReminderIfNeeded(_motorData);
      _syncNotificationSchedules();
    } catch (_) {
      if (!mounted) return;
      setState(() => _catalogFailed = true);
      _showMessage('Data interval perawatan tidak dapat dimuat.');
    }
  }

  void _showLocalReminderIfNeeded(MotorData? data) {
    if (_reminderShown || data == null || !mounted) return;
    final due = _visibleParts()
        .map((part) => (part: part, schedule: _componentSchedule(part, data)))
        .where((item) => item.schedule?.status == ComponentScheduleStatus.due)
        .toList();
    if (due.isEmpty) return;
    _reminderShown = true;
    final names = due.take(2).map((item) => item.part.name).join(' dan ');
    _notificationService.showDueReminder(due.map((item) => item.part).toList());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _showMessage(
        'Pengingat Rawatin: $names sudah waktunya diperiksa atau diganti.',
      );
    });
  }

  Future<void> _loadSavedData() async {
    try {
      final data = await widget.loadMotorData();
      if (!mounted) return;
      setState(() {
        _motorData = data;
        _reminderBasis = data?.reminderBasis ?? ReminderBasis.whicheverFirst;
        _isLoading = false;
        if (data != null) {
          _currentController.text = data.currentOdometer.toString();
          _lastOilController.text = data.lastOilOdometer.toString();
          _intervalController.text = data.oilInterval.toString();
          _monthsController.text = (data.oilIntervalMonths ?? 3).toString();
        }
      });
      _showLocalReminderIfNeeded(data);
      _syncNotificationSchedules();
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showMessage('Data tersimpan tidak dapat dibaca. Coba simpan ulang.');
    }
  }

  Future<void> _handleRefresh({bool showFeedback = false}) async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      await _loadSavedData();
      if (_components.isEmpty && widget.catalog == null) {
        await _loadDefaultIntervals();
      }
      if (!mounted) return;
      if (showFeedback) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showMessage('Data perawatan diperbarui.');
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  Future<void> _syncNotificationSchedules() async {
    final data = _motorData;
    if (data == null || _components.isEmpty) return;
    try {
      await _notificationService.requestPermission();
      await _notificationService.syncTimeReminders(
        data: data,
        components: _visibleParts(),
      );
    } catch (_) {
      // Snackbar tetap menjadi fallback jika izin atau scheduler perangkat
      // belum tersedia.
    }
  }

  @override
  void dispose() {
    _currentController.dispose();
    _lastOilController.dispose();
    _intervalController.dispose();
    _monthsController.dispose();
    super.dispose();
  }

  Future<bool> _saveMotorData() async {
    if (!_formKey.currentState!.validate()) return false;
    final previousDate = _motorData?.lastOilChangeDate;
    final lastOil = int.parse(_lastOilController.text);
    final interval = _reminderBasis == ReminderBasis.time
        ? (_motorData?.oilInterval ?? 3000)
        : int.parse(_intervalController.text);
    final months = _reminderBasis == ReminderBasis.distance
        ? (_motorData?.oilIntervalMonths ?? 3)
        : int.parse(_monthsController.text);
    final previousOilState = _findComponentState(_motorData, 'Oli mesin');
    final oilState = ComponentMaintenanceState(
      componentName: 'Oli mesin',
      lastServicedKm: lastOil,
      intervalKmOverride: interval,
      intervalMonthsOverride: months,
      lastServicedAt: previousDate ?? previousOilState?.lastServicedAt,
    );
    final data = MotorData(
      currentOdometer: int.parse(_currentController.text),
      lastOilOdometer: lastOil,
      oilInterval: interval,
      oilIntervalMonths: months,
      reminderBasis: _reminderBasis,
      lastOilChangeDate: previousDate,
      odometerLogs: _appendOdometerLog(
        _motorData?.odometerLogs ?? const [],
        int.parse(_currentController.text),
        'manual',
      ),
      serviceHistory: _motorData?.serviceHistory ?? const [],
      componentStates: _replaceComponentState(
        _motorData?.componentStates ?? const [],
        oilState,
      ),
    );
    setState(() => _isSaving = true);
    try {
      await widget.saveMotorData(data);
      if (!mounted) return false;
      setState(() => _motorData = data);
      await _syncNotificationSchedules();
      if (!mounted) return false;
    } catch (_) {
      _showMessage('Data gagal disimpan. Periksa ruang penyimpanan perangkat.');
      return false;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
    FocusScope.of(context).unfocus();
    _showMessage('Data motor siap dipakai untuk menghitung jadwal.');
    return true;
  }

  Future<void> _recordOilChange() async {
    final data = _motorData;
    if (data == null) return;
    final service = ServiceRecord(
      date: DateTime.now(),
      odometer: data.currentOdometer,
      item: 'Oli mesin',
    );
    final currentState = _findComponentState(data, 'Oli mesin');
    final oilState = ComponentMaintenanceState(
      componentName: 'Oli mesin',
      lastServicedKm: data.currentOdometer,
      intervalKmOverride: currentState?.intervalKmOverride ?? data.oilInterval,
      intervalMonthsOverride:
          currentState?.intervalMonthsOverride ?? data.oilIntervalMonths,
      lastServicedAt: service.date,
    );
    final updated = data.copyWith(
      lastOilOdometer: data.currentOdometer,
      lastOilChangeDate: service.date,
      odometerLogs: _appendOdometerLog(
        data.odometerLogs,
        data.currentOdometer,
        'servis',
      ),
      serviceHistory: [...data.serviceHistory, service],
      componentStates: _replaceComponentState(data.componentStates, oilState),
    );
    try {
      await widget.saveMotorData(updated);
    } catch (_) {
      _showMessage('Ganti oli belum dicatat karena data gagal disimpan.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _motorData = updated;
      _lastOilController.text = data.currentOdometer.toString();
    });
    await _syncNotificationSchedules();
    _showMessage('Ganti oli dicatat pada ${formatKm(data.currentOdometer)}.');
  }

  ComponentMaintenanceState? _findComponentState(
    MotorData? data,
    String componentName,
  ) {
    if (data == null) return null;
    final componentId = _components
        .where((component) => component.name == componentName)
        .firstOrNull
        ?.id;
    for (final state in data.componentStates) {
      if (state.componentName == componentName ||
          (componentId != null && state.componentId == componentId)) {
        return state;
      }
    }
    return null;
  }

  List<ComponentMaintenanceState> _replaceComponentState(
    List<ComponentMaintenanceState> states,
    ComponentMaintenanceState state,
  ) => [
    ...states.where((item) => item.componentName != state.componentName),
    state,
  ];

  List<OdometerEntry> _appendOdometerLog(
    List<OdometerEntry> logs,
    int km,
    String source,
  ) {
    if (logs.isNotEmpty && km <= logs.last.kilometers) return logs;
    return [
      ...logs,
      OdometerEntry(kilometers: km, date: DateTime.now(), source: source),
    ];
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 800;
        return Scaffold(
          // Biarkan konten halaman lewat di belakang navbar kapsul agar slot
          // navigasi tidak tampak seperti panel putih terpisah.
          extendBody: !wide,
          backgroundColor: AppPalette.canvas,
          body: SafeArea(
            child: Row(
              children: [
                if (wide)
                  RawatinSidebar(
                    selected: _selectedSection,
                    onSelect: _selectSection,
                    profile: widget.profile,
                    onOpenSettings: _showOilReminderSettings,
                  ),
                Expanded(
                  child: Column(
                    children: [
                      RawatinTopBar(
                        title: _sectionTitle,
                        profile: widget.profile,
                        onEditProfile: widget.onEditProfile,
                        onSignOut: widget.onSignOut,
                        onBackupVehicles: widget.onBackupVehicles,
                        onRestoreVehicles: widget.onRestoreVehicles,
                        onUploadAttachments: widget.onUploadAttachments,
                        onOpenAccountProfile: widget.onOpenAccountProfile,
                        vehicleCount: widget.vehicleCount,
                        onSelectVehicle: widget.onSelectVehicle,
                        onAddVehicle: widget.onAddVehicle,
                        onManageVehicles: widget.onManageVehicles,
                        vehicles: widget.vehicles,
                        onOpenSettings: _showOilReminderSettings,
                      ),
                      Expanded(
                        child: RawatinPageTransition(
                          key: ValueKey(_selectedSection),
                          child: switch (_selectedSection) {
                            AppSection.home => _buildDashboard(),
                            AppSection.history => HistoryView(
                              data: _motorData,
                              vehicleId: widget.profile?.id ?? 'vehicle-1',
                            ),
                            AppSection.trips => _buildTripsPage(),
                            AppSection.care => _buildPartsPage(),
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: wide ? null : _buildMobileNavigation(),
          floatingActionButton: AiServiceFactory.featureEnabled
              ? FloatingActionButton.extended(
                  onPressed: _openAiAssistant,
                  tooltip: 'Tanya ${Brand.assistantName}',
                  icon: const AiOrb(size: 28, iconSize: 16),
                  label: const Text('Tanya AI'),
                  backgroundColor: AppPalette.surface,
                  foregroundColor: AppPalette.ink,
                  elevation: 5,
                )
              : null,
        );
      },
    );
  }

  void _selectSection(AppSection section) => setState(() {
    _selectedSection = section;
    _dashboardStatusFilter = null;
  });

  Widget _buildTripsPage() => SingleChildScrollView(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: widget.profile == null
                ? null
                : () async {
                    await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => TripRecordPage(
                          vehicleId: widget.profile!.id,
                          repository: LocalTripRepository(),
                          onAddOdometer: _addTripDistanceToOdometer,
                        ),
                      ),
                    );
                    if (mounted) setState(() {});
                  },
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Mulai perjalanan'),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (widget.profile != null)
          TripHistorySection(
            key: ValueKey('trip-history-${widget.profile!.id}'),
            vehicleId: widget.profile!.id,
            repository: LocalTripRepository(),
          ),
      ],
    ),
  );

  Future<bool> _addTripDistanceToOdometer(int kilometers) async {
    if (kilometers <= 0) {
      _showMessage('Jarak perjalanan terlalu kecil untuk ditambahkan.');
      return false;
    }
    final confirmed = await _confirmTripOdometerUpdate(kilometers);
    if (!confirmed || !mounted) return false;
    final current = _motorData?.currentOdometer ?? 0;
    final updatedKm = current + kilometers;
    final data = _motorData;
    final List<OdometerEntry> logs = [
      ...(data?.odometerLogs ?? const []),
      OdometerEntry(
        kilometers: updatedKm,
        date: DateTime.now(),
        source: 'perjalanan',
      ),
    ];
    final updated = data == null
        ? MotorData(
            currentOdometer: updatedKm,
            lastOilOdometer: 0,
            oilInterval: 3000,
            odometerLogs: logs,
          )
        : data.copyWith(currentOdometer: updatedKm, odometerLogs: logs);
    await _saveComponentData(updated);
    return _motorData?.currentOdometer == updatedKm;
  }

  Future<bool> _confirmTripOdometerUpdate(int kilometers) async {
    final current = _motorData?.currentOdometer ?? 0;
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Konfirmasi Update KM'),
            content: Text(
              'Odometer akan diperbarui dari ${formatKm(current)} menjadi ${formatKm(current + kilometers)} berdasarkan jarak GPS perjalanan. Jarak GPS dapat sedikit berbeda dari speedometer.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Konfirmasi'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Widget _buildMobileNavigation() => RawatinFloatingNavBar(
    selected: _selectedSection,
    onSelect: _selectSection,
  );

  String get _sectionTitle => _selectedSection.label;

  Widget _buildOdometerHero() {
    final colors = RawatinColors.of(context);
    final km = _motorData?.currentOdometer;
    final schedules = _motorData == null
        ? <ComponentSchedule>[]
        : _visibleParts()
              .map((part) => _componentSchedule(part, _motorData!))
              .whereType<ComponentSchedule>()
              .toList();
    int count(ComponentScheduleStatus status) =>
        schedules.where((item) => item.status == status).length;
    final due = count(ComponentScheduleStatus.due);
    final soon = count(ComponentScheduleStatus.soon);
    final safe = count(ComponentScheduleStatus.safe);
    final incompleteSchedules = schedules
        .where(
          (item) =>
              item.status == ComponentScheduleStatus.noData ||
              item.status == ComponentScheduleStatus.notConfigured,
        )
        .length;
    final attention = due + soon;
    final allClear = km != null && attention == 0 && incompleteSchedules == 0;
    final statusText = km == null
        ? 'Mulai dengan mencatat kilometer motor'
        : attention > 0
        ? '$attention hal perlu perhatian'
        : incompleteSchedules > 0
        ? '$incompleteSchedules jadwal perlu dilengkapi'
        : 'Semua jadwal terkendali';

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.ink,
        borderRadius: BorderRadius.circular(AppRadii.xl),
        border: Border.all(
          color: colors.white.withValues(alpha: 0.08),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.1),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: HeroBackdropPainter(
                stripe: colors.primary,
                accent: colors.accent,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'ODOMETER SEKARANG',
                        style: AppType.eyebrow.copyWith(
                          color: colors.white.withValues(alpha: 0.75),
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                    Icon(
                      AppIcons.speed,
                      size: 19,
                      color: colors.white.withValues(alpha: 0.5),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (km == null)
                  Text(
                    'Belum dicatat',
                    style: AppType.km.copyWith(
                      fontSize: 40,
                      color: colors.white,
                    ),
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        child: CountUpOdometer(
                          value: km,
                          style: AppType.km.copyWith(
                            fontSize: 60,
                            color: colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'km',
                        style: AppType.metric.copyWith(
                          color: colors.white.withValues(alpha: 0.65),
                          fontSize: 20,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                if (km != null) ...[
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      HeroStat(
                        label: 'Waktunya',
                        value: due,
                        color: colors.due,
                        soft: colors.dueSoft,
                        icon: AppIcons.due,
                        onTap: () =>
                            _openDashboardStatus(ComponentScheduleStatus.due),
                      ),
                      HeroStat(
                        label: 'Segera',
                        value: soon,
                        color: colors.soon,
                        soft: colors.soonSoft,
                        icon: AppIcons.soon,
                        onTap: () =>
                            _openDashboardStatus(ComponentScheduleStatus.soon),
                      ),
                      HeroStat(
                        label: 'Aman',
                        value: safe,
                        color: colors.safe,
                        soft: colors.safeSoft,
                        icon: AppIcons.check,
                        onTap: () =>
                            _openDashboardStatus(ComponentScheduleStatus.safe),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Icon(
                      allClear
                          ? AppIcons.checkCircle
                          : attention > 0
                          ? AppIcons.info
                          : AppIcons.tune,
                      color: allClear
                          ? colors.safeSoft
                          : attention > 0
                          ? colors.accent
                          : colors.white.withValues(alpha: 0.7),
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        statusText,
                        style: TextStyle(
                          color: colors.white.withValues(alpha: 0.9),
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _updateOdometer,
                  icon: const Icon(AppIcons.speed),
                  label: const Text('Update KM'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                ),
                if (allClear) ...[
                  const SizedBox(height: 12),
                  const FinishBanner(
                    title: 'Semua aman',
                    subtitle:
                        'Gas terus! Cek lagi setelah kilometer bertambah.',
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openDashboardStatus(ComponentScheduleStatus status) {
    setState(() {
      _partsFilter = 'Semua';
      _dashboardStatusFilter = status;
      _selectedSection = AppSection.care;
    });
  }

  void _openCareAll() {
    setState(() {
      _partsFilter = 'Semua';
      _dashboardStatusFilter = null;
      _selectedSection = AppSection.care;
    });
  }

  void _clearDashboardStatusFilter() {
    if (_dashboardStatusFilter == null) return;
    setState(() => _dashboardStatusFilter = null);
  }

  Widget _buildDashboard() => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.xxl,
      AppSpacing.lg,
      AppSpacing.xxxl,
    ),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: DashboardHeader(profile: widget.profile)),
                TextButton.icon(
                  onPressed: () => _selectSection(AppSection.care),
                  icon: const Icon(AppIcons.arrowForward, size: 16),
                  label: const Text('Semua'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            _buildProfileCard(),
            const SizedBox(height: AppSpacing.lg),
            _buildOdometerHero(),
            const SizedBox(height: AppSpacing.lg),
            const RawatinSectionHeading(
              eyebrow: 'JADWAL MOTOR',
              title: 'Jadwal motormu',
            ),
            const SizedBox(height: AppSpacing.md),
            _buildDashboardMaintenanceSummary(),
            if (AiServiceFactory.featureEnabled) ...[
              const SizedBox(height: AppSpacing.lg),
              AiAssistantCard(onTap: _openAiAssistant),
            ],
            const SizedBox(height: AppSpacing.xl),
            const RawatinSafetyNote(),
          ],
        ),
      ),
    ),
  );

  Future<void> _updateOdometer() async {
    final data = _motorData;
    final controller = _currentController
      ..text = (data?.currentOdometer ?? 0).toString();
    String? error;
    final updatedKm = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              8,
              20,
              20 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const RawatinSheetHeading(
                    eyebrow: 'ODOMETER',
                    title: 'Update KM',
                    icon: AppIcons.speed,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Kilometer sekarang',
                      suffixText: 'km',
                    ),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: RawatinColors.of(context).due,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () {
                      final km = int.tryParse(controller.text.trim());
                      if (km == null || km < 0) {
                        setSheetState(
                          () => error = 'Masukkan angka kilometer yang valid.',
                        );
                        return;
                      }
                      Navigator.pop(sheetContext, km);
                    },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    child: const Text('Simpan'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (updatedKm == null ||
        (data != null && updatedKm == data.currentOdometer)) {
      return;
    }
    final isCorrection = data != null && updatedKm < data.currentOdometer;
    if (isCorrection) {
      final confirmed = await _confirmOdometerCorrection(
        data.currentOdometer,
        updatedKm,
      );
      if (!confirmed || !mounted) return;
    }
    final updated = data == null
        ? MotorData(
            currentOdometer: updatedKm,
            lastOilOdometer: 0,
            oilInterval: 3000,
            odometerLogs: _appendOdometerLog(const [], updatedKm, 'manual'),
          )
        : data.copyWith(
            currentOdometer: updatedKm,
            odometerLogs: isCorrection
                ? [
                    ...data.odometerLogs,
                    OdometerEntry(
                      kilometers: updatedKm,
                      date: DateTime.now(),
                      source: 'koreksi',
                    ),
                  ]
                : _appendOdometerLog(data.odometerLogs, updatedKm, 'manual'),
          );
    await _saveComponentData(updated);
    if (mounted && _motorData == updated) {
      _currentController.text = updatedKm.toString();
      _showMessage('KM berhasil diperbarui ke ${formatKm(updatedKm)}.');
    }
  }

  Future<bool> _confirmOdometerCorrection(
    int previousKm,
    int correctedKm,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Koreksi kilometer?'),
          content: Text(
            'Angka ${formatKm(correctedKm)} lebih rendah dari catatan sebelumnya (${formatKm(previousKm)}). Kalau catatan lama hanya data dummy atau angka sebelumnya keliru, kamu bisa melanjutkan. Riwayat lama tetap disimpan dan jadwal servis akan dihitung ulang dari angka ini.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Periksa lagi'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Simpan koreksi'),
            ),
          ],
        ),
      ) ??
      false;

  Widget _buildPartsPage() {
    final data = _motorData;
    final isNarrow = MediaQuery.sizeOf(context).width < 600;
    final allVisibleComponents = _visibleParts();
    final attentionCount = allVisibleComponents.where((component) {
      final status = _componentStatus(component, data);
      return status == ComponentScheduleStatus.due ||
          status == ComponentScheduleStatus.soon;
    }).length;
    final incompleteCount = allVisibleComponents
        .where(
          (component) => switch (_componentStatus(component, data)) {
            ComponentScheduleStatus.noData ||
            ComponentScheduleStatus.notConfigured => true,
            _ => false,
          },
        )
        .length;
    final safeCount =
        allVisibleComponents.length - attentionCount - incompleteCount;
    final visibleComponents =
        allVisibleComponents.where((component) {
          final status = _componentStatus(component, data);
          if (_partsFilter == 'Perlu perhatian' &&
              status != ComponentScheduleStatus.due &&
              status != ComponentScheduleStatus.soon) {
            return false;
          }
          if (_partsFilter == 'Lengkapi jadwal' &&
              status != ComponentScheduleStatus.noData &&
              status != ComponentScheduleStatus.notConfigured) {
            return false;
          }
          if (_partsFilter == 'Aman' &&
              status != ComponentScheduleStatus.safe) {
            return false;
          }
          final filter = _dashboardStatusFilter;
          if (filter == null) return true;
          return status == filter;
        }).toList()..sort(
          (a, b) =>
              _componentUrgency(a, data).compareTo(_componentUrgency(b, data)),
        );
    return RefreshIndicator(
      onRefresh: () => _handleRefresh(showFeedback: true),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          isNarrow ? AppSpacing.lg : AppSpacing.xxl,
          AppSpacing.lg,
          AppSpacing.xxxl,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RawatinScreenIntro(
                  eyebrow: 'KOMPONEN & PERAWATAN',
                  title: 'Jadwal perawatan',
                  compact: isNarrow,
                  description: isNarrow
                      ? 'Interval perkiraan, bukan spesifikasi resmi. Ikuti buku manual atau saran bengkel.'
                      : 'Interval adalah perkiraan umum: bukan spesifikasi resmi. Ikuti buku manual atau saran bengkel.',
                  action: IconButton.outlined(
                    tooltip: 'Muat ulang data',
                    onPressed: _isRefreshing
                        ? null
                        : () => _handleRefresh(showFeedback: true),
                    icon: _isRefreshing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded),
                  ),
                ),
                if (widget.profile != null) ...[
                  SizedBox(height: isNarrow ? AppSpacing.md : AppSpacing.lg),
                  Row(
                    children: [
                      RawatinInfoChip(
                        icon: AppIcons.vehicle,
                        label:
                            '${widget.profile!.brand} ${widget.profile!.model}',
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          [
                            ?_motorTypeLabel,
                            ?_coolingLabel,
                            ?_frontBrakeLabel,
                            '${allVisibleComponents.length} komponen',
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: RawatinColors.of(context).muted,
                            fontSize: 11.5,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                SizedBox(height: isNarrow ? AppSpacing.lg : AppSpacing.xl),
                if (data != null && allVisibleComponents.isNotEmpty) ...[
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      _partsFilterChip('Semua', allVisibleComponents.length),
                      _partsFilterChip('Perlu perhatian', attentionCount),
                      if (incompleteCount > 0)
                        _partsFilterChip('Lengkapi jadwal', incompleteCount),
                      _partsFilterChip('Aman', safeCount),
                    ],
                  ),
                  SizedBox(height: isNarrow ? AppSpacing.md : AppSpacing.lg),
                ],
                if (_dashboardStatusFilter != null) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: InputChip(
                      avatar: const Icon(Icons.filter_alt_rounded, size: 18),
                      label: Text(
                        'Status: ${_statusFilterLabel(_dashboardStatusFilter!)}',
                      ),
                      onDeleted: _clearDashboardStatusFilter,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (data == null) ...[
                  RawatinCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const RawatinSectionHeading(
                          eyebrow: 'LANGKAH PERTAMA',
                          title: 'Mulai dari odometer',
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'Mulai dengan KM motor sekarang dan KM ganti oli terakhir. Jika lupa angka persisnya, perkiraan terbaikmu boleh dipakai dan bisa diubah nanti.',
                          style: TextStyle(
                            color: RawatinColors.of(context).muted,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        FilledButton.icon(
                          onPressed: _showOilReminderSettings,
                          icon: const Icon(AppIcons.play),
                          label: const Text('Atur kilometer motor'),
                        ),
                      ],
                    ),
                  ),
                ] else if (_components.isEmpty) ...[
                  RawatinCard(
                    child: _catalogFailed
                        ? Text(
                            'Data interval perawatan tidak dapat dimuat. Periksa file data default.',
                            style: TextStyle(
                              color: RawatinColors.of(context).muted,
                            ),
                          )
                        : const Center(child: CircularProgressIndicator()),
                  ),
                ] else if (visibleComponents.isEmpty) ...[
                  RawatinCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _dashboardStatusFilter == null
                              ? 'Belum ada komponen yang cocok dengan profil motor.'
                              : 'Tidak ada komponen berstatus ${_statusFilterLabel(_dashboardStatusFilter!)}.',
                          style: TextStyle(
                            color: RawatinColors.of(context).muted,
                          ),
                        ),
                        if (_dashboardStatusFilter != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          TextButton(
                            onPressed: _clearDashboardStatusFilter,
                            child: const Text('Tampilkan semua status'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ] else ...[
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 600 ? 2 : 1;
                      final width =
                          (constraints.maxWidth - (columns - 1) * 16) / columns;
                      return Wrap(
                        spacing: AppSpacing.lg,
                        runSpacing: isNarrow ? AppSpacing.md : AppSpacing.lg,
                        children: [
                          for (final component in visibleComponents)
                            SizedBox(
                              width: width,
                              child: _buildComponentCard(component, data),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _partsFilterChip(String label, int count) {
    final colors = RawatinColors.of(context);
    final selected = _partsFilter == label;
    return FilterChip(
      selected: selected,
      label: Text('$label · $count'),
      onSelected: (_) => setState(() => _partsFilter = label),
      showCheckmark: false,
      selectedColor: colors.accentSoft,
      backgroundColor: colors.surface,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? colors.accent : colors.line,
          width: selected ? 1.4 : 1,
        ),
      ),
      labelStyle: TextStyle(
        color: selected ? colors.accent : colors.inkSoft,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }

  String _statusFilterLabel(ComponentScheduleStatus status) => switch (status) {
    ComponentScheduleStatus.due => 'Waktunya',
    ComponentScheduleStatus.soon => 'Segera',
    ComponentScheduleStatus.safe => 'Aman',
    ComponentScheduleStatus.noData => 'Lengkapi jadwal',
    ComponentScheduleStatus.notConfigured => 'Lengkapi jadwal',
  };

  MaintenanceMotor? get _selectedMaintenanceMotor {
    final profile = widget.profile;
    if (profile == null) return null;
    for (final motor in _maintenanceMotors) {
      if (profile.maintenanceMotorId == motor.id) return motor;
      final normalized = '${profile.brand} ${profile.model}'.toLowerCase();
      if (normalized.contains(motor.name.toLowerCase()) ||
          (motor.id == 'yamaha-mio-gear-2024' && normalized.contains('gear')) ||
          (motor.id == 'yamaha-nmax-turbo-yecvt' &&
              normalized.contains('nmax turbo')) ||
          (motor.id == 'yamaha-aerox-alpha-turbo-yecvt' &&
              normalized.contains('aerox alpha turbo')) ||
          (motor.id == 'honda-beat-k0j' && normalized.contains('beat')) ||
          (motor.id == 'honda-vario-125-kzr' && normalized.contains('kzr'))) {
        return motor;
      }
    }
    return null;
  }

  List<MaintenanceComponent> _visibleParts() {
    final motor = _selectedMaintenanceMotor;
    final source = motor == null
        ? _components
        : filterPartsForMotor(parts: _components, motor: motor);
    return filterMaintenanceComponents(
      components: source,
      motorType: widget.profile?.motorType,
      cooling: motor?.cooling == 'TODO_VERIFY'
          ? null
          : motor?.cooling ?? widget.profile?.cooling,
      frontBrake: widget.profile?.frontBrake,
      transmission: motor?.transmission == 'TODO_VERIFY'
          ? widget.profile?.transmission
          : motor?.transmission ?? widget.profile?.transmission,
    );
  }

  ComponentSchedule? _componentSchedule(
    MaintenanceComponent component,
    MotorData data,
  ) {
    final state = _findComponentState(data, component.name);
    final lastServicedKm =
        state?.lastServicedKm ??
        (component.name == 'Oli mesin' && data.lastOilOdometer > 0
            ? data.lastOilOdometer
            : null);
    final interval =
        state?.intervalKmOverride ??
        (component.userIntervalKmOnly
            ? 0
            : component.name == 'Oli mesin'
            ? data.oilInterval
            : component.intervalKm);
    if (component.userIntervalKmOnly && interval <= 0) {
      return const ComponentSchedule(
        targetKm: 0,
        remainingKm: 0,
        status: ComponentScheduleStatus.notConfigured,
      );
    }
    final isOil = component.id == 'oli-mesin' || component.name == 'Oli mesin';
    final months = state?.intervalMonthsOverride == 0
        ? null
        : state?.intervalMonthsOverride ??
              (component.userIntervalKmOnly
                  ? null
                  : isOil
                  ? data.oilIntervalMonths
                  : component.intervalMonths);
    return const ComponentScheduleCalculator().calculate(
      currentOdometer: data.currentOdometer,
      intervalKm: isOil && data.reminderBasis == ReminderBasis.time
          ? 0
          : interval,
      lastServicedKm: lastServicedKm,
      intervalMonths: isOil && data.reminderBasis == ReminderBasis.distance
          ? null
          : months,
      lastServicedAt:
          state?.lastServicedAt ??
          (component.id == 'oli-mesin' ? data.lastOilChangeDate : null),
    );
  }

  /// Status ringkas untuk filter dan hitungan.
  ///
  /// Komponen tanpa catatan servis tidak dianggap "perlu perhatian"; ia
  /// masuk kategori tersendiri supaya pengguna tahu datanya belum lengkap.
  ComponentScheduleStatus _componentStatus(
    MaintenanceComponent component,
    MotorData? data,
  ) {
    if (data == null) return ComponentScheduleStatus.noData;
    if (component.userIntervalKmOnly &&
        (_findComponentState(data, component.name)?.intervalKmOverride ?? 0) <=
            0) {
      return ComponentScheduleStatus.notConfigured;
    }
    return _componentSchedule(component, data)?.status ??
        ComponentScheduleStatus.noData;
  }

  int _componentUrgency(MaintenanceComponent component, MotorData? data) {
    if (data == null) return 3;
    final schedule = _componentSchedule(component, data);
    if (schedule == null) return 3;
    if (component.userIntervalKmOnly &&
        (_findComponentState(data, component.name)?.intervalKmOverride ?? 0) <=
            0) {
      return 2;
    }
    return switch (schedule.status) {
      ComponentScheduleStatus.due => 0,
      ComponentScheduleStatus.soon => 1,
      ComponentScheduleStatus.notConfigured => 2,
      ComponentScheduleStatus.noData => 3,
      ComponentScheduleStatus.safe => 4,
    };
  }

  Widget _buildComponentCard(
    MaintenanceComponent component,
    MotorData data, {
    bool dashboard = false,
  }) {
    final colors = RawatinColors.of(context);
    final state = _findComponentState(data, component.name);
    final interval =
        state?.intervalKmOverride ??
        (component.userIntervalKmOnly
            ? 0
            : component.name == 'Oli mesin'
            ? data.oilInterval
            : component.intervalKm);
    final isOil = component.id == 'oli-mesin' || component.name == 'Oli mesin';
    final months = state?.intervalMonthsOverride == 0
        ? null
        : state?.intervalMonthsOverride ??
              (component.userIntervalKmOnly
                  ? null
                  : component.name == 'Oli mesin'
                  ? data.oilIntervalMonths
                  : component.intervalMonths);
    var lastServicedKm = state?.lastServicedKm;
    if (component.name == 'Oli mesin' &&
        lastServicedKm == null &&
        data.lastOilOdometer > 0) {
      lastServicedKm = data.lastOilOdometer;
    }
    final schedule =
        const ComponentScheduleCalculator().calculate(
          currentOdometer: data.currentOdometer,
          intervalKm: isOil && data.reminderBasis == ReminderBasis.time
              ? 0
              : interval,
          lastServicedKm: lastServicedKm,
          intervalMonths: isOil && data.reminderBasis == ReminderBasis.distance
              ? null
              : months,
          lastServicedAt:
              state?.lastServicedAt ??
              (component.id == 'oli-mesin' ? data.lastOilChangeDate : null),
        ) ??
        const ComponentSchedule(
          targetKm: 0,
          remainingKm: 0,
          status: ComponentScheduleStatus.noData,
        );
    final needsUserInterval = component.userIntervalKmOnly && interval <= 0;
    final status = needsUserInterval
        ? ComponentScheduleStatus.notConfigured
        : schedule.status;
    final statusColor = switch (status) {
      ComponentScheduleStatus.due => colors.due,
      ComponentScheduleStatus.soon => colors.soon,
      ComponentScheduleStatus.noData => colors.muted,
      ComponentScheduleStatus.notConfigured => colors.muted,
      ComponentScheduleStatus.safe => colors.safe,
    };
    final statusBackground = switch (status) {
      ComponentScheduleStatus.due => colors.dueSoft,
      ComponentScheduleStatus.soon => colors.soonSoft,
      ComponentScheduleStatus.noData => colors.surfaceSoft,
      ComponentScheduleStatus.notConfigured => colors.surfaceSoft,
      ComponentScheduleStatus.safe => colors.safeSoft,
    };
    final statusIcon = switch (status) {
      ComponentScheduleStatus.due => AppIcons.due,
      ComponentScheduleStatus.soon => AppIcons.soon,
      ComponentScheduleStatus.noData => AppIcons.noData,
      ComponentScheduleStatus.notConfigured => AppIcons.tune,
      ComponentScheduleStatus.safe => AppIcons.check,
    };
    final statusText = switch (status) {
      ComponentScheduleStatus.safe => 'Aman',
      ComponentScheduleStatus.noData => 'Lengkapi jadwal',
      ComponentScheduleStatus.notConfigured => 'Lengkapi jadwal',
      ComponentScheduleStatus.soon =>
        component.isInspection ? 'Segera cek' : 'Segera ganti',
      ComponentScheduleStatus.due =>
        component.isInspection ? 'Waktunya cek' : 'Waktunya ganti',
    };
    final intervalParts = [
      if (interval > 0)
        '${component.isInspection ? 'Cek' : 'Ganti'} tiap ${formatKm(interval)}',
      if (!component.userIntervalKmOnly && months != null)
        '${component.isInspection ? 'Cek' : 'Ganti'} tiap $months bln',
    ];
    final intervalText = intervalParts.isEmpty
        ? 'Interval belum diatur'
        : intervalParts.join(' / ');
    final progress =
        needsUserInterval ||
            status == ComponentScheduleStatus.noData ||
            interval <= 0 ||
            lastServicedKm == null
        ? null
        : ((data.currentOdometer - lastServicedKm) / interval)
              .clamp(0.0, 1.0)
              .toDouble();
    final remainingKm = schedule.remainingKm;
    final description = status == ComponentScheduleStatus.notConfigured
        ? 'Tentukan interval kilometer sesuai buku manual atau bengkel.'
        : status == ComponentScheduleStatus.noData
        ? 'Catat servis pertama, atau masukkan kilometer servis terakhir yang kamu ingat.'
        : remainingKm <= 0
        ? component.isInspection
              ? 'Sudah waktunya periksa sekarang.'
              : 'Sudah waktunya ganti sekarang.'
        : '${component.isInspection ? 'Periksa' : 'Ganti'} sekitar '
              '${formatKm(remainingKm)} lagi'
              '${schedule.daysRemaining == null ? '' : ' atau ${schedule.daysRemaining} hari'}';

    return PartCard(
      name: component.name,
      icon: _componentIcon(component),
      statusLabel: statusText,
      statusColor: statusColor,
      statusSoft: statusBackground,
      statusIcon: statusIcon,
      description: description,
      meta: intervalText,
      progress: progress,
      compact: dashboard || MediaQuery.sizeOf(context).width < 600,
      prominent:
          status == ComponentScheduleStatus.due ||
          status == ComponentScheduleStatus.soon,
      inspection: component.isInspection,
      recordLabel: component.isInspection
          ? 'Catat cek'
          : isOil
          ? 'Catat ganti oli'
          : 'Catat servis',
      onOpen: () => _showComponentActions(component, state),
      onEditInterval: () => _editComponentInterval(component, state),
      onRecord: () => _showRecordComponentForm(component),
      onConfigureInterval: needsUserInterval
          ? () => _editComponentInterval(component, state)
          : null,
    );
  }

  IconData _componentIcon(MaintenanceComponent component) {
    final name = component.name.toLowerCase();
    if (name.contains('oli gardan') || name.contains('oli')) {
      return AppIcons.oil;
    }
    if (name.contains('busi')) return AppIcons.sparkPlug;
    if (name.contains('rem') || name.contains('minyak rem')) {
      return AppIcons.brake;
    }
    if (name.contains('ban')) return AppIcons.tire;
    if (name.contains('v-belt') ||
        name.contains('vbelt') ||
        name.contains('belt') ||
        name.contains('roller') ||
        name.contains('cvt')) {
      return AppIcons.belt;
    }
    if (name.contains('rantai') || name.contains('gear')) {
      return AppIcons.chain;
    }
    if (name.contains('coolant') ||
        name.contains('radiator') ||
        name.contains('pendingin')) {
      return AppIcons.cooling;
    }
    if (name.contains('filter')) return AppIcons.airFilter;
    if (name.contains('aki') || name.contains('baterai')) {
      return AppIcons.battery;
    }
    if (name.contains('lampu')) return AppIcons.tip;
    return component.isInspection ? AppIcons.search : AppIcons.wrench;
  }

  Future<void> _showComponentActions(
    MaintenanceComponent component,
    ComponentMaintenanceState? state,
  ) async {
    final data = _motorData;
    if (data == null) return;
    final history =
        data.serviceHistory
            .asMap()
            .entries
            .where(
              (entry) =>
                  entry.value.item.toLowerCase() ==
                  component.name.toLowerCase(),
            )
            .toList()
          ..sort((a, b) => b.value.date.compareTo(a.value.date));
    final currentState = state ?? _findComponentState(data, component.name);
    var schedule = _componentSchedule(component, data);
    final intervalKm =
        currentState?.intervalKmOverride ??
        (component.userIntervalKmOnly
            ? 0
            : component.name == 'Oli mesin'
            ? data.oilInterval
            : component.intervalKm);
    final intervalMonths = component.userIntervalKmOnly
        ? null
        : currentState?.intervalMonthsOverride == 0
        ? null
        : currentState?.intervalMonthsOverride ??
              (component.name == 'Oli mesin'
                  ? data.oilIntervalMonths
                  : component.intervalMonths);
    var lastService = history.isEmpty ? null : history.first.value;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: cream,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(_componentIcon(component), color: green, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        component.name,
                        style: const TextStyle(
                          color: ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Interval: ${intervalKm > 0 ? 'tiap ${formatKm(intervalKm)}' : 'belum diatur'}${intervalMonths == null || intervalMonths <= 0 ? '' : ' / $intervalMonths bulan'}',
                        style: const TextStyle(color: ink, fontSize: 13),
                      ),
                      if (component.userIntervalKmOnly && intervalKm <= 0)
                        const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Text(
                            'Atur jarak penggantian dalam km untuk mulai menghitung jadwal.',
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                        ),
                      const SizedBox(height: 4),
                      if (lastService == null)
                        const Text(
                          'Belum ada catatan servis terakhir.',
                          style: TextStyle(color: muted, fontSize: 12),
                        )
                      else ...[
                        Text(
                          'Terakhir: ${formatKm(lastService!.odometer)} · ${formatShortDate(lastService!.date)}',
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                        if (intervalKm > 0) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Perkiraan berikutnya: ${formatKm(lastService!.odometer + intervalKm)}',
                            style: const TextStyle(color: ink, fontSize: 12),
                          ),
                        ],
                      ],
                      if (schedule == null)
                        const SizedBox.shrink()
                      else ...[
                        const SizedBox(height: 4),
                        Text(
                          'Status sekarang: ${switch (schedule!.status) {
                            ComponentScheduleStatus.safe => 'Aman',
                            ComponentScheduleStatus.soon => 'Segera',
                            ComponentScheduleStatus.due => 'Waktunya servis',
                            ComponentScheduleStatus.noData => 'Lengkapi jadwal',
                            ComponentScheduleStatus.notConfigured => 'Lengkapi jadwal',
                          }}',
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _editComponentInterval(component, state);
                  },
                  icon: const Icon(Icons.tune_rounded),
                  label: Text(
                    component.userIntervalKmOnly && intervalKm <= 0
                        ? 'Atur interval kilometer'
                        : 'Ubah interval',
                  ),
                ),
                if (component.name == 'Oli mesin' ||
                    component.name == 'Oli gardan') ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _openOilGuide();
                    },
                    icon: const Icon(AppIcons.oil),
                    label: const Text('Panduan oli'),
                  ),
                ],
                const SizedBox(height: 16),
                const Text(
                  'Riwayat servis',
                  style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (history.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'Belum ada riwayat servis untuk komponen ini.',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(sheetContext).height * .35,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: history.length,
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final entry = history[index];
                        final record = entry.value;

                        Future<void> onEdit() async {
                          final newRecord = await _showEditServiceRecordSheet(
                            context: sheetContext,
                            component: component,
                            record: record,
                          );
                          if (newRecord == null || !mounted) return;
                          final updated = await _updateComponentServiceRecord(
                            component: component,
                            oldRecord: record,
                            newRecord: newRecord,
                          );
                          if (!updated || !sheetContext.mounted) return;
                          setSheetState(() {
                            final latestData = _motorData;
                            if (latestData != null) {
                              final newHistory =
                                  latestData.serviceHistory
                                      .asMap()
                                      .entries
                                      .where(
                                        (item) =>
                                            item.value.item.toLowerCase() ==
                                            component.name.toLowerCase(),
                                      )
                                      .toList()
                                    ..sort(
                                      (a, b) =>
                                          b.value.date.compareTo(a.value.date),
                                    );
                              history
                                ..clear()
                                ..addAll(newHistory);
                              lastService = history.isEmpty
                                  ? null
                                  : history.first.value;
                              schedule = _componentSchedule(
                                component,
                                latestData,
                              );
                            }
                          });
                        }

                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          onTap: onEdit,
                          leading: const Icon(
                            Icons.build_circle_outlined,
                            color: green,
                          ),
                          title: Text(
                            formatKm(record.odometer),
                            style: const TextStyle(
                              color: ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                formatShortDate(record.date),
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 12,
                                ),
                              ),
                              if (record.workshop.trim().isNotEmpty)
                                Text('Bengkel: ${record.workshop}'),
                              if (record.cost > 0)
                                Text('Biaya: ${formatRupiah(record.cost)}'),
                              if (record.notes.trim().isNotEmpty)
                                Text(record.notes),
                              if (record.receiptPath != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: ServiceReceiptButton(
                                    path: record.receiptPath!,
                                  ),
                                ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Edit catatan servis',
                                icon: const Icon(Icons.edit_outlined),
                                visualDensity: VisualDensity.compact,
                                onPressed: onEdit,
                              ),
                              IconButton(
                                tooltip: 'Hapus catatan servis',
                                icon: const Icon(Icons.delete_outline_rounded),
                                visualDensity: VisualDensity.compact,
                                onPressed: () async {
                                  final confirmed =
                                      await _confirmDeleteServiceRecord(record);
                                  if (!confirmed || !mounted) return;
                                  final removed =
                                      await _deleteComponentServiceRecord(
                                        component,
                                        record,
                                      );
                                  if (!removed || !sheetContext.mounted) return;
                                  setSheetState(() {
                                    history.removeWhere(
                                      (item) => item.key == entry.key,
                                    );
                                    lastService = history.isEmpty
                                        ? null
                                        : history.first.value;
                                    final latestData = _motorData;
                                    if (latestData != null) {
                                      schedule = _componentSchedule(
                                        component,
                                        latestData,
                                      );
                                    }
                                  });
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> _confirmDeleteServiceRecord(ServiceRecord record) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Hapus catatan servis?'),
          content: Text(
            'Catatan ${record.item} pada ${formatKm(record.odometer)} (${formatShortDate(record.date)}) akan dihapus. Tindakan ini tidak bisa dibatalkan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Hapus'),
            ),
          ],
        ),
      ) ??
      false;

  Future<bool> _deleteComponentServiceRecord(
    MaintenanceComponent component,
    ServiceRecord record,
  ) async {
    final data = _motorData;
    if (data == null) return false;
    final recordIndex = data.serviceHistory.indexWhere(
      (candidate) => identical(candidate, record),
    );
    if (recordIndex < 0) return false;
    final currentPhotoPaths = data.serviceHistory
        .where((candidate) => !identical(candidate, record))
        .map((candidate) => candidate.receiptPath)
        .whereType<String>()
        .toSet();
    final photoToDelete =
        record.receiptPath != null &&
            !currentPhotoPaths.contains(record.receiptPath)
        ? record.receiptPath
        : null;
    final records = [...data.serviceHistory]..removeAt(recordIndex);
    final remaining =
        records
            .where(
              (record) =>
                  record.item.toLowerCase() == component.name.toLowerCase(),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final latest = remaining.isEmpty ? null : remaining.first;
    final current = _findComponentState(data, component.name);
    final updatedState = ComponentMaintenanceState(
      componentName: component.name,
      componentId: component.id,
      lastServicedKm: latest?.odometer,
      intervalKmOverride: current?.intervalKmOverride,
      intervalMonthsOverride: current?.intervalMonthsOverride,
      lastServicedAt: latest?.date,
    );
    var updated = data.copyWith(
      serviceHistory: records,
      componentStates: _replaceComponentState(
        data.componentStates,
        updatedState,
      ),
    );
    if (component.name == 'Oli mesin') {
      updated = updated.copyWith(
        lastOilOdometer: latest?.odometer ?? 0,
        lastOilChangeDate: latest?.date,
        clearLastOilChangeDate: latest == null,
      );
    }
    final saved = await _saveComponentData(updated);
    if (!saved) return false;
    if (photoToDelete != null) {
      try {
        await VehiclePhotoService().deletePhoto(photoToDelete);
      } catch (_) {
        if (mounted) {
          _showMessage('Catatan dihapus, tetapi file nota gagal dibersihkan.');
        }
      }
    }
    if (saved && mounted) {
      _showMessage('Catatan servis ${record.item} berhasil dihapus.');
    }
    return saved;
  }

  Future<ServiceRecord?> _showEditServiceRecordSheet({
    required BuildContext context,
    required MaintenanceComponent component,
    required ServiceRecord record,
  }) async {
    final kmController = TextEditingController(
      text: record.odometer.toString(),
    );
    final costController = TextEditingController(
      text: record.cost > 0 ? record.cost.toString() : '',
    );
    final workshopController = TextEditingController(text: record.workshop);
    final notesController = TextEditingController(text: record.notes);
    var serviceDate = record.date;
    Uint8List? receiptBytes;
    var receiptExtension = 'png';
    var removeReceipt = false;
    final existingReceiptPath = record.receiptPath;

    return showModalBottomSheet<ServiceRecord>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: cream,
      builder: (editSheetContext) => StatefulBuilder(
        builder: (context, setEditState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              20 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.edit_note_rounded,
                        color: green,
                        size: 26,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Edit catatan servis',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: ink,
                              ),
                            ),
                            Text(
                              component.name,
                              style: const TextStyle(
                                fontSize: 13,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: kmController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'KM motor saat servis',
                      suffixText: 'km',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () async {
                        final chosen = await showDatePicker(
                          context: context,
                          initialDate: serviceDate,
                          firstDate: DateTime(2000),
                          lastDate: DateTime.now(),
                        );
                        if (chosen != null) {
                          setEditState(() => serviceDate = chosen);
                        }
                      },
                      icon: const Icon(Icons.calendar_month),
                      label: Text('Tanggal: ${formatShortDate(serviceDate)}'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: costController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Biaya (opsional)',
                      prefixText: 'Rp ',
                      helperText: 'Masukkan biaya jika ada, atau kosongkan',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: workshopController,
                    decoration: const InputDecoration(
                      labelText: 'Nama bengkel (opsional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesController,
                    decoration: const InputDecoration(
                      labelText: 'Catatan (opsional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (existingReceiptPath != null &&
                      !removeReceipt &&
                      receiptBytes == null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: line),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.receipt_long_outlined,
                            size: 20,
                            color: green,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Foto nota tersimpan',
                              style: TextStyle(fontSize: 13, color: ink),
                            ),
                          ),
                          TextButton(
                            onPressed: () => VehiclePhotoViewer.show(
                              context,
                              existingReceiptPath,
                            ),
                            child: const Text('Lihat'),
                          ),
                          IconButton(
                            tooltip: 'Hapus foto nota',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () =>
                                setEditState(() => removeReceipt = true),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (receiptBytes != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: line),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_outline,
                            size: 20,
                            color: green,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Foto nota baru dipilih',
                              style: TextStyle(fontSize: 13, color: ink),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Batalkan foto baru',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () =>
                                setEditState(() => receiptBytes = null),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () async {
                        try {
                          final selected = await VehiclePhotoService()
                              .pickPhoto(source: ImageSource.gallery);
                          if (selected != null) {
                            setEditState(() {
                              receiptBytes = selected.bytes;
                              receiptExtension = selected.extension;
                              removeReceipt = false;
                            });
                          }
                        } catch (error) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  VehiclePhotoService.resolveErrorMessage(
                                    error,
                                  ),
                                ),
                              ),
                            );
                          }
                        }
                      },
                      icon: Icon(
                        existingReceiptPath != null || receiptBytes != null
                            ? Icons.change_circle_outlined
                            : Icons.add_a_photo_outlined,
                      ),
                      label: Text(
                        existingReceiptPath != null || receiptBytes != null
                            ? 'Ganti foto nota'
                            : 'Tambah foto nota',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => Navigator.pop(editSheetContext),
                          child: const Text('Batal'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () async {
                            final km = int.tryParse(kmController.text.trim());
                            final costClean = costController.text
                                .trim()
                                .replaceAll('.', '');
                            final cost = costClean.isEmpty
                                ? 0
                                : int.tryParse(costClean);
                            if (km == null ||
                                km < 0 ||
                                cost == null ||
                                cost < 0) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Pastikan KM dan biaya diisi angka valid.',
                                  ),
                                ),
                              );
                              return;
                            }
                            String? finalReceiptPath = removeReceipt
                                ? null
                                : existingReceiptPath;
                            if (receiptBytes != null) {
                              try {
                                finalReceiptPath = await VehiclePhotoService()
                                    .savePhotoBytes(
                                      bytes: receiptBytes!,
                                      profileId:
                                          widget.profile?.id ?? 'vehicle-1',
                                      extension: receiptExtension,
                                    );
                              } catch (_) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Foto nota belum berhasil disimpan.',
                                      ),
                                    ),
                                  );
                                }
                                return;
                              }
                            }
                            final updated = ServiceRecord(
                              date: serviceDate,
                              odometer: km,
                              item: component.name,
                              workshop: workshopController.text.trim(),
                              cost: cost,
                              notes: notesController.text.trim(),
                              receiptPath: finalReceiptPath,
                            );
                            if (!editSheetContext.mounted) return;
                            Navigator.pop(editSheetContext, updated);
                          },
                          child: const Text('Simpan'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> _updateComponentServiceRecord({
    required MaintenanceComponent component,
    required ServiceRecord oldRecord,
    required ServiceRecord newRecord,
  }) async {
    final data = _motorData;
    if (data == null) return false;
    var recordIndex = data.serviceHistory.indexWhere(
      (candidate) => identical(candidate, oldRecord),
    );
    if (recordIndex < 0) {
      recordIndex = data.serviceHistory.indexWhere(
        (c) =>
            c.item == oldRecord.item &&
            c.date == oldRecord.date &&
            c.odometer == oldRecord.odometer &&
            c.cost == oldRecord.cost &&
            c.workshop == oldRecord.workshop &&
            c.notes == oldRecord.notes &&
            c.receiptPath == oldRecord.receiptPath,
      );
    }
    if (recordIndex < 0) return false;

    final currentPhotoPaths = data.serviceHistory
        .where((candidate) => !identical(candidate, oldRecord))
        .map((candidate) => candidate.receiptPath)
        .whereType<String>()
        .toSet();
    final photoToDelete =
        oldRecord.receiptPath != null &&
            oldRecord.receiptPath != newRecord.receiptPath &&
            !currentPhotoPaths.contains(oldRecord.receiptPath)
        ? oldRecord.receiptPath
        : null;

    final records = [...data.serviceHistory];
    records[recordIndex] = newRecord;

    final remaining =
        records
            .where(
              (record) =>
                  record.item.toLowerCase() == component.name.toLowerCase(),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final latest = remaining.isEmpty ? null : remaining.first;
    final current = _findComponentState(data, component.name);
    final updatedState = ComponentMaintenanceState(
      componentName: component.name,
      componentId: component.id,
      lastServicedKm: latest?.odometer,
      intervalKmOverride: current?.intervalKmOverride,
      intervalMonthsOverride: current?.intervalMonthsOverride,
      lastServicedAt: latest?.date,
    );
    var updated = data.copyWith(
      serviceHistory: records,
      componentStates: _replaceComponentState(
        data.componentStates,
        updatedState,
      ),
    );
    if (component.name == 'Oli mesin' || component.id == 'oli-mesin') {
      updated = updated.copyWith(
        lastOilOdometer: latest?.odometer ?? 0,
        lastOilChangeDate: latest?.date,
        clearLastOilChangeDate: latest == null,
      );
    }
    final saved = await _saveComponentData(updated);
    if (!saved) return false;
    if (photoToDelete != null) {
      try {
        await VehiclePhotoService().deletePhoto(photoToDelete);
      } catch (_) {
        if (mounted) {
          _showMessage(
            'Catatan diperbarui, tetapi file nota lama gagal dibersihkan.',
          );
        }
      }
    }
    if (saved && mounted) {
      _showMessage('Catatan servis ${newRecord.item} berhasil diperbarui.');
    }
    return saved;
  }

  void _openOilGuide() {
    final motor = _selectedMaintenanceMotor;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => OilGuidePage(
          motor: motor,
          profile: widget.profile,
          onRecordOilService: _openOilChangeForm,
          onAskAssistant: _openAiAssistant,
        ),
      ),
    );
  }

  void _openAiAssistant() {
    final motor = _selectedMaintenanceMotor;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AiAssistantPage(
          motor: motor,
          profile: widget.profile,
          accountUserId: SupabaseConfig.isConfigured
              ? Supabase.instance.client.auth.currentUser?.id
              : null,
          personalizationRepository: SupabaseConfig.isConfigured
              ? AccountAiPersonalizationRepository(Supabase.instance.client)
              : null,
        ),
      ),
    );
  }

  /// Membuka form "Catat ganti" oli mesin, terlepas dari kartu mana
  /// yang dipakai untuk membuka panduan oli.
  void _openOilChangeForm() {
    for (final component in _components) {
      final name = component.name.toLowerCase();
      if (name == 'oli mesin' || name == 'oli-mesin') {
        _showRecordComponentForm(component);
        return;
      }
    }
    _showMessage('Komponen oli mesin belum tersedia.');
  }

  Future<void> _editComponentInterval(
    MaintenanceComponent component,
    ComponentMaintenanceState? current,
  ) async {
    final kmController = TextEditingController(
      text:
          component.userIntervalKmOnly &&
              (current?.intervalKmOverride ?? 0) <= 0
          ? ''
          : '${current?.intervalKmOverride ?? component.intervalKm}',
    );
    final monthController = TextEditingController(
      text:
          (current?.intervalMonthsOverride ?? component.intervalMonths)
              ?.toString() ??
          '',
    );
    String? error;
    final result = await showModalBottomSheet<({int km, int? months})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              8,
              20,
              20 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Atur interval · ${component.name}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TextField(
                  controller: kmController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Kilometer',
                    suffixText: 'km',
                  ),
                ),
                const SizedBox(height: 12),
                if (!component.userIntervalKmOnly)
                  TextField(
                    controller: monthController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Bulan (opsional)',
                      suffixText: 'bulan',
                    ),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Jadwal komponen ini dihitung berdasarkan kilometer.',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      error!,
                      style: const TextStyle(color: danger, fontSize: 12),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () {
                    final km = parseKilometerInput(kmController.text);
                    final monthText = component.userIntervalKmOnly
                        ? ''
                        : monthController.text.trim();
                    final months = monthText.isEmpty
                        ? null
                        : int.tryParse(monthText);
                    if (km == null || km <= 0) {
                      setDialogState(
                        () => error = 'Isi interval kilometer lebih dari 0.',
                      );
                      return;
                    }
                    if (monthText.isNotEmpty &&
                        (months == null || months <= 0)) {
                      setDialogState(
                        () => error = 'Interval bulan harus lebih dari 0.',
                      );
                      return;
                    }
                    Navigator.pop(dialogContext, (km: km, months: months));
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child: const Text('Simpan'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (result == null || _motorData == null) return;

    final data = _motorData!;
    final state = ComponentMaintenanceState(
      componentName: component.name,
      componentId: component.id,
      lastServicedKm: current?.lastServicedKm,
      intervalKmOverride: result.km,
      intervalMonthsOverride: component.userIntervalKmOnly
          ? null
          : result.months,
      lastServicedAt: current?.lastServicedAt,
    );
    var updated = data.copyWith(
      componentStates: _replaceComponentState(data.componentStates, state),
    );
    if (component.name == 'Oli mesin') {
      updated = updated.copyWith(
        oilInterval: result.km,
        oilIntervalMonths: result.months ?? data.oilIntervalMonths,
      );
    }
    await _saveComponentData(updated);
  }

  void _editOilInterval() {
    final data = _motorData;
    if (data == null) return;
    final oilComponent = _visibleParts().where(
      (component) => component.name == 'Oli mesin',
    );
    if (oilComponent.isEmpty) {
      _showOilReminderSettings();
      return;
    }
    _editComponentInterval(
      oilComponent.first,
      _findComponentState(data, oilComponent.first.name),
    );
  }

  Future<void> _showRecordComponentForm(MaintenanceComponent component) async {
    final data = _motorData;
    if (data == null) return;
    final isInspection = component.isInspection;
    final isOil =
        component.id == 'oli-mesin' ||
        component.name.toLowerCase() == 'oli mesin';
    final currentState = _findComponentState(data, component.name);
    final kmController = TextEditingController(
      text: data.currentOdometer.toString(),
    );
    final intervalKmController = TextEditingController(
      text: (currentState?.intervalKmOverride ?? 0) > 0
          ? currentState!.intervalKmOverride.toString()
          : '',
    );
    final intervalMonthsController = TextEditingController(
      text: (currentState?.intervalMonthsOverride ?? 0) > 0
          ? currentState!.intervalMonthsOverride.toString()
          : '',
    );
    final costController = TextEditingController();
    final notesController = TextEditingController();
    final workshopController = TextEditingController();
    var serviceDate = DateTime.now();
    var showDetails = false;
    var showScheduleSettings = false;
    var intervalUsesYears = false;
    Uint8List? receiptBytes;
    var receiptExtension = 'png';
    String? receiptPath;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: cream,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${isInspection ? 'Catat cek' : 'Catat ganti'} ${component.name}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Odometer sekarang: ${formatKm(data.currentOdometer)}',
                  style: const TextStyle(color: muted, fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: kmController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        'KM motor saat ${isInspection ? 'dicek' : 'diservis'}',
                    helperText: 'Kalau lupa angka pastinya, masukkan perkiraan KM saat itu.',
                  ),
                ),
                if (!isOil)
                  TextButton.icon(
                    onPressed: () => setSheetState(
                      () => showScheduleSettings = !showScheduleSettings,
                    ),
                    icon: Icon(
                      showScheduleSettings
                          ? Icons.expand_less
                          : Icons.tune_rounded,
                    ),
                    label: Text(
                      showScheduleSettings
                          ? 'Sembunyikan interval'
                          : 'Atur interval ${isInspection ? 'pemeriksaan' : 'penggantian'}',
                    ),
                  ),
                if (showScheduleSettings) ...[
                  TextField(
                    controller: intervalKmController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText:
                          '${isInspection ? 'Cek' : 'Ganti'} setiap (opsional)',
                      hintText: 'Kosongkan jika tidak pakai interval KM',
                      suffixText: 'km',
                    ),
                  ),
                  if (!component.userIntervalKmOnly) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: intervalMonthsController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText:
                                  '${isInspection ? 'Cek' : 'Ganti'} setiap (opsional)',
                              hintText: intervalUsesYears
                                  ? 'Contoh: 2'
                                  : 'Contoh: 24',
                              suffixText: intervalUsesYears ? 'tahun' : 'bulan',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        DropdownButton<bool>(
                          value: intervalUsesYears,
                          items: const [
                            DropdownMenuItem(
                              value: false,
                              child: Text('Bulan'),
                            ),
                            DropdownMenuItem(value: true, child: Text('Tahun')),
                          ],
                          onChanged: (value) => setSheetState(
                            () => intervalUsesYears = value ?? false,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      component.userIntervalKmOnly
                          ? 'Jadwal komponen ini dihitung berdasarkan kilometer.'
                          : 'Isi kilometer, waktu, atau keduanya. Kosongkan yang tidak ingin dipakai.',
                      style: TextStyle(
                        color: RawatinColors.of(context).muted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
                TextButton.icon(
                  onPressed: () async {
                    final chosen = await showDatePicker(
                      context: context,
                      initialDate: serviceDate,
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now(),
                    );
                    if (chosen != null) {
                      setSheetState(() => serviceDate = chosen);
                    }
                  },
                  icon: const Icon(Icons.calendar_month),
                  label: Text(
                    'Tanggal: ${serviceDate.day}/${serviceDate.month}/${serviceDate.year}',
                  ),
                ),
                TextButton.icon(
                  onPressed: () =>
                      setSheetState(() => showDetails = !showDetails),
                  icon: Icon(
                    showDetails ? Icons.expand_less : Icons.expand_more,
                  ),
                  label: Text(
                    showDetails ? 'Sembunyikan detail' : 'Tambah detail',
                  ),
                ),
                Text(
                  'Kalau servisnya sudah lama, sesuaikan juga tanggal servis di atas. Kalau tidak ingat persis, pilih tanggal perkiraan.',
                  style: TextStyle(
                    color: RawatinColors.of(context).muted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                if (showDetails) ...[
                  TextField(
                    controller: costController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Biaya (opsional)',
                    ),
                  ),
                  TextField(
                    controller: workshopController,
                    decoration: const InputDecoration(
                      labelText: 'Nama bengkel (opsional)',
                    ),
                  ),
                  TextField(
                    controller: notesController,
                    decoration: const InputDecoration(
                      labelText: 'Catatan (opsional)',
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () async {
                        try {
                          final selected = await VehiclePhotoService()
                              .pickPhoto(source: ImageSource.gallery);
                          if (selected != null) {
                            setSheetState(() {
                              receiptBytes = selected.bytes;
                              receiptExtension = selected.extension;
                            });
                          }
                        } catch (error) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  VehiclePhotoService.resolveErrorMessage(
                                    error,
                                  ),
                                ),
                              ),
                            );
                          }
                        }
                      },
                      icon: Icon(
                        receiptBytes == null
                            ? Icons.add_a_photo_outlined
                            : Icons.check_circle_outline,
                      ),
                      label: Text(
                        receiptBytes == null
                            ? 'Tambah foto nota'
                            : 'Foto nota siap dipakai',
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    final km = parseKilometerInput(kmController.text);
                    final intervalKmText = intervalKmController.text.trim();
                    final intervalKm = intervalKmText.isEmpty
                        ? null
                        : int.tryParse(intervalKmText);
                    final intervalTimeText = component.userIntervalKmOnly
                        ? ''
                        : intervalMonthsController.text.trim();
                    final intervalTimeValue = intervalTimeText.isEmpty
                        ? null
                        : int.tryParse(intervalTimeText);
                    final intervalMonths = intervalTimeValue == null
                        ? null
                        : intervalUsesYears
                        ? intervalTimeValue * 12
                        : intervalTimeValue;
                    final cost = int.tryParse(
                      costController.text.trim().isEmpty
                          ? '0'
                          : costController.text.trim(),
                    );
                    if (km == null ||
                        km < 0 ||
                        (intervalKmText.isNotEmpty &&
                            (intervalKm == null || intervalKm <= 0)) ||
                        (intervalTimeText.isNotEmpty &&
                            (intervalTimeValue == null ||
                                intervalTimeValue <= 0)) ||
                        (showScheduleSettings &&
                            intervalKm == null &&
                            intervalMonths == null) ||
                        cost == null ||
                        cost < 0) {
                      if (!context.mounted) return;
                      final validationMessage = km == null || km < 0
                          ? 'Masukkan KM servis berupa angka 0 atau lebih, misalnya 35.820.'
                          : intervalKmText.isNotEmpty &&
                                (intervalKm == null || intervalKm <= 0)
                          ? 'Interval kilometer harus berupa angka lebih dari 0.'
                          : intervalTimeText.isNotEmpty &&
                                (intervalTimeValue == null ||
                                    intervalTimeValue <= 0)
                          ? 'Interval waktu harus berupa angka lebih dari 0.'
                          : showScheduleSettings &&
                                intervalKm == null &&
                                intervalMonths == null
                          ? 'Isi interval kilometer, waktu, atau keduanya.'
                          : 'Biaya harus berupa angka 0 atau lebih.';
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(validationMessage)),
                      );
                      return;
                    }
                    if (km < data.currentOdometer) {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) {
                          final colors = Theme.of(dialogContext).colorScheme;
                          return AlertDialog(
                            scrollable: true,
                            icon: Icon(
                              Icons.history_rounded,
                              color: colors.primary,
                              size: 30,
                            ),
                            title: const Text(
                              'Catat servis di KM sebelumnya?',
                              textAlign: TextAlign.center,
                            ),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'Angka servis lebih rendah dari odometer sekarang. Pastikan kamu mencatat servis yang memang dilakukan sebelumnya.',
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: colors.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Column(
                                    children: [
                                      _OdometerComparisonRow(
                                        label: 'KM motor sekarang',
                                        value: formatKm(data.currentOdometer),
                                      ),
                                      const SizedBox(height: 10),
                                      _OdometerComparisonRow(
                                        label: 'KM saat servis',
                                        value: formatKm(km),
                                        emphasize: true,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: colors.primaryContainer.withValues(
                                      alpha: 0.55,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.info_outline_rounded,
                                        size: 19,
                                      ),
                                      SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Riwayat servis tetap dicatat. Odometer utama tidak akan berubah.',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext, false),
                                child: const Text('Periksa angka'),
                              ),
                              FilledButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext, true),
                                child: const Text('Tetap catat servis'),
                              ),
                            ],
                            actionsAlignment: MainAxisAlignment.spaceBetween,
                          );
                        },
                      );
                      if (!context.mounted) return;
                      if (confirmed != true) return;
                    }
                    if (receiptBytes != null) {
                      try {
                        receiptPath = await VehiclePhotoService()
                            .savePhotoBytes(
                              bytes: receiptBytes!,
                              profileId: widget.profile?.id ?? 'vehicle-1',
                              extension: receiptExtension,
                            );
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Foto nota belum berhasil disimpan.',
                              ),
                            ),
                          );
                        }
                        return;
                      }
                    }
                    var dataToRecord = data;
                    if (showScheduleSettings) {
                      final scheduleState = ComponentMaintenanceState(
                        componentName: component.name,
                        componentId: component.id,
                        lastServicedKm: currentState?.lastServicedKm,
                        intervalKmOverride: intervalKm ?? 0,
                        intervalMonthsOverride: component.userIntervalKmOnly
                            ? 0
                            : intervalMonths ?? 0,
                        lastServicedAt: currentState?.lastServicedAt,
                      );
                      dataToRecord = data.copyWith(
                        componentStates: _replaceComponentState(
                          data.componentStates,
                          scheduleState,
                        ),
                      );
                    }
                    final updated = const RecordComponentService().record(
                      data: dataToRecord,
                      component: component,
                      odometer: km,
                      date: serviceDate,
                      cost: cost,
                      notes: notesController.text.trim(),
                      receiptPath: receiptPath,
                      workshop: workshopController.text.trim(),
                    );
                    try {
                      await widget.saveMotorData(updated);
                      if (!context.mounted || !mounted) return;
                      setState(() => _motorData = updated);
                      Navigator.pop(sheetContext);
                      _showMessage('${component.name} berhasil dicatat.');
                    } catch (_) {
                      if (receiptPath != null) {
                        await VehiclePhotoService().deletePhoto(receiptPath);
                      }
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Catatan servis gagal disimpan.'),
                          ),
                        );
                      }
                    }
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child: const Text('Simpan'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Sheet masih menyelesaikan animasi tutup setelah `showModalBottomSheet`
    // mengembalikan hasil; tahan controller sampai animasi keluar selesai.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    kmController.dispose();
    intervalKmController.dispose();
    intervalMonthsController.dispose();
    costController.dispose();
    notesController.dispose();
    workshopController.dispose();
  }

  Future<bool> _saveComponentData(MotorData data) async {
    try {
      await widget.saveMotorData(data);
      if (mounted) {
        setState(() => _motorData = data);
        await _syncNotificationSchedules();
      }
      return true;
    } catch (_) {
      if (mounted) _showMessage('Perubahan komponen gagal disimpan.');
      return false;
    }
  }

  Future<void> _showOilReminderSettings() async {
    final originalCurrent = _currentController.text;
    final originalLast = _lastOilController.text;
    final originalInterval = _intervalController.text;
    final originalMonths = _monthsController.text;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: cream,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            20 + MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setSheetState) =>
                  _buildFormCard(setSheetState),
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (_motorData != null) {
      setState(() {
        _currentController.text = _motorData!.currentOdometer.toString();
        _lastOilController.text = _motorData!.lastOilOdometer.toString();
        _intervalController.text = _motorData!.oilInterval.toString();
        _monthsController.text = (_motorData!.oilIntervalMonths ?? 3)
            .toString();
      });
    } else {
      _currentController.text = originalCurrent;
      _lastOilController.text = originalLast;
      _intervalController.text = originalInterval;
      _monthsController.text = originalMonths;
    }
  }

  Widget _buildFormCard(StateSetter setSheetState) {
    return RawatinCard(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const RawatinSectionHeading(
              eyebrow: 'PENGATURAN MOTOR',
              title: 'Mulai jadwal perawatan',
            ),
            const SizedBox(height: 22),
            RawatinOdometerField(
              controller: _currentController,
              label: 'Kilometer saat ini',
              hint: 'Contoh: 12500',
              textInputAction: TextInputAction.next,
              validator: (value) =>
                  requiredNumber(value, 'Isi kilometer saat ini.'),
            ),
            const SizedBox(height: 16),
            RawatinOdometerField(
              controller: _lastOilController,
              label: 'KM saat oli terakhir diganti',
              hint: 'Contoh: 10000',
              textInputAction: TextInputAction.next,
              validator: (value) {
                final error = requiredNumber(
                  value,
                  'Isi kilometer ganti oli terakhir.',
                );
                if (error != null) return error;
                final current = int.tryParse(_currentController.text);
                final lastOil = int.tryParse(value!.trim());
                if (current != null && lastOil != null && lastOil > current) {
                  return 'Angka ini tidak boleh melebihi kilometer saat ini.';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Tidak ingat persis? Masukkan perkiraan yang paling mendekati. Catatan ini bisa kamu perbarui nanti.',
              style: TextStyle(
                color: RawatinColors.of(context).muted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Dasar pengingat',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            SegmentedButton<ReminderBasis>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: ReminderBasis.distance,
                  label: Text('Jarak'),
                ),
                ButtonSegment(value: ReminderBasis.time, label: Text('Waktu')),
                ButtonSegment(
                  value: ReminderBasis.whicheverFirst,
                  label: Text('Lebih dulu'),
                ),
              ],
              selected: {_reminderBasis},
              onSelectionChanged: (selection) =>
                  setSheetState(() => _reminderBasis = selection.first),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              switch (_reminderBasis) {
                ReminderBasis.distance =>
                  'Pengingat mengikuti kilometer yang ditempuh.',
                ReminderBasis.time =>
                  'Pengingat mengikuti waktu sejak servis terakhir.',
                ReminderBasis.whicheverFirst =>
                  'Pengingat muncul saat jarak atau waktu tercapai lebih dulu.',
              },
              style: TextStyle(
                color: RawatinColors.of(context).muted,
                fontSize: 12,
              ),
            ),
            if (_reminderBasis != ReminderBasis.time) ...[
              const SizedBox(height: 16),
              RawatinOdometerField(
                controller: _intervalController,
                label: 'Interval jarak',
                hint: '3000',
                suffixText: 'km',
                textInputAction: TextInputAction.done,
                validator: (value) {
                  if (_reminderBasis == ReminderBasis.time) return null;
                  final error = requiredNumber(value, 'Isi jarak pengingat.');
                  if (error != null) return error;
                  if (int.parse(value!.trim()) <= 0) {
                    return 'Jarak pengingat harus lebih besar dari 0 km.';
                  }
                  return null;
                },
              ),
            ],
            if (_reminderBasis != ReminderBasis.distance) ...[
              const SizedBox(height: 16),
              RawatinOdometerField(
                controller: _monthsController,
                label: 'Interval waktu',
                hint: '3',
                textInputAction: TextInputAction.done,
                suffixText: 'bulan',
                validator: (value) {
                  if (_reminderBasis == ReminderBasis.distance) return null;
                  final error = requiredNumber(value, 'Isi interval bulan.');
                  if (error != null) return error;
                  if (int.parse(value!.trim()) <= 0) {
                    return 'Interval bulan harus lebih dari 0.';
                  }
                  return null;
                },
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _isSaving
                  ? null
                  : () async {
                      final saved = await _saveMotorData();
                      if (saved && mounted) {
                        Navigator.of(context).maybePop();
                      }
                    },
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
              child: Text(_isSaving ? 'Menyimpan…' : 'Simpan data motor'),
            ),
            const SizedBox(height: 12),
            const Text(
              'Data disimpan di perangkat ini dan tidak dikirim ke server.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 12, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileCard() {
    final profile = widget.profile;
    if (profile == null) return const SizedBox.shrink();
    final colors = RawatinColors.of(context);
    final typeLabel = _motorTypeLabel;
    final hasNickname = profile.nickname?.trim().isNotEmpty == true;
    final displayName = hasNickname
        ? profile.nickname!.trim()
        : '${profile.brand} ${profile.model}';
    final ageText = formatVehicleAge(profile.purchaseDate);
    final vehicleDetails = hasNickname
        ? '${profile.brand} ${profile.model} · ${profile.year}'
        : '${profile.year}';

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: colors.line),
      ),
      child: Row(
        children: [
          VehicleAvatar(
            photoPath: profile.photoPath,
            size: 40,
            useNeutralPlaceholder: true,
            onTap: widget.onEditProfile,
            semanticLabel: profile.photoPath == null
                ? 'Tambahkan foto motor'
                : 'Foto motor',
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  style: AppType.cardTitle.copyWith(
                    color: colors.ink,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$vehicleDetails${typeLabel == null ? '' : ' · $typeLabel'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.muted, fontSize: 12.5),
                ),
                if (ageText != null)
                  Text(
                    ageText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.primaryDark,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (profile.photoPath == null)
                  InkWell(
                    onTap: widget.onEditProfile,
                    child: Text(
                      'Tambahkan foto motor di profil',
                      style: TextStyle(
                        color: widget.onEditProfile == null
                            ? colors.muted
                            : colors.primaryDark,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        decoration: widget.onEditProfile == null
                            ? TextDecoration.none
                            : TextDecoration.underline,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          RawatinStatusBadge(
            label: 'Aktif',
            icon: AppIcons.verified,
            color: colors.safe,
            background: colors.safeSoft,
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardMaintenanceSummary() {
    final colors = RawatinColors.of(context);
    final data = _motorData;
    final active = _visibleParts();
    if (data == null) {
      return RawatinCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Mulai dengan kilometer motor',
              style: AppType.cardTitle.copyWith(color: colors.ink),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Simpan KM sekarang dan KM ganti oli terakhir. Setelah itu Rawatin bisa mulai menghitung jadwal servis.',
              style: TextStyle(color: colors.muted, height: 1.4),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: _showOilReminderSettings,
              icon: const Icon(AppIcons.play),
              label: const Text('Atur kilometer motor'),
            ),
          ],
        ),
      );
    }
    final ranked =
        active.map((component) {
          final schedule = _componentSchedule(component, data);
          return (component: component, schedule: schedule);
        }).toList()..sort((a, b) {
          int rank(ComponentSchedule? schedule) => switch (schedule?.status) {
            ComponentScheduleStatus.due => 0,
            ComponentScheduleStatus.soon => 1,
            ComponentScheduleStatus.notConfigured => 2,
            ComponentScheduleStatus.noData => 3,
            ComponentScheduleStatus.safe => 4,
            null => 4,
          };
          final statusOrder = rank(a.schedule).compareTo(rank(b.schedule));
          if (statusOrder != 0) return statusOrder;
          return (a.schedule?.remainingKm ?? 0).compareTo(
            b.schedule?.remainingKm ?? 0,
          );
        });
    if (ranked.isEmpty) return _buildStatusCard();

    final attention = ranked
        .where(
          (item) =>
              item.schedule?.status == ComponentScheduleStatus.due ||
              item.schedule?.status == ComponentScheduleStatus.soon,
        )
        .toList();
    final incompleteScheduleParts = ranked
        .where(
          (item) =>
              item.schedule == null ||
              item.schedule?.status == ComponentScheduleStatus.noData ||
              item.schedule?.status == ComponentScheduleStatus.notConfigured,
        )
        .map((item) => item.component)
        .toList();
    final safeEntries = ranked
        .where((item) => item.schedule?.status == ComponentScheduleStatus.safe)
        .toList();
    final safe = safeEntries.map((item) => item.component).toList();
    final visibleAttention = attention.take(1).toList();
    final firstSafe = safeEntries.isEmpty ? null : safeEntries.first;
    final safeSubtitle = firstSafe == null
        ? 'Tidak perlu tindakan sekarang.'
        : 'Terdekat: ${firstSafe.component.name}, '
              '${firstSafe.schedule!.remainingKm <= 0 ? 'sudah waktunya dicek' : '${formatKm(firstSafe.schedule!.remainingKm)} lagi'}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (attention.isNotEmpty) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  'Perlu perhatian',
                  style: AppType.cardTitle.copyWith(
                    color: colors.ink,
                    fontSize: 16,
                  ),
                ),
              ),
              RawatinStatusBadge(
                label: '${attention.length} jadwal',
                icon: AppIcons.due,
                color:
                    attention.any(
                      (item) =>
                          item.schedule?.status == ComponentScheduleStatus.due,
                    )
                    ? colors.due
                    : colors.soon,
                background:
                    attention.any(
                      (item) =>
                          item.schedule?.status == ComponentScheduleStatus.due,
                    )
                    ? colors.dueSoft
                    : colors.soonSoft,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        for (final item in visibleAttention) ...[
          _buildComponentCard(item.component, data, dashboard: true),
          const SizedBox(height: AppSpacing.md),
        ],
        if (attention.length > visibleAttention.length) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _openCareAll,
              icon: const Icon(AppIcons.arrowForward, size: 16),
              label: Text(
                'Lihat ${attention.length - visibleAttention.length} jadwal lainnya',
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (incompleteScheduleParts.isNotEmpty) ...[
          CollapsiblePartGroup(
            storageKey: 'incomplete-schedule',
            title:
                'Jadwal belum dilengkapi (${incompleteScheduleParts.length})',
            subtitle: 'Opsional: tambahkan catatan servis agar perkiraan berikutnya lebih akurat.',
            icon: AppIcons.noData,
            color: colors.muted,
            soft: colors.surfaceSoft,
            statusLabel: 'Belum ada catatan',
            statusColor: colors.muted,
            statusSoft: colors.surfaceSoft,
            statusIcon: AppIcons.noData,
            parts: incompleteScheduleParts,
            iconFor: _componentIcon,
            onOpen: (component) => _showComponentActions(
              component,
              _findComponentState(data, component.name),
            ),
            onRecord: _showRecordComponentForm,
            onConfigureInterval: (component) => _editComponentInterval(
              component,
              _findComponentState(data, component.name),
            ),
            statusFor: (component) => component.userIntervalKmOnly
                ? 'Atur interval km'
                : 'Belum ada catatan',
            configureLabelFor: (component) => component.userIntervalKmOnly
                ? 'Atur interval km'
                : 'Catat servis pertama',
            configureIntervalFor: (component) => component.userIntervalKmOnly,
            recordLabelFor: (component) => component.userIntervalKmOnly
                ? 'Catat servis'
                : 'Catat servis pertama',
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (safe.isNotEmpty) ...[
          CollapsiblePartGroup(
            storageKey: 'safe-parts',
            title: 'Aman (${safe.length})',
            subtitle: safeSubtitle,
            icon: AppIcons.checkCircle,
            color: colors.safe,
            soft: colors.safeSoft,
            statusLabel: 'Aman',
            statusColor: colors.safe,
            statusSoft: colors.safeSoft,
            statusIcon: AppIcons.check,
            parts: safe,
            iconFor: _componentIcon,
            onOpen: (component) => _showComponentActions(
              component,
              _findComponentState(data, component.name),
            ),
            onRecord: _showRecordComponentForm,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        OutlinedButton.icon(
          onPressed: _editOilInterval,
          icon: const Icon(Icons.tune_rounded),
          label: const Text('Ubah interval ganti oli'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        RawatinCard(
          padding: EdgeInsets.zero,
          child: InkWell(
            onTap: _openOilGuide,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Row(
                children: [
                  RawatinIconTile(
                    icon: AppIcons.oil,
                    color: colors.primaryDark,
                    soft: colors.primarySoft,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Panduan oli',
                          style: AppType.cardTitle.copyWith(
                            color: colors.ink,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Cek spesifikasi dan takaran oli sesuai motor kamu.',
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Icon(AppIcons.arrowForward, color: colors.primary, size: 20),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusCard() {
    final colors = RawatinColors.of(context);
    final data = _motorData;
    final schedule = data == null
        ? null
        : const OilScheduleCalculator().calculate(data);
    final remaining = schedule?.distanceRemaining;
    final due = schedule?.isDue ?? false;
    final soon = schedule?.status == OilScheduleStatus.soon;
    final statusColor = due
        ? colors.due
        : soon
        ? colors.soon
        : colors.safe;
    final statusBackground = due
        ? colors.dueSoft
        : soon
        ? colors.soonSoft
        : colors.safeSoft;
    final statusIcon = due
        ? AppIcons.due
        : soon
        ? AppIcons.soon
        : AppIcons.check;
    final statusLabel = due
        ? 'Jatuh tempo'
        : soon
        ? 'Segera'
        : 'Aman';
    final timeBasis = data?.reminderBasis == ReminderBasis.time;
    final reminder = schedule == null
        ? '—'
        : timeBasis
        ? (schedule.daysRemaining ?? 0) <= 0
              ? 'Sudah waktunya'
              : '${schedule.daysRemaining} hari lagi'
        : remaining == 0
        ? 'Sudah waktunya'
        : remaining! < 0
        ? 'Terlambat ${formatKm(remaining.abs())}'
        : '${formatKm(remaining)} lagi';
    final caption = schedule == null
        ? 'Isi data motor untuk melihat jadwal oli.'
        : timeBasis
        ? 'menuju jadwal ganti oli berikutnya'
        : remaining! <= 0
        ? remaining == 0
              ? 'Jadwal ganti oli sudah tercapai.'
              : 'Jadwal ganti oli sudah terlewat.'
        : 'menuju jadwal ganti oli berikutnya';
    final progress = data == null || data.oilInterval <= 0 || timeBasis
        ? 0.0
        : ((data.currentOdometer - data.lastOilOdometer) / data.oilInterval)
              .clamp(0.0, 1.0)
              .toDouble();

    return RawatinCard(
      color: colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: RawatinSectionHeading(
                  eyebrow: 'JADWAL OLI',
                  title: 'Ganti oli berikutnya',
                ),
              ),
              RawatinIconTile(
                icon: AppIcons.oil,
                color: statusColor,
                soft: statusBackground,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Align(
            alignment: Alignment.centerLeft,
            child: RawatinStatusBadge(
              label: statusLabel,
              icon: statusIcon,
              color: statusColor,
              background: statusBackground,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            reminder,
            style: AppType.metric.copyWith(
              color: due ? colors.due : colors.ink,
              fontSize: remaining != null && remaining.abs() >= 100000
                  ? 30
                  : 38,
              height: 1.05,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            caption,
            style: TextStyle(color: colors.muted, fontSize: 13, height: 1.45),
          ),
          if (data != null && schedule != null) ...[
            const SizedBox(height: AppSpacing.lg),
            SlimProgressIndicator(
              value: progress,
              color: statusColor,
              label: '${(progress * 100).round()}% interval terpakai',
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          Divider(color: colors.line),
          const SizedBox(height: AppSpacing.lg),
          RawatinSummaryRow(
            label: 'Odometer sekarang',
            value: data == null ? '—' : formatKm(data.currentOdometer),
          ),
          const SizedBox(height: 12),
          RawatinSummaryRow(
            label: 'Ganti oli terakhir',
            value: data == null ? '—' : formatKm(data.lastOilOdometer),
          ),
          const SizedBox(height: 12),
          RawatinSummaryRow(
            label: 'Tanggal servis',
            value: data?.lastOilChangeDate == null
                ? 'Belum dicatat'
                : formatShortDate(data!.lastOilChangeDate!),
          ),
          const SizedBox(height: 12),
          if (data?.reminderBasis != ReminderBasis.time)
            RawatinSummaryRow(
              label: 'Target berikutnya',
              value: schedule == null ? '—' : formatKm(schedule.nextOdometer),
            ),
          if (schedule?.nextDate != null) ...[
            const SizedBox(height: 12),
            RawatinSummaryRow(
              label: 'Target berdasarkan waktu',
              value: formatShortDate(schedule!.nextDate!),
            ),
            const SizedBox(height: 12),
            RawatinSummaryRow(
              label: 'Sisa waktu',
              value: schedule.daysRemaining! <= 0
                  ? 'Jatuh tempo'
                  : '${schedule.daysRemaining} hari',
            ),
          ],
          if (data != null &&
              (data.odometerLogs.isNotEmpty ||
                  data.serviceHistory.isNotEmpty)) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                RawatinInfoChip(
                  icon: AppIcons.speed,
                  label: '${data.odometerLogs.length} log odometer',
                ),
                RawatinInfoChip(
                  icon: AppIcons.wrench,
                  label: '${data.serviceHistory.length} catatan servis',
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          OutlinedButton.icon(
            onPressed: data == null ? null : _editOilInterval,
            icon: const Icon(Icons.tune_rounded),
            label: const Text('Ubah interval ganti oli'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          FilledButton.icon(
            onPressed: data == null ? null : _recordOilChange,
            icon: const Icon(AppIcons.checkCircleOutline, size: 19),
            label: const Text('Catat ganti oli'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            data == null
                ? 'Tombol aktif setelah data motor disimpan.'
                : 'Ganti oli terakhir dicatat di ${formatKm(data.lastOilOdometer)}.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.muted, fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }

  String? get _motorTypeLabel => switch (widget.profile?.motorType) {
    'matic' => 'Matic',
    'bebek' => 'Bebek',
    'sport' => 'Sport',
    _ => null,
  };

  String? get _coolingLabel => switch (widget.profile?.cooling) {
    'udara' => 'Pendingin udara',
    'cair' => 'Pendingin cair',
    _ => null,
  };

  String? get _frontBrakeLabel => switch (widget.profile?.frontBrake) {
    'cakram' => 'Rem cakram',
    'tromol' => 'Rem tromol',
    _ => null,
  };
}

class _OdometerComparisonRow extends StatelessWidget {
  const _OdometerComparisonRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final color = emphasize
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Expanded(
          child: Text(label, style: TextStyle(color: color)),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.w700, color: color),
        ),
      ],
    );
  }
}
