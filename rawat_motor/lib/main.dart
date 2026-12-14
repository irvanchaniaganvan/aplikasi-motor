import 'package:flutter/material.dart';

import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/services/vehicle_photo_service.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/rawatin_intro_page.dart';
import 'core/widgets/rawatin_page_transition.dart';
import 'features/maintenance/data/repositories/local_motor_data_repository.dart';
import 'features/maintenance/domain/entities/service_record.dart';
import 'features/trips/data/repositories/local_trip_repository.dart';
import 'features/maintenance/domain/use_cases/load_motor_data.dart';
import 'features/maintenance/domain/use_cases/save_motor_data.dart';
import 'features/maintenance/presentation/pages/oil_reminder_page.dart';
import 'features/profile/data/repositories/local_profile_repository.dart';
import 'features/profile/data/services/cloud_auth_service.dart';
import 'features/profile/data/services/cloud_attachment_service.dart';
import 'features/profile/data/services/cloud_vehicle_backup_service.dart';
import 'features/profile/data/services/supabase_config.dart';
import 'features/profile/domain/entities/driver_motor_profile.dart';
import 'features/profile/presentation/pages/local_account_page.dart';
import 'features/profile/presentation/pages/account_profile_page.dart';
import 'features/profile/presentation/pages/profile_setup_page.dart';
import 'features/trips/data/services/android_trip_foreground_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    );
  }
  AndroidTripForegroundService.initialize();
  runApp(const RawatinApp());
}

class RawatinApp extends StatelessWidget {
  const RawatinApp({super.key});

  @override
  Widget build(BuildContext context) {
    final profileRepository = LocalProfileRepository(SharedPreferencesAsync());
    final motorDataRepository = LocalMotorDataRepository(
      SharedPreferencesAsync(),
    );
    return MaterialApp(
      title: 'Rawatin',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: RawatinStartup(
        builder: (_) => _buildStartupPage(
          profileRepository: profileRepository,
          motorDataRepository: motorDataRepository,
          cloudAuth: SupabaseConfig.isConfigured
              ? CloudAuthService(Supabase.instance.client)
              : null,
        ),
      ),
    );
  }
}

class RawatinStartup extends StatefulWidget {
  const RawatinStartup({required this.builder, super.key});

  final WidgetBuilder builder;

  @override
  State<RawatinStartup> createState() => _RawatinStartupState();
}

class _RawatinStartupState extends State<RawatinStartup> {
  bool _showIntro = true;

  @override
  Widget build(BuildContext context) {
    if (_showIntro) {
      return RawatinIntroPage(
        onFinished: () => setState(() => _showIntro = false),
      );
    }
    return RawatinPageTransition(child: widget.builder(context));
  }
}

Widget _buildStartupPage({
  required LocalProfileRepository profileRepository,
  required LocalMotorDataRepository motorDataRepository,
  CloudAuthService? cloudAuth,
}) {
  return FutureBuilder<List<Object?>>(
    future: Future.wait<Object?>([
      profileRepository.loadAll(),
      profileRepository.loadAccountEmail(),
      profileRepository.isSignedIn(),
      profileRepository.loadSelectedProfileId(),
    ]),
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) {
        return const Scaffold(
          body: Center(child: Text('Data akun gagal dimuat.')),
        );
      }
      final profiles = snapshot.data![0] as List<DriverMotorProfile>;
      final selectedId = snapshot.data!.length > 3
          ? snapshot.data![3] as String?
          : null;
      final profile = profiles.isEmpty
          ? null
          : profiles.where((item) => item.id == selectedId).firstOrNull ??
                profiles.first;
      final cloudUserId = cloudAuth?.currentUserId;
      final email = cloudAuth == null
          ? snapshot.data![1] as String?
          : cloudAuth.currentUserEmail;
      final signedIn = cloudAuth == null
          ? snapshot.data![2] as bool
          : cloudUserId != null;

      if (!signedIn || email == null) {
        return _buildAccountPage(
          context: context,
          profileRepository: profileRepository,
          motorDataRepository: motorDataRepository,
          accountEmail: email,
          cloudAuth: cloudAuth,
        );
      }
      if (profile == null) {
        return _buildProfileSetupPage(
          context: context,
          profileRepository: profileRepository,
          motorDataRepository: motorDataRepository,
        );
      }
      return _buildDashboard(
        context: context,
        profileRepository: profileRepository,
        motorDataRepository: motorDataRepository,
        profile: profile,
        vehicles: profiles,
      );
    },
  );
}

Widget _buildAccountPage({
  required BuildContext context,
  required LocalProfileRepository profileRepository,
  required LocalMotorDataRepository motorDataRepository,
  String? accountEmail,
  CloudAuthService? cloudAuth,
}) {
  return LocalAccountPage(
    cloudAuthEnabled: cloudAuth != null,
    supportsGoogleOAuth: supportsCloudIdentity(CloudIdentityProvider.google),
    supportsAppleOAuth: supportsCloudIdentity(CloudIdentityProvider.apple),
    onOAuthSignIn: cloudAuth == null
        ? null
        : (provider) async {
            try {
              await cloudAuth.signInWithProvider(provider);
              if (!context.mounted) return null;
              await _finishSignIn(
                context: context,
                profileRepository: profileRepository,
                motorDataRepository: motorDataRepository,
              );
              return null;
            } catch (error) {
              cloudAuth.logIdentityLinkFailure(error);
              return socialSignInFailureMessage(error, provider: provider);
            }
          },
    onRequestPasswordReset: cloudAuth == null
        ? null
        : (email) async {
            try {
              await cloudAuth.requestPasswordReset(email);
              return null;
            } catch (error) {
              return cloudAuthErrorMessage(error);
            }
          },
    onCompletePasswordReset: cloudAuth == null
        ? null
        : (email, recoveryLink, newPassword) async {
            try {
              await cloudAuth.completePasswordReset(
                email: email,
                recoveryLink: recoveryLink,
                newPassword: newPassword,
              );
              return null;
            } catch (error) {
              return cloudAuthErrorMessage(error);
            }
          },
    initialMode: cloudAuth != null || accountEmail != null
        ? LocalAccountMode.signIn
        : LocalAccountMode.create,
    initialEmail: accountEmail,
    onSubmit: (mode, email, password) async {
      if (cloudAuth != null) {
        try {
          final result = await cloudAuth.submit(
            createAccount: mode == LocalAccountMode.create,
            email: email,
            password: password,
          );
          if (result == CloudAuthResult.emailConfirmationRequired) {
            return 'Akun dibuat. Buka email konfirmasi, lalu masuk setelah email terverifikasi.';
          }
        } catch (error) {
          return cloudAuthErrorMessage(error);
        }
        if (!context.mounted) return null;

        return _finishSignIn(
          context: context,
          profileRepository: profileRepository,
          motorDataRepository: motorDataRepository,
        );
      }

      if (mode == LocalAccountMode.create) {
        final existing = await profileRepository.loadAccountEmail();
        if (existing != null) {
          return 'Akun lokal sudah ada. Pilih Masuk untuk melanjutkan.';
        }
        await profileRepository.saveAccountCredentials(email, password);
        if (!context.mounted) return null;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => _buildProfileSetupPage(
              context: context,
              profileRepository: profileRepository,
              motorDataRepository: motorDataRepository,
            ),
          ),
        );
        return null;
      }

      final storedEmail = await profileRepository.loadAccountEmail();
      if (storedEmail == null) {
        return 'Belum ada akun lokal. Pilih Buat akun dulu.';
      }
      if (storedEmail.toLowerCase() != email.trim().toLowerCase()) {
        return 'Email atau kata sandi salah.';
      }
      final storedPassword = await profileRepository.loadAccountPassword();
      if (storedPassword != null && storedPassword != password) {
        return 'Email atau kata sandi salah.';
      }
      if (storedPassword == null) {
        // Akun lama belum punya kata sandi; simpan kata sandi pertama.
        await profileRepository.saveAccountPassword(password);
      }
      if (!context.mounted) return null;
      return _finishSignIn(
        context: context,
        profileRepository: profileRepository,
        motorDataRepository: motorDataRepository,
      );
    },
  );
}

Future<String?> _finishSignIn({
  required BuildContext context,
  required LocalProfileRepository profileRepository,
  required LocalMotorDataRepository motorDataRepository,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  await profileRepository.setSignedIn(true);
  String? syncMessage;
  if (SupabaseConfig.isConfigured &&
      Supabase.instance.client.auth.currentUser != null) {
    syncMessage = await _syncAccountData(profileRepository: profileRepository);
  }
  final profiles = await profileRepository.loadAll();
  final selectedId = await profileRepository.loadSelectedProfileId();
  final profile =
      profiles.where((item) => item.id == selectedId).firstOrNull ??
      profiles.firstOrNull;
  if (!context.mounted) return null;
  Navigator.of(context).pushReplacement(
    MaterialPageRoute(
      builder: (destinationContext) => profile == null
          ? _buildProfileSetupPage(
              context: destinationContext,
              profileRepository: profileRepository,
              motorDataRepository: motorDataRepository,
            )
          : _buildDashboard(
              context: destinationContext,
              profileRepository: profileRepository,
              motorDataRepository: motorDataRepository,
              profile: profile,
              vehicles: profiles,
            ),
    ),
  );
  if (syncMessage != null) {
    messenger.showSnackBar(SnackBar(content: Text(syncMessage)));
  }
  return null;
}

Future<String?> _syncAccountData({
  required LocalProfileRepository profileRepository,
}) async {
  try {
    final preferences = SharedPreferencesAsync();
    final localProfiles = await profileRepository.loadAll();
    final result = await CloudVehicleBackupService(Supabase.instance.client)
        .syncMissingRecords(
          localVehicles: localProfiles,
          loadMaintenance: (vehicleId) => LocalMotorDataRepository(
            preferences,
            vehicleId: vehicleId,
          ).load(),
        );
    for (final record in result.importedRecords) {
      final maintenance = record.maintenance;
      if (maintenance == null) continue;
      await LocalMotorDataRepository(
        preferences,
        vehicleId: record.profile.id,
      ).save(maintenance);
    }
    final allProfiles = await profileRepository.importVehiclesIfMissing(
      result.importedRecords.map((record) => record.profile).toList(),
    );
    if (localProfiles.isEmpty && allProfiles.isNotEmpty) {
      await profileRepository.setSelectedProfileId(allProfiles.first.id);
    }
    final attachmentService = CloudAttachmentService(Supabase.instance.client);
    var downloadedAttachments = 0;
    for (final profile in allProfiles) {
      downloadedAttachments += await _downloadAttachmentsForVehicle(
        service: attachmentService,
        profileRepository: profileRepository,
        profile: profile,
      );
    }
    final details = <String>[];
    if (result.imported > 0) {
      details.add('${result.imported} kendaraan diunduh');
    }
    if (result.uploaded > 0) {
      details.add('${result.uploaded} kendaraan dicadangkan');
    }
    if (result.conflicts > 0) {
      details.add('${result.conflicts} konflik dilewati tanpa perubahan');
    }
    if (downloadedAttachments > 0) {
      details.add('$downloadedAttachments foto/nota diunduh');
    }
    return details.isEmpty
        ? 'Data kendaraan dan perawatan sudah tersinkron.'
        : 'Sinkronisasi selesai: ${details.join('; ')}.';
  } catch (_) {
    return 'Sinkronisasi cloud belum berhasil. Data di perangkat tetap aman; coba lagi saat koneksi tersedia.';
  }
}

Future<int> _downloadAttachmentsForVehicle({
  required CloudAttachmentService service,
  required LocalProfileRepository profileRepository,
  required DriverMotorProfile profile,
}) async {
  final attachments = await service.listForVehicle(profile.id);
  if (attachments.isEmpty) return 0;
  final root = await getApplicationDocumentsDirectory();
  final photoService = VehiclePhotoService();
  var downloaded = 0;
  var updatedProfile = profile;
  var data = await LocalMotorDataRepository(
    SharedPreferencesAsync(),
    vehicleId: profile.id,
  ).load();
  for (final attachment in attachments) {
    if (attachment.type == CloudAttachmentType.vehiclePhoto &&
        (updatedProfile.photoPath == null ||
            updatedProfile.photoPath!.isEmpty)) {
      final path = await photoService.savePhotoBytes(
        bytes: Uint8List.fromList(await service.download(attachment)),
        profileId: profile.id,
        extension: attachment.objectPath.split('.').last,
      );
      updatedProfile = updatedProfile.copyWith(photoPath: path);
      downloaded++;
    } else if (attachment.type == CloudAttachmentType.serviceReceipt &&
        data != null) {
      final motorData = data;
      for (var i = 0; i < motorData.serviceHistory.length; i++) {
        final serviceRecord = motorData.serviceHistory[i];
        final expectedKey =
            '${serviceRecord.date.millisecondsSinceEpoch}_${serviceRecord.odometer}_$i';
        if (attachment.key != expectedKey ||
            (serviceRecord.receiptPath?.isNotEmpty ?? false)) {
          continue;
        }
        final receiptDirectory = Directory('${root.path}/service_receipts');
        await receiptDirectory.create(recursive: true);
        final extension = attachment.objectPath.split('.').last;
        final path =
            '${receiptDirectory.path}/${profile.id}_${attachment.key}.$extension';
        final file = File(path);
        if (!await file.exists()) {
          await file.writeAsBytes(
            await service.download(attachment),
            flush: true,
          );
        }
        final history = List<ServiceRecord>.from(motorData.serviceHistory);
        history[i] = serviceRecord.copyWith(receiptPath: path);
        data = motorData.copyWith(serviceHistory: history);
        downloaded++;
        break;
      }
    }
  }
  if (updatedProfile.photoPath != profile.photoPath) {
    final profiles = await profileRepository.loadAll();
    await profileRepository.saveAll(
      profiles
          .map((item) => item.id == profile.id ? updatedProfile : item)
          .toList(growable: false),
    );
  }
  if (data != null) {
    await LocalMotorDataRepository(
      SharedPreferencesAsync(),
      vehicleId: profile.id,
    ).save(data);
  }
  return downloaded;
}

Future<void> _confirmAndUploadAttachments({
  required BuildContext context,
  required List<DriverMotorProfile> profiles,
}) async {
  final client = Supabase.instance.client;
  if (client.auth.currentUser == null) return;
  final attachments =
      <
        ({
          File file,
          String vehicleId,
          CloudAttachmentType type,
          String key,
          String label,
        })
      >[];
  for (final profile in profiles) {
    final photoPath = profile.photoPath;
    if (photoPath != null && photoPath.isNotEmpty) {
      final photo = File(photoPath);
      if (await photo.exists()) {
        attachments.add((
          file: photo,
          vehicleId: profile.id,
          type: CloudAttachmentType.vehiclePhoto,
          key: 'profile_photo',
          label: 'Foto motor — ${profile.nickname ?? profile.model}',
        ));
      }
    }
    final data = await LocalMotorDataRepository(
      SharedPreferencesAsync(),
      vehicleId: profile.id,
    ).load();
    for (var i = 0; i < (data?.serviceHistory.length ?? 0); i++) {
      final service = data!.serviceHistory[i];
      final receiptPath = service.receiptPath;
      if (receiptPath == null || receiptPath.isEmpty) continue;
      final receipt = File(receiptPath);
      if (!await receipt.exists()) continue;
      attachments.add((
        file: receipt,
        vehicleId: profile.id,
        type: CloudAttachmentType.serviceReceipt,
        key: '${service.date.millisecondsSinceEpoch}_${service.odometer}_$i',
        label:
            'Nota servis — ${profile.nickname ?? profile.model}, ${service.item}',
      ));
    }
  }

  if (!context.mounted) return;
  if (attachments.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Tidak ada foto atau nota lokal yang siap diunggah.'),
      ),
    );
    return;
  }
  final consent = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Izinkan unggah foto dan nota?'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${attachments.length} file akan diunggah ke penyimpanan privat akun Supabase ini. File tetap tersimpan di perangkat. Persetujuan ini hanya berlaku untuk daftar berikut:',
              ),
              const SizedBox(height: 12),
              ...attachments.map(
                (attachment) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('• ${attachment.label}'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Izinkan dan unggah'),
        ),
      ],
    ),
  );
  if (consent != true || !context.mounted) return;

  try {
    final service = CloudAttachmentService(client);
    var uploaded = 0;
    var alreadyInCloud = 0;
    for (final profile in profiles) {
      final remote = await service.listForVehicle(profile.id);
      final remoteKeys = remote
          .map((item) => '${item.type.name}:${item.key}')
          .toSet();
      for (final attachment in attachments.where(
        (item) => item.vehicleId == profile.id,
      )) {
        if (remoteKeys.contains('${attachment.type.name}:${attachment.key}')) {
          alreadyInCloud++;
          continue;
        }
        await service.uploadFile(
          file: attachment.file,
          vehicleId: attachment.vehicleId,
          type: attachment.type,
          key: attachment.key,
        );
        uploaded++;
      }
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$uploaded file diunggah. $alreadyInCloud sudah ada di cloud.',
        ),
      ),
    );
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Unggah tidak selesai. File lokal tetap aman; periksa koneksi dan konfigurasi Supabase Storage.',
        ),
      ),
    );
  }
}

Widget _buildProfileSetupPage({
  required BuildContext context,
  required LocalProfileRepository profileRepository,
  required LocalMotorDataRepository motorDataRepository,
}) {
  return ProfileSetupPage(
    onRestoreFromCloud: SupabaseConfig.isConfigured
        ? () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('Pulihkan kendaraan dari cloud?'),
                content: const Text(
                  'Cadangan akan diunduh ke perangkat ini. Data profil dan perawatan lokal yang sudah ada tidak akan ditimpa. Path foto dan nota tidak dapat dipulihkan.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Batal'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('Pulihkan'),
                  ),
                ],
              ),
            );
            if (confirmed != true || !context.mounted) return;
            try {
              final result = await CloudVehicleBackupService(
                Supabase.instance.client,
              ).restore(localVehicleIds: const {});
              if (result.restored.isEmpty) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      result.alreadyOnDevice == 0
                          ? 'Belum ada kendaraan di cadangan cloud akun ini.'
                          : 'Semua kendaraan dari cloud sudah ada di perangkat.',
                    ),
                  ),
                );
                return;
              }
              for (final record in result.restored) {
                final maintenance = record.maintenance;
                if (maintenance == null) continue;
                await LocalMotorDataRepository(
                  SharedPreferencesAsync(),
                  vehicleId: record.profile.id,
                ).save(maintenance);
              }
              final allProfiles = await profileRepository
                  .importVehiclesIfMissing(
                    result.restored.map((record) => record.profile).toList(),
                  );
              final selected = result.restored.first.profile;
              await profileRepository.setSelectedProfileId(selected.id);
              if (!context.mounted) return;
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (destinationContext) => _buildDashboard(
                    context: destinationContext,
                    profileRepository: profileRepository,
                    motorDataRepository: motorDataRepository,
                    profile: selected,
                    vehicles: allProfiles,
                  ),
                ),
              );
            } catch (_) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Pemulihan gagal. Data lokal tetap aman. Periksa koneksi dan skema Supabase, lalu coba lagi.',
                  ),
                ),
              );
            }
          }
        : null,
    onSave: (profile) async {
      await profileRepository.saveVehicle(profile);
      if (!context.mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => _buildDashboard(
            context: context,
            profileRepository: profileRepository,
            motorDataRepository: motorDataRepository,
            profile: profile,
            vehicles: [profile],
          ),
        ),
      );
    },
  );
}

Widget _buildDashboard({
  required BuildContext context,
  required LocalProfileRepository profileRepository,
  required LocalMotorDataRepository motorDataRepository,
  required DriverMotorProfile profile,
  List<DriverMotorProfile> vehicles = const [],
}) {
  final cloudBackup = SupabaseConfig.isConfigured
      ? CloudVehicleBackupService(Supabase.instance.client)
      : null;
  return OilReminderPage(
    loadMotorData: LoadMotorData(
      LocalMotorDataRepository(SharedPreferencesAsync(), vehicleId: profile.id),
    ),
    saveMotorData: SaveMotorData(
      LocalMotorDataRepository(SharedPreferencesAsync(), vehicleId: profile.id),
    ),
    profile: profile,
    vehicles: vehicles.isEmpty ? [profile] : vehicles,
    vehicleCount: vehicles.isEmpty ? 1 : vehicles.length,
    onBackupVehicles: cloudBackup == null
        ? null
        : () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('Cadangkan kendaraan ke cloud?'),
                content: const Text(
                  'Profil motor dan data odometer/servis akan dikirim ke akun Supabase ini. Path foto motor dan nota, perjalanan, serta kata sandi lokal tidak ikut dikirim. Data lokal tetap tersimpan. Kendaraan yang ID-nya sudah ada di cloud akan dilewati tanpa ditimpa.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Batal'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('Cadangkan'),
                  ),
                ],
              ),
            );
            if (confirmed != true || !context.mounted) return;
            try {
              final result = await cloudBackup.backup(
                vehicles: vehicles.isEmpty ? [profile] : vehicles,
                loadMaintenance: (vehicleId) => LocalMotorDataRepository(
                  SharedPreferencesAsync(),
                  vehicleId: vehicleId,
                ).load(),
              );
              if (!context.mounted) return;
              final message = result.uploaded == 0
                  ? 'Tidak ada kendaraan baru dicadangkan: semua ID lokal sudah ada di cloud dan tidak diubah.'
                  : '${result.uploaded} kendaraan dicadangkan. ${result.alreadyInCloud} dengan ID yang sudah ada di cloud dilewati tanpa diubah.';
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(message)));
            } catch (_) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Cadangan gagal. Data di perangkat tetap aman. Pastikan skema Supabase sudah disiapkan lalu coba lagi.',
                    ),
                  ),
                );
            }
          },
    onRestoreVehicles: cloudBackup == null
        ? null
        : () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('Pulihkan kendaraan dari cloud?'),
                content: const Text(
                  'Kendaraan cloud yang belum ada di perangkat akan ditambahkan. Data lokal dengan ID sama tidak akan diubah. Pemulihan tidak mengunduh foto motor atau nota, dan tidak menghapus data cloud.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Batal'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('Pulihkan'),
                  ),
                ],
              ),
            );
            if (confirmed != true || !context.mounted) return;
            try {
              final existingProfiles = await profileRepository.loadAll();
              final result = await cloudBackup.restore(
                localVehicleIds: existingProfiles
                    .map((vehicle) => vehicle.id)
                    .toSet(),
              );
              for (final record in result.restored) {
                final maintenance = record.maintenance;
                if (maintenance == null) continue;
                await LocalMotorDataRepository(
                  SharedPreferencesAsync(),
                  vehicleId: record.profile.id,
                ).save(maintenance);
              }
              final allProfiles = await profileRepository
                  .importVehiclesIfMissing(
                    result.restored.map((record) => record.profile).toList(),
                  );
              if (!context.mounted) return;
              if (result.restored.isEmpty) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(
                        result.alreadyOnDevice == 0
                            ? 'Belum ada kendaraan di cadangan cloud akun ini.'
                            : '${result.alreadyOnDevice} kendaraan sudah ada di perangkat; tidak ada data yang diubah.',
                      ),
                    ),
                  );
                return;
              }
              final preferredId = existingProfiles.isEmpty
                  ? result.restored.first.profile.id
                  : profile.id;
              await profileRepository.setSelectedProfileId(preferredId);
              if (!context.mounted) return;
              final selected = allProfiles.firstWhere(
                (vehicle) => vehicle.id == preferredId,
              );
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(
                      '${result.restored.length} kendaraan dipulihkan. ${result.alreadyOnDevice} yang sudah ada di perangkat tidak diubah.',
                    ),
                  ),
                );
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (destinationContext) => _buildDashboard(
                    context: destinationContext,
                    profileRepository: profileRepository,
                    motorDataRepository: motorDataRepository,
                    profile: selected,
                    vehicles: allProfiles,
                  ),
                ),
              );
            } catch (_) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Pemulihan gagal. Data lokal tetap aman. Pastikan skema Supabase tersedia lalu coba lagi.',
                    ),
                  ),
                );
            }
          },
    onUploadAttachments: SupabaseConfig.isConfigured
        ? () => _confirmAndUploadAttachments(
            context: context,
            profiles: vehicles.isEmpty ? [profile] : vehicles,
          )
        : null,
    onOpenAccountProfile: SupabaseConfig.isConfigured
        ? () {
            final auth = CloudAuthService(Supabase.instance.client);
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AccountProfilePage(
                  email: auth.currentUserEmail ?? 'Akun Rawatin',
                  displayName: auth.displayName,
                  emailVerified: auth.isEmailVerified,
                  googleConnected: auth.hasProvider(
                    CloudIdentityProvider.google,
                  ),
                  appleConnected: auth.hasProvider(CloudIdentityProvider.apple),
                  googleEmail: auth.identityEmail(CloudIdentityProvider.google),
                  appleEmail: auth.identityEmail(CloudIdentityProvider.apple),
                  supportsGoogle: supportsCloudIdentity(
                    CloudIdentityProvider.google,
                  ),
                  supportsApple: supportsCloudIdentity(
                    CloudIdentityProvider.apple,
                  ),
                  passwordSignInAvailable: auth.hasEmailPasswordIdentity,
                  signInMethodCount: auth.signInMethodCount,
                  onLinkGoogle: () => _performLinkCloudIdentity(
                    context: context,
                    auth: auth,
                    provider: CloudIdentityProvider.google,
                  ),
                  onLinkApple: () => _performLinkCloudIdentity(
                    context: context,
                    auth: auth,
                    provider: CloudIdentityProvider.apple,
                  ),
                  onUnlinkGoogle: () => _performUnlinkCloudIdentity(
                    context: context,
                    auth: auth,
                    provider: CloudIdentityProvider.google,
                  ),
                  onUnlinkApple: () => _performUnlinkCloudIdentity(
                    context: context,
                    auth: auth,
                    provider: CloudIdentityProvider.apple,
                  ),
                  onSaveDisplayName: (name) => _updateAccountDisplayName(
                    context: context,
                    auth: auth,
                    name: name,
                  ),
                  onChangePassword: (password) => _changeAccountPassword(
                    context: context,
                    auth: auth,
                    password: password,
                  ),
                  onSignOut: () async {
                    await _signOut(
                      context: context,
                      profileRepository: profileRepository,
                      motorDataRepository: motorDataRepository,
                      cloudAuth: auth,
                    );
                    return true;
                  },
                  onReauthenticate: (password) => _reauthenticateAccount(
                    context: context,
                    auth: auth,
                    password: password,
                  ),
                  onDeleteAccount: null,
                  accountDeletionAvailable: false,
                ),
              ),
            );
          }
        : null,
    onSelectVehicle: (selected) async {
      await profileRepository.setSelectedProfileId(selected.id);
      if (!context.mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => _buildDashboard(
            context: context,
            profileRepository: profileRepository,
            motorDataRepository: motorDataRepository,
            profile: selected,
            vehicles: vehicles,
          ),
        ),
      );
    },
    onAddVehicle: () {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ProfileSetupPage(
            onSave: (newProfile) async {
              await profileRepository.saveVehicle(newProfile);
              final updated = [...vehicles, newProfile];
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(
                    builder: (_) => _buildDashboard(
                      context: context,
                      profileRepository: profileRepository,
                      motorDataRepository: motorDataRepository,
                      profile: newProfile,
                      vehicles: updated,
                    ),
                  ),
                  (route) => route.isFirst,
                );
              }
            },
          ),
        ),
      );
    },
    onManageVehicles: () async {
      final toDelete = await showDialog<DriverMotorProfile>(
        context: context,
        builder: (dialogContext) => ManageVehiclesDialog(vehicles: vehicles),
      );
      if (toDelete == null || !context.mounted) return;
      final errorColor = Theme.of(context).colorScheme.error;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Hapus kendaraan?'),
          content: Text(
            'Kendaraan ${toDelete.nickname ?? '${toDelete.brand} ${toDelete.model}'} akan dihapus permanen dari perangkat ini. Data servis, log odometer, perjalanan, dan foto kendaraan yang terkait juga akan dihapus. Tindakan ini tidak bisa dibatalkan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: errorColor),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Hapus permanen'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;

      final preferences = SharedPreferencesAsync();
      final vehicleData = await LocalMotorDataRepository(
        preferences,
        vehicleId: toDelete.id,
      ).load();
      final deleted = await profileRepository.deleteVehicle(toDelete.id);
      if (deleted == null) return;
      final photoService = VehiclePhotoService();
      await photoService.deletePhoto(deleted.photoPath);
      for (final record in vehicleData?.serviceHistory ?? const []) {
        await photoService.deletePhoto(record.receiptPath);
      }
      await LocalMotorDataRepository.clearVehicleData(preferences, toDelete.id);
      await LocalTripRepository().deleteVehicleTrips(toDelete.id);
      final remaining = (await profileRepository.loadAll());
      if (!context.mounted) return;
      if (remaining.isEmpty) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => _buildProfileSetupPage(
              context: context,
              profileRepository: profileRepository,
              motorDataRepository: motorDataRepository,
            ),
          ),
          (_) => false,
        );
        return;
      }
      final selectedId = await profileRepository.loadSelectedProfileId();
      final selected =
          remaining.where((vehicle) => vehicle.id == selectedId).firstOrNull ??
          remaining.first;
      if (!context.mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => _buildDashboard(
            context: context,
            profileRepository: profileRepository,
            motorDataRepository: motorDataRepository,
            profile: selected,
            vehicles: remaining,
          ),
        ),
      );
    },
    onEditProfile: () {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ProfileSetupPage(
            initialProfile: profile,
            onSave: (updated) async {
              await profileRepository.saveVehicle(updated);
              final updatedVehicles = vehicles
                  .map((item) => item.id == updated.id ? updated : item)
                  .toList();
              if (!context.mounted) return;
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (_) => _buildDashboard(
                    context: context,
                    profileRepository: profileRepository,
                    motorDataRepository: motorDataRepository,
                    profile: updated,
                    vehicles: updatedVehicles,
                  ),
                ),
              );
            },
          ),
        ),
      );
    },
    onSignOut: () => _signOut(
      context: context,
      profileRepository: profileRepository,
      motorDataRepository: motorDataRepository,
      cloudAuth: SupabaseConfig.isConfigured
          ? CloudAuthService(Supabase.instance.client)
          : null,
    ),
  );
}

Future<bool> _performLinkCloudIdentity({
  required BuildContext context,
  required CloudAuthService auth,
  required CloudIdentityProvider provider,
}) async {
  final providerName = provider == CloudIdentityProvider.google
      ? 'Google'
      : 'Apple';
  if (!supportsCloudIdentity(provider)) {
    _showIdentityMessage(
      context,
      '$providerName belum tersedia di perangkat ini.',
    );
    return false;
  }
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Hubungkan $providerName ke akun ini?'),
      content: Text(
        'Setelah berhasil, $providerName akan menjadi cara masuk tambahan ke akun Rawatin yang sedang aktif ini. Data kendaraan dan perawatan tetap berada di akun yang sama.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Lanjutkan'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  try {
    if (auth.hasProvider(provider)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$providerName sudah terhubung ke akun ini.')),
      );
      return true;
    }
    await auth.linkProvider(provider);
    if (!context.mounted) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${provider == CloudIdentityProvider.google ? 'Google' : 'Apple'} sudah dihubungkan ke akun Rawatin ini.',
        ),
      ),
    );
    return true;
  } catch (error) {
    auth.logIdentityLinkFailure(error);
    if (!context.mounted) return false;
    final message = identityLinkFailureMessage(error, provider: provider);
    if (message != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          action: SnackBarAction(
            label: 'Coba lagi',
            onPressed: () => _performLinkCloudIdentity(
              context: context,
              auth: auth,
              provider: provider,
            ),
          ),
        ),
      );
    }
    return false;
  }
}

void _showIdentityMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> _performUnlinkCloudIdentity({
  required BuildContext context,
  required CloudAuthService auth,
  required CloudIdentityProvider provider,
}) async {
  try {
    await auth.unlinkProvider(provider);
    return true;
  } catch (error) {
    auth.logIdentityLinkFailure(error);
    if (context.mounted) {
      _showIdentityMessage(
        context,
        'Tidak dapat memutuskan cara masuk ini. Pastikan kamu masih punya cara masuk lain lalu coba lagi.',
      );
    }
    return false;
  }
}

Future<bool> _updateAccountDisplayName({
  required BuildContext context,
  required CloudAuthService auth,
  required String name,
}) async {
  try {
    await auth.updateDisplayName(name);
    return true;
  } catch (error) {
    auth.logIdentityLinkFailure(error);
    if (context.mounted) {
      _showIdentityMessage(context, 'Nama belum tersimpan. Coba lagi.');
    }
    return false;
  }
}

Future<bool> _changeAccountPassword({
  required BuildContext context,
  required CloudAuthService auth,
  required String password,
}) async {
  try {
    await auth.changePassword(password);
    if (context.mounted) {
      _showIdentityMessage(context, 'Kata sandi berhasil diubah.');
    }
    return true;
  } catch (error) {
    auth.logIdentityLinkFailure(error);
    if (context.mounted) {
      _showIdentityMessage(context, 'Kata sandi belum berubah. Coba lagi.');
    }
    return false;
  }
}

Future<bool> _reauthenticateAccount({
  required BuildContext context,
  required CloudAuthService auth,
  required String password,
}) async {
  try {
    await auth.reauthenticateWithPassword(password);
    return true;
  } catch (error) {
    auth.logIdentityLinkFailure(error);
    if (context.mounted) {
      _showIdentityMessage(
        context,
        'Masuk ulang gagal. Periksa kata sandi lalu coba lagi.',
      );
    }
    return false;
  }
}

class ManageVehiclesDialog extends StatelessWidget {
  const ManageVehiclesDialog({required this.vehicles, super.key});

  final List<DriverMotorProfile> vehicles;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Kelola kendaraanmu'),
    content: SizedBox(
      width: 360,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.55,
        ),
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: vehicles.length,
          itemBuilder: (context, index) {
            final vehicle = vehicles[index];
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${vehicle.brand} ${vehicle.model}'),
              subtitle: vehicle.nickname == null
                  ? null
                  : Text(vehicle.nickname!),
              trailing: const Icon(Icons.delete_outline),
              onTap: () => Navigator.pop(context, vehicle),
            );
          },
        ),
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

Future<void> _signOut({
  required BuildContext context,
  required LocalProfileRepository profileRepository,
  required LocalMotorDataRepository motorDataRepository,
  CloudAuthService? cloudAuth,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Keluar dari akun?'),
      content: const Text(
        'Kamu bisa masuk lagi dengan akun yang sama. Profil dan data perawatan tetap tersimpan di perangkat ini.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Keluar'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;

  final email = cloudAuth == null
      ? await profileRepository.loadAccountEmail()
      : cloudAuth.currentUserEmail;
  await cloudAuth?.signOut();
  await profileRepository.setSignedIn(false);
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(
      builder: (accountContext) => _buildAccountPage(
        context: accountContext,
        profileRepository: profileRepository,
        motorDataRepository: motorDataRepository,
        accountEmail: email,
        cloudAuth: cloudAuth,
      ),
    ),
    (_) => false,
  );
}
