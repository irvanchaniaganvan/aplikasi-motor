import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/rawatin_logo.dart';
import '../../../profile/domain/entities/driver_motor_profile.dart';

enum AppSection {
  home('Beranda', AppIcons.home),
  care('Perawatan', AppIcons.wrench),
  history('Riwayat', AppIcons.history),
  trips('Perjalanan', Icons.route_rounded);

  const AppSection(this.label, this.icon);

  final String label;
  final IconData icon;
}

class RawatinSidebar extends StatelessWidget {
  const RawatinSidebar({
    required this.selected,
    required this.onSelect,
    this.profile,
    this.onOpenSettings,
    super.key,
  });
  final AppSection selected;
  final ValueChanged<AppSection> onSelect;
  final DriverMotorProfile? profile;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = RawatinColors.of(context);
    return Container(
      width: 252,
      decoration: BoxDecoration(
        color: colors.surfaceSoft,
        border: Border(right: BorderSide(color: colors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      const RawatinBrandMark(),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'RAWATIN',
                              style: AppType.cardTitle.copyWith(
                                color: colors.ink,
                                fontSize: 21,
                                letterSpacing: 1.5,
                              ),
                            ),
                            Text(
                              'PERAWATAN MOTOR',
                              style: AppType.eyebrow.copyWith(
                                color: colors.muted,
                                fontSize: 8,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                Padding(
                  padding: const EdgeInsets.only(left: 12, bottom: 8),
                  child: Text(
                    'NAVIGASI',
                    style: AppType.eyebrow.copyWith(
                      color: colors.muted,
                      fontSize: 9,
                    ),
                  ),
                ),
                for (final section in AppSection.values)
                  _navItem(section, colors),
                _actionItem(
                  AppIcons.settings,
                  'Pengaturan motor',
                  onOpenSettings,
                  colors,
                ),
              ],
            ),
          ),
          const Spacer(),
          if (profile != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  border: Border.all(color: colors.line),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: colors.primarySoft,
                      foregroundColor: colors.primaryDark,
                      child: Text(
                        profile!.driverName.isEmpty
                            ? '?'
                            : profile!.driverName[0].toUpperCase(),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile!.driverName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            '${profile!.brand} ${profile!.model}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: colors.muted, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _navItem(AppSection section, RawatinColors colors) {
    final active = selected == section;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          selected: active,
          selectedTileColor: colors.primarySoft,
          selectedColor: colors.primaryDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          minLeadingWidth: 22,
          leading: Icon(
            section.icon,
            color: active ? colors.primaryDark : colors.muted,
            size: 20,
          ),
          title: Text(
            section.label,
            style: TextStyle(
              color: active ? colors.primaryDark : colors.inkSoft,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              fontSize: 13,
            ),
          ),
          onTap: () => onSelect(section),
          dense: true,
        ),
      ),
    );
  }

  Widget _actionItem(
    IconData icon,
    String label,
    VoidCallback? onTap,
    RawatinColors colors,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          minLeadingWidth: 22,
          leading: Icon(icon, color: colors.muted, size: 20),
          title: Text(
            label,
            style: TextStyle(
              color: colors.inkSoft,
              fontWeight: FontWeight.w500,
              fontSize: 13,
            ),
          ),
          onTap: onTap,
          dense: true,
        ),
      ),
    );
  }
}

class RawatinBrandMark extends StatelessWidget {
  const RawatinBrandMark({super.key});

  @override
  Widget build(BuildContext context) => const RawatinLogo(size: 38);
}

class RawatinTopBar extends StatelessWidget {
  const RawatinTopBar({
    required this.title,
    this.profile,
    this.onEditProfile,
    this.onSignOut,
    this.onBackupVehicles,
    this.onRestoreVehicles,
    this.onUploadAttachments,
    this.onLinkGoogle,
    this.onLinkApple,
    this.vehicleCount = 1,
    this.onSelectVehicle,
    this.onAddVehicle,
    this.onManageVehicles,
    this.vehicles = const [],
    this.onOpenSettings,
    super.key,
  });
  final String title;
  final DriverMotorProfile? profile;
  final VoidCallback? onEditProfile;
  final VoidCallback? onSignOut;
  final VoidCallback? onBackupVehicles;
  final VoidCallback? onRestoreVehicles;
  final VoidCallback? onUploadAttachments;
  final VoidCallback? onLinkGoogle;
  final VoidCallback? onLinkApple;
  final int vehicleCount;
  final ValueChanged<DriverMotorProfile>? onSelectVehicle;
  final VoidCallback? onAddVehicle;
  final VoidCallback? onManageVehicles;
  final List<DriverMotorProfile> vehicles;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final screenWidth = MediaQuery.sizeOf(context).width;
      final width = constraints.hasBoundedWidth
          ? constraints.maxWidth
          : screenWidth;
      // Ambang layar mengikuti desain lama. Pengecekan lebar efektif
      // mencegah header meluber saat ruang menyusut (mis. ada sidebar).
      return _buildBar(context, compact: screenWidth < 560 || width < 520);
    },
  );

  Widget _buildBar(BuildContext context, {required bool compact}) {
    final colors = RawatinColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: SizedBox(
        height: 64,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 16),
          child: Row(
            children: [
              if (compact) ...[
                const RawatinLogo(size: 28, showShadow: false),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'RAWATIN',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: AppType.eyebrow.copyWith(
                        color: colors.primary,
                        fontSize: 9.5,
                        letterSpacing: 1.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.cardTitle.copyWith(
                        color: colors.ink,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Pengaturan motor',
                onPressed: onOpenSettings,
                icon: Icon(AppIcons.settings, color: colors.inkSoft),
              ),
              if (profile != null) ...[
                PopupMenuButton<String>(
                  tooltip: 'Pilih kendaraan',
                  onSelected: (value) {
                    if (value == '__add__') {
                      onAddVehicle?.call();
                    } else if (value == '__manage__') {
                      onManageVehicles?.call();
                    } else if (value == profile!.id) {
                      return;
                    } else {
                      onSelectVehicle?.call(
                        vehicles.firstWhere((item) => item.id == value),
                      );
                    }
                  },
                  itemBuilder: (context) => [
                    for (final vehicle in vehicles)
                      PopupMenuItem(
                        value: vehicle.id,
                        child: Text('${vehicle.brand} ${vehicle.model}'),
                      ),
                    if (onManageVehicles != null)
                      const PopupMenuItem(
                        value: '__manage__',
                        child: Text('Kelola kendaraan'),
                      ),
                    if (onAddVehicle != null)
                      const PopupMenuItem(
                        value: '__add__',
                        child: Text('Tambah kendaraan'),
                      ),
                  ],
                  child: compact
                      ? Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(
                            AppIcons.vehicle,
                            size: 22,
                            color: colors.inkSoft,
                          ),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 130),
                              child: Text(
                                '${profile!.brand} ${profile!.model}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colors.ink,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Icon(AppIcons.chevronDown, color: colors.muted),
                          ],
                        ),
                ),
                if (!compact) ...[
                  const SizedBox(width: AppSpacing.sm),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 120),
                    child: Text(
                      profile!.driverName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.muted, fontSize: 13),
                    ),
                  ),
                ],
                RawatinAccountMenu(
                  profile: profile!,
                  onEditProfile: onEditProfile,
                  onSignOut: onSignOut,
                  onBackupVehicles: onBackupVehicles,
                  onRestoreVehicles: onRestoreVehicles,
                  onUploadAttachments: onUploadAttachments,
                  onLinkGoogle: onLinkGoogle,
                  onLinkApple: onLinkApple,
                ),
              ] else
                RawatinAccountMenu(
                  profile: null,
                  onEditProfile: onEditProfile,
                  onSignOut: onSignOut,
                  onBackupVehicles: onBackupVehicles,
                  onRestoreVehicles: onRestoreVehicles,
                  onUploadAttachments: onUploadAttachments,
                  onLinkGoogle: onLinkGoogle,
                  onLinkApple: onLinkApple,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class RawatinAccountMenu extends StatelessWidget {
  const RawatinAccountMenu({
    required this.profile,
    this.onEditProfile,
    this.onSignOut,
    this.onBackupVehicles,
    this.onRestoreVehicles,
    this.onUploadAttachments,
    this.onLinkGoogle,
    this.onLinkApple,
    super.key,
  });

  final DriverMotorProfile? profile;
  final VoidCallback? onEditProfile;
  final VoidCallback? onSignOut;
  final VoidCallback? onBackupVehicles;
  final VoidCallback? onRestoreVehicles;
  final VoidCallback? onUploadAttachments;
  final VoidCallback? onLinkGoogle;
  final VoidCallback? onLinkApple;

  @override
  Widget build(BuildContext context) {
    final colors = RawatinColors.of(context);
    return PopupMenuButton<String>(
      tooltip: 'Menu akun',
      icon: CircleAvatar(
        radius: 18,
        backgroundColor: colors.primarySoft,
        foregroundColor: colors.primaryDark,
        child: Text(
          profile?.driverName.isNotEmpty == true
              ? profile!.driverName[0].toUpperCase()
              : 'U',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      onSelected: (value) {
        if (value == 'edit') onEditProfile?.call();
        if (value == 'signout') onSignOut?.call();
        if (value == 'backup') onBackupVehicles?.call();
        if (value == 'restore') onRestoreVehicles?.call();
        if (value == 'attachments') onUploadAttachments?.call();
        if (value == 'link_google') onLinkGoogle?.call();
        if (value == 'link_apple') onLinkApple?.call();
      },
      itemBuilder: (context) => [
        if (onEditProfile != null)
          const PopupMenuItem(value: 'edit', child: Text('Edit profil')),
        if (onBackupVehicles != null)
          const PopupMenuItem(
            value: 'backup',
            child: Text('Cadangkan ke cloud'),
          ),
        if (onRestoreVehicles != null)
          const PopupMenuItem(
            value: 'restore',
            child: Text('Pulihkan dari cloud'),
          ),
        if (onUploadAttachments != null)
          const PopupMenuItem(
            value: 'attachments',
            child: Text('Unggah foto & nota ke cloud'),
          ),
        if (onLinkGoogle != null)
          const PopupMenuItem(
            value: 'link_google',
            child: Text('Hubungkan Google ke akun ini'),
          ),
        if (onLinkApple != null)
          const PopupMenuItem(
            value: 'link_apple',
            child: Text('Hubungkan Apple ke akun ini'),
          ),
        if (onSignOut != null)
          const PopupMenuItem(value: 'signout', child: Text('Keluar')),
      ],
    );
  }
}
