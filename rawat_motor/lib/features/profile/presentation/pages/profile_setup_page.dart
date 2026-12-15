import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/services/vehicle_photo_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/vehicle_age.dart';
import '../../../../core/widgets/rawatin_logo.dart';
import '../../domain/entities/driver_motor_profile.dart';
import '../../domain/entities/motor_model_catalog.dart';
import '../widgets/vehicle_avatar.dart';
import '../widgets/vehicle_photo_crop_page.dart';
import '../widgets/vehicle_photo_viewer.dart';
import '../../../maintenance/domain/entities/maintenance_motor_catalog.dart';
import '../../../maintenance/data/repositories/default_interval_repository.dart';

Map<String, String> brakeSystemOptionsForBrand(String? brand) {
  final normalizedBrand = brand?.trim().toLowerCase();
  final isHonda = normalizedBrand == 'honda';
  final isYamaha = normalizedBrand == 'yamaha';
  return {
    if (isHonda) 'CBS': 'CBS',
    if (isHonda || isYamaha) 'ABS': 'ABS',
    if (isYamaha) 'UBS': 'UBS',
  };
}

class ProfileSetupPage extends StatefulWidget {
  const ProfileSetupPage({
    required this.onSave,
    this.onRestoreFromCloud,
    this.initialProfile,
    this.catalog,
    this.photoService,
    super.key,
  });
  final Future<void> Function(DriverMotorProfile profile) onSave;
  final Future<void> Function()? onRestoreFromCloud;
  final DriverMotorProfile? initialProfile;
  final MotorModelCatalog? catalog;
  final VehiclePhotoService? photoService;

  @override
  State<ProfileSetupPage> createState() => _ProfileSetupPageState();
}

class _ProfileSetupPageState extends State<ProfileSetupPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _brand = TextEditingController();
  final _model = TextEditingController();
  final _year = TextEditingController(text: DateTime.now().year.toString());
  final _nickname = TextEditingController();
  String? _motorType;
  String? _cooling;
  String? _frontBrake;
  String? _rearBrake;
  String? _brakeSystem;
  String? _motorVariant;
  String? _photoPath;
  String? _savedPhotoPath;
  final Set<String> _photoPathsPendingDeletion = <String>{};
  final Set<String> _photoPathsCreatedDuringEdit = <String>{};
  DateTime? _purchaseDate;
  late final VehiclePhotoService _photoService;
  late String _profileId;
  MotorModelCatalog _catalog = const MotorModelCatalog(brands: []);
  MotorBrand? _selectedBrand;
  MotorModel? _selectedModel;
  List<MaintenanceMotor> _maintenanceMotors = const [];
  MaintenanceMotor? _selectedMaintenanceMotor;
  bool _manualMotor = true;
  bool _typeEdited = false;
  bool _coolingEdited = false;
  bool _saving = false;
  bool _showOptionalDetails = false;
  bool get _isEditing => widget.initialProfile != null;
  bool get _isHonda =>
      (_selectedBrand?.name ?? _brand.text).trim().toLowerCase() == 'honda';
  bool get _isYamaha =>
      (_selectedBrand?.name ?? _brand.text).trim().toLowerCase() == 'yamaha';
  bool get _showBrakeSystem => _isHonda || _isYamaha;
  Map<String, String> get _brakeSystemOptions =>
      brakeSystemOptionsForBrand(_selectedBrand?.name ?? _brand.text);

  @override
  void initState() {
    super.initState();
    _showOptionalDetails = _isEditing;
    _photoService = widget.photoService ?? VehiclePhotoService();
    _loadCatalog();
    _loadMaintenanceMotors();
    final profile = widget.initialProfile;
    _profileId = profile?.id.isNotEmpty == true
        ? profile!.id
        : DateTime.now().microsecondsSinceEpoch.toString();
    if (profile != null) {
      _name.text = profile.driverName;
      _brand.text = profile.brand;
      _model.text = profile.model;
      _year.text = profile.year.toString();
      _motorType = profile.motorType;
      _cooling = profile.cooling;
      _frontBrake = profile.frontBrake;
      _rearBrake = profile.rearBrake;
      _brakeSystem = profile.brakeSystem;
      _motorVariant = profile.motorVariant;
      _nickname.text = profile.nickname ?? '';
      _photoPath = profile.photoPath;
      _savedPhotoPath = profile.photoPath;
      _purchaseDate = profile.purchaseDate;
      _manualMotor = true;
    }
  }

  Future<void> _loadCatalog() async {
    try {
      final catalog =
          widget.catalog ??
          MotorModelCatalog.fromJson(
            jsonDecode(await rootBundle.loadString('data/model_motor.json'))
                as Map<String, dynamic>,
          );
      if (mounted) {
        setState(() {
          _catalog = catalog;
          _restoreCatalogSelection();
        });
      }
    } catch (_) {
      // Form manual tetap dapat digunakan jika asset katalog belum terbaca.
    }
  }

  void _restoreCatalogSelection() {
    if (!_isEditing) return;
    final brand = _catalog.brands
        .where(
          (item) => item.name.toLowerCase() == _brand.text.trim().toLowerCase(),
        )
        .firstOrNull;
    final model = brand?.models
        .where(
          (item) =>
              item.name.toLowerCase() == _model.text.trim().toLowerCase() ||
              item.aliases.any(
                (alias) =>
                    alias.toLowerCase() == _model.text.trim().toLowerCase(),
              ) ||
              // Before the generation split, the catalog's sole Vario 125
              // entry represented the KZR/Techno model.
              (item.name == 'Vario 125 Techno' &&
                  _model.text.trim().toLowerCase() == 'vario 125'),
        )
        .firstOrNull;
    if (brand != null && model != null) {
      _selectedBrand = brand;
      _selectedModel = model;
      _manualMotor = false;
      _applyCatalogModel(model, preserveExisting: true);
    } else {
      // Model yang tidak ada di katalog tetap dipertahankan sebagai isian manual.
      _manualMotor = true;
    }
  }

  void _applyCatalogModel(MotorModel model, {bool preserveExisting = false}) {
    _selectedMaintenanceMotor = _findMaintenanceMotor(model);
    _motorType = model.motorType;
    _cooling = model.cooling;
    _frontBrake = model.frontBrake ?? (preserveExisting ? _frontBrake : null);
    _rearBrake = model.rearBrake ?? (preserveExisting ? _rearBrake : null);
    _brakeSystem =
        model.brakeSystem ??
        (preserveExisting && _brakeSystemOptions.containsKey(_brakeSystem)
            ? _brakeSystem
            : null);
    _motorVariant = model.variant ?? (preserveExisting ? _motorVariant : null);
    if (_selectedMaintenanceMotor != null &&
        _selectedMaintenanceMotor!.cooling != 'TODO_VERIFY') {
      _cooling = _selectedMaintenanceMotor!.cooling;
    }
    _typeEdited = false;
    _coolingEdited = false;
  }

  String? get _resolvedTransmission {
    final maintenanceTransmission = _selectedMaintenanceMotor?.transmission;
    if (maintenanceTransmission != null &&
        maintenanceTransmission != 'TODO_VERIFY') {
      return maintenanceTransmission;
    }
    return _selectedModel?.transmission;
  }

  Future<void> _loadMaintenanceMotors() async {
    try {
      final catalog = await const DefaultIntervalRepository().loadMotors();
      if (mounted) setState(() => _maintenanceMotors = catalog.motors);
    } catch (_) {}
  }

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    _model.dispose();
    _year.dispose();
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        DriverMotorProfile(
          id: _profileId,
          driverName: _name.text.trim(),
          brand: _brand.text.trim(),
          model: _model.text.trim(),
          year: int.parse(_year.text),
          motorType: _motorType,
          cooling: _cooling,
          frontBrake: _frontBrake,
          rearBrake: _rearBrake,
          brakeSystem: _brakeSystem,
          motorVariant: _motorVariant,
          maintenanceMotorId: _selectedMaintenanceMotor?.id,
          transmission: _resolvedTransmission,
          nickname: _nickname.text.trim().isEmpty
              ? null
              : _nickname.text.trim(),
          photoPath: _photoPath,
          purchaseDate: _purchaseDate,
        ),
      );
      for (final path in _photoPathsPendingDeletion) {
        await _photoService.deletePhoto(path);
      }
      _photoPathsPendingDeletion.clear();
      _photoPathsCreatedDuringEdit.clear();
      _savedPhotoPath = _photoPath;
    } catch (_) {
      for (final path in _photoPathsCreatedDuringEdit) {
        await _photoService.deletePhoto(path);
      }
      _photoPathsCreatedDuringEdit.clear();
      _photoPathsPendingDeletion.clear();
      if (mounted) {
        setState(() {
          _photoPath = _savedPhotoPath;
          _saving = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profil gagal disimpan. Coba lagi.')),
        );
      }
    }
  }

  MaintenanceMotor? _findMaintenanceMotor(MotorModel model) {
    final normalized =
        '${model.name} ${model.generation ?? ''} '
                '${model.aliases.join(' ')} ${model.variant ?? ''}'
            .toLowerCase();
    for (final motor in _maintenanceMotors) {
      if (normalized == motor.name.toLowerCase() ||
          (motor.id == 'yamaha-fazzio' && normalized.contains('fazzio')) ||
          (motor.id == 'yamaha-mio-gear-2024' && model.name == 'Gear 125') ||
          (motor.id == 'yamaha-nmax-turbo-yecvt' &&
              normalized.contains('nmax turbo')) ||
          (motor.id == 'yamaha-aerox-alpha-turbo-yecvt' &&
              normalized.contains('aerox alpha turbo')) ||
          (motor.id == 'honda-beat-k0j' && normalized.contains('beat')) ||
          (motor.id == 'honda-vario-125-kzr' &&
              (normalized.contains('kzr') ||
                  model.name == 'Vario 125 Techno'))) {
        return motor;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppPalette.canvas,
    appBar: _isEditing
        ? AppBar(
            backgroundColor: AppPalette.canvas,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: const Text('Edit profil'),
          )
        : null,
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, _isEditing ? 12 : 24, 20, 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_isEditing)
                    const Row(
                      children: [
                        RawatinLogo(size: 42),
                        SizedBox(width: 11),
                        Text(
                          'Rawatin',
                          style: TextStyle(
                            color: ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  if (widget.onRestoreFromCloud != null) ...[
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: widget.onRestoreFromCloud,
                        icon: const Icon(Icons.cloud_download_outlined),
                        label: const Text('Pulihkan kendaraan dari cloud'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 26),
                  Container(
                    padding: EdgeInsets.all(_isEditing ? 20 : 24),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFE9EFE3), Color(0xFFF7F2E9)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isEditing
                                    ? 'PROFIL PENGENDARA'
                                    : 'MULAI PERJALANAN',
                                style: TextStyle(
                                  color: green,
                                  letterSpacing: 1.2,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 9),
                              Text(
                                _isEditing
                                    ? 'Perbarui\nprofilmu.'
                                    : 'Kenalan dulu,\nyuk.',
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 30,
                                  height: 1.08,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _isEditing
                                    ? 'Sesuaikan data pengendara dan motor agar Rawatin tetap relevan.'
                                    : 'Biar pengingat perawatan lebih pas untuk kamu dan motor kesayanganmu.',
                                style: TextStyle(
                                  color: ink.withValues(alpha: 0.72),
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Icon(
                          Icons.two_wheeler_rounded,
                          color: green,
                          size: 68,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: EdgeInsets.all(_isEditing ? 18 : 22),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _StepLabel(isEditing: _isEditing),
                        const SizedBox(height: 18),
                        _field(
                          _name,
                          'Nama pengendara',
                          'Contoh: Irvan',
                          icon: Icons.person_outline_rounded,
                        ),
                        const SizedBox(height: 14),
                        if (_catalog.brands.isNotEmpty) ...[
                          _searchDropdown(
                            label: 'Merek motor',
                            hint: 'Cari atau pilih merek',
                            value: _selectedBrand?.name,
                            options: [
                              ..._catalog.brands.map((brand) => brand.name),
                              'Lainnya',
                            ],
                            onChanged: (value) {
                              setState(() {
                                _selectedBrand = _catalog.brands
                                    .where((b) => b.name == value)
                                    .firstOrNull;
                                _selectedModel = null;
                                _selectedMaintenanceMotor = null;
                                _model.clear();
                                _manualMotor = value == 'Lainnya';
                                _brand.text = _manualMotor ? '' : value ?? '';
                                _frontBrake = null;
                                _rearBrake = null;
                                _brakeSystem = null;
                              });
                            },
                          ),
                          if (_selectedBrand != null) ...[
                            const SizedBox(height: 14),
                            _searchDropdown(
                              label: 'Model motor',
                              hint: 'Cari atau pilih model',
                              value: _selectedModel?.name,
                              options: [
                                ..._selectedBrand!.models.map(
                                  (model) => model.displayLabel,
                                ),
                                'Lainnya',
                              ],
                              searchText: {
                                for (final model in _selectedBrand!.models)
                                  model.displayLabel: model.searchLabel,
                              },
                              onChanged: (value) {
                                if (value == 'Lainnya') {
                                  setState(() {
                                    _manualMotor = true;
                                    _selectedModel = null;
                                    _brand.text = _selectedBrand!.name;
                                    _model.clear();
                                  });
                                  return;
                                }
                                final model = _selectedBrand!.models
                                    .where((m) => m.displayLabel == value)
                                    .firstOrNull;
                                setState(() {
                                  _selectedModel = model;
                                  _manualMotor = model == null;
                                  if (model != null) {
                                    _model.text = model.name;
                                    _applyCatalogModel(model);
                                  }
                                });
                              },
                            ),
                          ],
                        ],
                        if (_manualMotor) ...[
                          if (_catalog.brands.isNotEmpty)
                            const SizedBox(height: 14),
                          _field(
                            _brand,
                            'Merek motor',
                            'Contoh: Yamaha',
                            icon: Icons.two_wheeler_outlined,
                          ),
                          const SizedBox(height: 14),
                          _field(
                            _model,
                            'Model motor',
                            'Contoh: Gear 125',
                            icon: Icons.directions_bike_outlined,
                          ),
                        ],
                        const SizedBox(height: 14),
                        _field(
                          _year,
                          'Tahun motor',
                          'Contoh: 2024',
                          digitsOnly: true,
                          icon: Icons.calendar_month_outlined,
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _dropdown(
                                value: _motorType,
                                label: 'Jenis motor',
                                hint: 'Pilih jenis motor',
                                icon: Icons.category_outlined,
                                items: const {
                                  'matic': 'Matic',
                                  'bebek': 'Bebek',
                                  'sport': 'Sport',
                                },
                                onChanged: (value) => setState(() {
                                  _motorType = value;
                                  if (_selectedModel != null) {
                                    _typeEdited = true;
                                  }
                                }),
                              ),
                            ),
                            if (_selectedModel != null) ...[
                              const SizedBox(width: 8),
                              _autoChip(_typeEdited),
                            ],
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _dropdown(
                                value: _cooling,
                                label: 'Sistem pendingin',
                                hint: 'Pilih pendingin',
                                icon: Icons.ac_unit_rounded,
                                items: const {
                                  'udara': 'Udara',
                                  'oli': 'Oli',
                                  'cair': 'Cair',
                                  'TODO_VERIFY': 'Perlu diverifikasi',
                                },
                                onChanged: (value) => setState(() {
                                  _cooling = value;
                                  if (_selectedModel != null) {
                                    _coolingEdited = true;
                                  }
                                }),
                              ),
                            ),
                            if (_selectedModel != null) ...[
                              const SizedBox(width: 8),
                              _autoChip(_coolingEdited),
                            ],
                          ],
                        ),
                        const SizedBox(height: 16),
                        InkWell(
                          onTap: () => setState(
                            () => _showOptionalDetails = !_showOptionalDetails,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                const Icon(Icons.tune_rounded, color: green),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Detail tambahan',
                                        style: TextStyle(
                                          color: ink,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        'Opsional · rem, foto, nama panggilan, tanggal beli',
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  _showOptionalDetails
                                      ? Icons.expand_less_rounded
                                      : Icons.expand_more_rounded,
                                  color: muted,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_showOptionalDetails) ...[
                          _dropdown(
                            value: _frontBrake,
                            label: 'Rem depan',
                            hint: 'Pilih rem depan',
                            icon: Icons.disc_full_rounded,
                            items: const {
                              'cakram': 'Cakram',
                              'tromol': 'Tromol',
                            },
                            requiredField: false,
                            onChanged: (value) =>
                                setState(() => _frontBrake = value),
                          ),
                          const SizedBox(height: 14),
                          _dropdown(
                            value: _rearBrake,
                            label: 'Rem belakang',
                            hint: 'Pilih rem belakang',
                            icon: Icons.disc_full_rounded,
                            items: const {
                              'cakram': 'Cakram',
                              'tromol': 'Tromol',
                            },
                            requiredField: false,
                            onChanged: (value) =>
                                setState(() => _rearBrake = value),
                          ),
                          if (_showBrakeSystem) ...[
                            const SizedBox(height: 14),
                            _dropdown(
                              value: _brakeSystem,
                              label: 'Sistem pengereman',
                              hint: 'Pilih sistem pengereman',
                              icon: Icons.security_rounded,
                              items: _brakeSystemOptions,
                              requiredField: false,
                              onChanged: (value) =>
                                  setState(() => _brakeSystem = value),
                            ),
                          ],
                          if (_selectedModel != null &&
                              (_selectedModel!.frontBrake != null ||
                                  _selectedModel!.rearBrake != null) &&
                              !_selectedModel!.brakeVerified) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'Data rem varian ini belum terverifikasi. Cocokkan dengan buku manual motor kamu.',
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                          ],
                          const SizedBox(height: 20),
                          const Divider(height: 1),
                          const SizedBox(height: 16),
                          const Text(
                            'Kendaraanku',
                            style: TextStyle(
                              color: ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Foto, nama panggilan, dan tanggal beli motor.',
                            style: TextStyle(color: muted, fontSize: 13),
                          ),
                          const SizedBox(height: 18),
                          Center(
                            child: VehicleAvatar(
                              photoPath: _photoPath,
                              size: 96,
                              showEditBadge: true,
                              onTap: _showPhotoOptions,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Center(
                            child: Text(
                              'Ketuk foto untuk lihat, ganti, atau hapus',
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                          ),
                          const SizedBox(height: 16),
                          _field(
                            _nickname,
                            'Nama panggilan motor',
                            'Contoh: Si Merah',
                            icon: Icons.badge_outlined,
                            isRequired: false,
                            maxLength: 40,
                            validator: (value) {
                              if (value != null && value.trim().length > 40) {
                                return 'Nama panggilan maksimal 40 karakter.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 6),
                          Builder(
                            builder: (context) {
                              final modelName = _model.text.trim().isNotEmpty
                                  ? _model.text.trim()
                                  : (_selectedModel?.name ?? '');
                              final brandName = _brand.text.trim().isNotEmpty
                                  ? _brand.text.trim()
                                  : (_selectedBrand?.name ?? '');
                              final fullModel = [
                                brandName,
                                modelName,
                              ].where((s) => s.isNotEmpty).join(' ');
                              return Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: Text(
                                  'Model: ${fullModel.isNotEmpty ? fullModel : 'Belum dipilih'}',
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 12.5,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 14),
                          _datePickerField(),
                          if (_purchaseDate != null) ...[
                            const SizedBox(height: 10),
                            _buildAgeBadge()!,
                          ],
                        ],
                        const SizedBox(height: 22),
                        FilledButton.icon(
                          onPressed: _saving ? null : _submit,
                          icon: _saving
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  _isEditing
                                      ? Icons.save_outlined
                                      : Icons.arrow_forward_rounded,
                                ),
                          label: Text(
                            _saving
                                ? 'Menyimpan…'
                                : _isEditing
                                ? 'Simpan perubahan'
                                : 'Simpan dan lanjutkan',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: green,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(54),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                            textStyle: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 14, color: muted),
                      SizedBox(width: 6),
                      Text(
                        'Profil tersimpan aman di perangkat ini',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> _showPhotoOptions() async {
    final colors = RawatinColors.of(context);
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomSheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Foto Kendaraan',
                style: AppType.cardTitle.copyWith(
                  color: colors.ink,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _photoPath == null
                    ? 'Pilih foto dari galeri atau kamera'
                    : 'Lihat, ganti, atau hapus foto kendaraan',
                style: TextStyle(color: colors.muted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              if (_photoPath != null)
                ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colors.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.visibility_rounded,
                      color: colors.primaryDark,
                    ),
                  ),
                  title: const Text('Lihat foto'),
                  subtitle: const Text(
                    'Buka foto besar dan perbesar detailnya',
                  ),
                  onTap: () {
                    Navigator.of(bottomSheetContext).pop();
                    VehiclePhotoViewer.show(context, _photoPath);
                  },
                ),
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.photo_library_rounded,
                    color: colors.primaryDark,
                  ),
                ),
                title: const Text('Pilih dari galeri'),
                subtitle: const Text(
                  'Buka galeri perangkat untuk memilih foto',
                ),
                onTap: () {
                  Navigator.of(bottomSheetContext).pop();
                  _pickPhoto(ImageSource.gallery);
                },
              ),
              if (_photoService.isCameraSupported)
                ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colors.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.camera_alt_rounded,
                      color: colors.primaryDark,
                    ),
                  ),
                  title: const Text('Ambil dengan kamera'),
                  subtitle: const Text(
                    'Gunakan kamera untuk memotret langsung',
                  ),
                  onTap: () {
                    Navigator.of(bottomSheetContext).pop();
                    _pickPhoto(ImageSource.camera);
                  },
                ),
              if (_photoPath != null)
                ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colors.dueSoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.delete_outline_rounded,
                      color: colors.due,
                    ),
                  ),
                  title: Text(
                    'Hapus foto',
                    style: TextStyle(
                      color: colors.due,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () async {
                    Navigator.of(bottomSheetContext).pop();
                    final confirmed = await _confirmDeletePhoto();
                    if (!confirmed || !mounted) return;
                    _queuePhotoForDeletion(_photoPath);
                    setState(() => _photoPath = null);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final selection = await _photoService.pickPhoto(source: source);
      if (selection == null || !mounted) return;
      final croppedBytes = await Navigator.of(context).push<Uint8List>(
        MaterialPageRoute(
          builder: (_) => VehiclePhotoCropPage(bytes: selection.bytes),
        ),
      );
      if (croppedBytes == null || !mounted) return;
      final newPath = await _photoService.savePhotoBytes(
        bytes: croppedBytes,
        extension: 'png',
        profileId: _profileId,
      );
      if (mounted) {
        _queuePhotoForDeletion(_photoPath);
        _photoPathsCreatedDuringEdit.add(newPath);
        setState(() => _photoPath = newPath);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(VehiclePhotoService.resolveErrorMessage(e)),
            action: SnackBarAction(label: 'Tutup', onPressed: () {}),
          ),
        );
      }
    }
  }

  void _queuePhotoForDeletion(String? path) {
    if (path != null && path.isNotEmpty) {
      _photoPathsPendingDeletion.add(path);
    }
  }

  Future<bool> _confirmDeletePhoto() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus foto kendaraan?'),
        content: const Text(
          'Foto akan dihapus setelah profil berhasil disimpan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _selectPurchaseDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _purchaseDate ?? now,
      firstDate: DateTime(1970),
      lastDate: now,
      helpText: 'PILIH TANGGAL BELI MOTOR',
      cancelText: 'BATAL',
      confirmText: 'PILIH',
    );
    if (picked != null && mounted) {
      setState(() => _purchaseDate = picked);
    }
  }

  String _indonesianMonth(int month) {
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    if (month >= 1 && month <= 12) {
      return months[month - 1];
    }
    return '';
  }

  Widget _datePickerField() {
    final dateText = _purchaseDate != null
        ? '${_purchaseDate!.day} ${_indonesianMonth(_purchaseDate!.month)} ${_purchaseDate!.year}'
        : 'Pilih tanggal beli';

    return InkWell(
      onTap: _selectPurchaseDate,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(color: line),
          borderRadius: BorderRadius.circular(12),
          color: Colors.white,
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_month_outlined, color: muted, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tanggal beli motor (opsional)',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateText,
                    style: TextStyle(
                      color: _purchaseDate != null ? ink : muted,
                      fontSize: 14,
                      fontWeight: _purchaseDate != null
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
            if (_purchaseDate != null)
              IconButton(
                tooltip: 'Hapus tanggal beli',
                icon: const Icon(Icons.clear_rounded, size: 18, color: muted),
                onPressed: () => setState(() => _purchaseDate = null),
              )
            else
              const Icon(Icons.arrow_drop_down_rounded, color: muted),
          ],
        ),
      ),
    );
  }

  Widget? _buildAgeBadge() {
    if (_purchaseDate == null) return null;
    final ageText = formatVehicleAge(_purchaseDate);
    if (ageText == null) return null;

    final colors = RawatinColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.primarySoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.primary.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(Icons.schedule_rounded, size: 18, color: colors.primaryDark),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              ageText,
              style: TextStyle(
                color: colors.primaryDark,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    String hint, {
    bool digitsOnly = false,
    IconData? icon,
    bool isRequired = true,
    int? maxLength,
    String? Function(String?)? validator,
  }) => TextFormField(
    controller: controller,
    keyboardType: digitsOnly ? TextInputType.number : TextInputType.text,
    inputFormatters: [
      if (digitsOnly) FilteringTextInputFormatter.digitsOnly,
      if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
    ],
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon == null ? null : Icon(icon, color: muted, size: 20),
      counterText: '',
    ),
    validator:
        validator ??
        (value) {
          if (isRequired && (value == null || value.trim().isEmpty)) {
            return 'Bagian ini perlu diisi.';
          }
          if (digitsOnly) {
            final year = int.tryParse(value ?? '');
            if (year == null || year < 1950 || year > DateTime.now().year + 1) {
              return 'Masukkan tahun motor yang valid.';
            }
          }
          return null;
        },
  );

  Widget _dropdown({
    required String? value,
    required String label,
    required String hint,
    required IconData icon,
    required Map<String, String> items,
    bool requiredField = true,
    required ValueChanged<String?> onChanged,
  }) => DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: muted, size: 20),
    ),
    hint: Text(hint),
    items: [
      for (final entry in items.entries)
        DropdownMenuItem(value: entry.key, child: Text(entry.value)),
    ],
    onChanged: onChanged,
    validator: (selected) =>
        requiredField && selected == null ? 'Bagian ini perlu diisi.' : null,
  );

  Widget _searchDropdown({
    required String label,
    required String hint,
    required String? value,
    required List<String> options,
    Map<String, String> searchText = const {},
    required ValueChanged<String?> onChanged,
  }) => FormField<String>(
    initialValue: value,
    validator: (selected) =>
        selected == null ? 'Bagian ini perlu diisi.' : null,
    builder: (field) => InkWell(
      onTap: () async {
        final selected = await showDialog<String>(
          context: context,
          builder: (context) => _SearchOptionDialog(
            title: label,
            options: options,
            searchText: searchText,
          ),
        );
        if (selected != null) {
          field.didChange(selected);
          onChanged(selected);
        }
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.search_rounded, color: muted, size: 20),
          suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
          errorText: field.errorText,
        ),
        child: Text(
          value ?? hint,
          style: TextStyle(color: value == null ? muted : ink),
        ),
      ),
    ),
  );

  Widget _autoChip(bool edited) => Chip(
    label: Text(edited ? 'Manual' : 'Otomatis'),
    avatar: Icon(
      edited ? Icons.edit_rounded : Icons.auto_awesome_rounded,
      size: 15,
    ),
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
  );
}

class _SearchOptionDialog extends StatefulWidget {
  const _SearchOptionDialog({
    required this.title,
    required this.options,
    required this.searchText,
  });
  final String title;
  final List<String> options;
  final Map<String, String> searchText;

  @override
  State<_SearchOptionDialog> createState() => _SearchOptionDialogState();
}

class _SearchOptionDialogState extends State<_SearchOptionDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.options
        .where(
          (item) => (widget.searchText[item] ?? item).toLowerCase().contains(
            _query.toLowerCase(),
          ),
        )
        .toList();
    return AlertDialog(
      title: Text('Cari ${widget.title.toLowerCase()}'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Ketik untuk mencari',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final option in filtered)
                    ListTile(
                      title: Text(option),
                      onTap: () => Navigator.pop(context, option),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
      ],
    );
  }
}

class _StepLabel extends StatelessWidget {
  const _StepLabel({required this.isEditing});

  final bool isEditing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (!isEditing)
        Container(
          width: 27,
          height: 27,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: sage, shape: BoxShape.circle),
          child: const Text(
            '1',
            style: TextStyle(color: green, fontWeight: FontWeight.w800),
          ),
        ),
      if (!isEditing) const SizedBox(width: 10),
      Text(
        isEditing ? 'Data profil' : 'Profil pengendara & motor',
        style: const TextStyle(
          color: ink,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
    ],
  );
}
