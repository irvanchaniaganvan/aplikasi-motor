import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/services/cloud_auth_service.dart';

const rawatinPrivacyPolicyUrl = 'TODO_PRIVACY_POLICY_URL';
const rawatinTermsUrl = 'TODO_TERMS_URL';

abstract final class _AccountPalette {
  static const charcoal = Color(0xFF101114);
  static const panel = Color(0xFF1B1D22);
  static const panelSoft = Color(0xFF24262B);
  static const orange = Color(0xFFFF5A1F);
  static const amber = Color(0xFFFFC83D);
  static const ivory = Color(0xFFF7F6F1);
  static const gray = Color(0xFFB7B8BC);
  static const lightGray = Color(0xFF9CA3AF);
  static const white = Color(0xFFFFFFFF);
  static const danger = Color(0xFFFF7770);
  static const divider = Color(0xFF34363B);
}

class AccountProfilePage extends StatefulWidget {
  const AccountProfilePage({
    required this.email,
    this.googleConnected = false,
    this.appleConnected = false,
    this.googleEmail,
    this.appleEmail,
    this.displayName,
    this.emailVerified = false,
    this.supportsGoogle = true,
    this.supportsApple = true,
    this.passwordSignInAvailable = true,
    this.signInMethodCount = 1,
    this.onLinkGoogle = _unavailableAction,
    this.onLinkApple = _unavailableAction,
    this.onUnlinkGoogle = _unavailableAction,
    this.onUnlinkApple = _unavailableAction,
    this.onSaveDisplayName = _unavailableNameAction,
    this.onChangePassword = _unavailableNameAction,
    this.onSignOut = _unavailableAction,
    this.onReauthenticate = _unavailableNameAction,
    this.onOpenPrivacyPolicy,
    this.onOpenTerms,
    this.accountDeletionAvailable = false,
    this.onDeleteAccount,
    super.key,
  });

  final String email;
  final String? displayName;
  final bool emailVerified;
  final bool googleConnected;
  final bool appleConnected;
  final String? googleEmail;
  final String? appleEmail;
  final bool supportsGoogle;
  final bool supportsApple;
  final bool passwordSignInAvailable;
  final int signInMethodCount;
  final Future<bool> Function() onLinkGoogle;
  final Future<bool> Function() onLinkApple;
  final Future<bool> Function() onUnlinkGoogle;
  final Future<bool> Function() onUnlinkApple;
  final Future<bool> Function(String name) onSaveDisplayName;
  final Future<bool> Function(String password) onChangePassword;
  final Future<bool> Function() onSignOut;
  final Future<bool> Function(String password) onReauthenticate;
  final VoidCallback? onOpenPrivacyPolicy;
  final VoidCallback? onOpenTerms;
  final bool accountDeletionAvailable;
  final Future<bool> Function()? onDeleteAccount;

  @override
  State<AccountProfilePage> createState() => _AccountProfilePageState();
}

Future<bool> _unavailableAction() async => false;
Future<bool> _unavailableNameAction(String _) async => false;

class _AccountProfilePageState extends State<AccountProfilePage> {
  late bool _googleConnected = widget.googleConnected;
  late bool _appleConnected = widget.appleConnected;
  late String? _displayName = widget.displayName;
  bool _busy = false;

  Future<void> _runAction(Future<bool> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final succeeded = await action();
      if (!mounted) return;
      if (!succeeded) return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _link(CloudIdentityProvider provider) async {
    final callback = provider == CloudIdentityProvider.google
        ? widget.onLinkGoogle
        : widget.onLinkApple;
    var linked = false;
    await _runAction(() async {
      linked = await callback();
      return linked;
    });
    if (!mounted || !linked) return;
    setState(() {
      if (provider == CloudIdentityProvider.google) {
        _googleConnected = true;
      } else {
        _appleConnected = true;
      }
    });
  }

  Future<void> _unlink(CloudIdentityProvider provider) async {
    final providerName = provider == CloudIdentityProvider.google
        ? 'Google'
        : 'Apple';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Putuskan $providerName?'),
        content: Text(
          'Kamu tidak bisa lagi masuk dengan $providerName. Akun Rawatin dan data kendaraan tidak dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Putuskan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final unlink = provider == CloudIdentityProvider.google
        ? widget.onUnlinkGoogle
        : widget.onUnlinkApple;
    var unlinked = false;
    await _runAction(() async {
      unlinked = await unlink();
      return unlinked;
    });
    if (!mounted || !unlinked) return;
    setState(() {
      if (provider == CloudIdentityProvider.google) {
        _googleConnected = false;
      } else {
        _appleConnected = false;
      }
    });
  }

  Future<void> _editName() async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _NameDialog(initialName: _displayName ?? ''),
    );
    if (name == null || !mounted) return;
    var saved = false;
    await _runAction(() async {
      saved = await widget.onSaveDisplayName(name);
      return saved;
    });
    if (mounted && saved) setState(() => _displayName = name);
  }

  Future<void> _changePassword() async {
    final password = await showDialog<String>(
      context: context,
      builder: (context) => const _PasswordDialog(
        title: 'Ubah kata sandi',
        confirmLabel: 'Simpan',
      ),
    );
    if (password == null || !mounted) return;
    await _runAction(() => widget.onChangePassword(password));
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text(
          'Data lokal tetap tersimpan di perangkat ini. Kamu bisa masuk kembali nanti.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _runAction(widget.onSignOut);
    }
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) =>
          _DeleteAccountDialog(onReauthenticate: widget.onReauthenticate),
    );
    if (confirmed == true && mounted) {
      if (!widget.accountDeletionAvailable || widget.onDeleteAccount == null) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Penghapusan belum tersedia'),
            content: const Text(
              'Layanan backend penghapusan akun belum tersedia. Akun dan data kamu tidak dihapus.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Mengerti'),
              ),
            ],
          ),
        );
      } else {
        await _runAction(widget.onDeleteAccount!);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _displayName?.trim().isNotEmpty == true
        ? _displayName!.trim()
        : 'Nama belum diatur';
    final initials = name == 'Nama belum diatur'
        ? (widget.email.isNotEmpty ? widget.email[0].toUpperCase() : 'R')
        : name.characters.first.toUpperCase();
    return Scaffold(
      backgroundColor: _AccountPalette.charcoal,
      appBar: AppBar(
        toolbarHeight: 60,
        backgroundColor: _AccountPalette.charcoal,
        foregroundColor: _AccountPalette.white,
        iconTheme: const IconThemeData(color: _AccountPalette.white),
        title: const Text(
          'Profil & akun',
          style: TextStyle(
            color: _AccountPalette.white,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.screen,
                  AppSpacing.screen,
                  40,
                ),
                children: [
                  _buildHeroIdentity(name: name, initials: initials),
                  const SizedBox(height: AppSpacing.xl),
                  _sectionHeading(context, 'Cara masuk'),
                  _darkSectionCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _MethodRow(
                          icon: const Icon(Icons.mail_outline_rounded),
                          title: 'Email dan kata sandi',
                          detail: widget.email,
                          connected: widget.passwordSignInAvailable,
                          statusLabel: widget.passwordSignInAvailable
                              ? 'Aktif'
                              : 'Tidak aktif',
                          stackTrailing: true,
                          trailing: OutlinedButton.icon(
                            onPressed: _busy || !widget.passwordSignInAvailable
                                ? null
                                : _changePassword,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _AccountPalette.orange,
                              minimumSize: const Size(48, 44),
                              side: const BorderSide(color: Color(0xFFFFC5AE)),
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(
                              Icons.lock_reset_rounded,
                              size: 16,
                            ),
                            label: const Text('Ubah kata sandi'),
                          ),
                        ),
                        Divider(height: 1, color: _AccountPalette.divider),
                        if (widget.supportsGoogle) ...[
                          _MethodRow(
                            icon: const _GoogleMark(),
                            title: 'Google',
                            detail: _googleConnected
                                ? widget.googleEmail ?? 'Email Google'
                                : 'Belum terhubung',
                            connected: _googleConnected,
                            stackTrailing: true,
                            busy: _busy,
                            canUnlink: _canUnlink(_googleConnected),
                            lastMethodHint: _lastMethodHint(_googleConnected),
                            onConnect: () =>
                                _link(CloudIdentityProvider.google),
                            onUnlink: () =>
                                _unlink(CloudIdentityProvider.google),
                          ),
                        ] else ...[
                          const _UnavailableRow(name: 'Google'),
                        ],
                        Divider(height: 1, color: _AccountPalette.divider),
                        if (widget.supportsApple) ...[
                          _MethodRow(
                            icon: const Icon(Icons.apple_rounded, size: 25),
                            title: 'Apple',
                            detail: _appleConnected
                                ? widget.appleEmail ?? 'Email Apple'
                                : 'Belum terhubung',
                            connected: _appleConnected,
                            stackTrailing: true,
                            busy: _busy,
                            canUnlink: _canUnlink(_appleConnected),
                            lastMethodHint: _lastMethodHint(_appleConnected),
                            onConnect: () => _link(CloudIdentityProvider.apple),
                            onUnlink: () =>
                                _unlink(CloudIdentityProvider.apple),
                          ),
                        ] else ...[
                          const _UnavailableRow(name: 'Apple'),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Tambahkan cara masuk lain supaya kamu tetap bisa masuk kalau lupa kata sandi.',
                    style: const TextStyle(
                      color: _AccountPalette.gray,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Data motor dan riwayat servis tersimpan di akun ini dan otomatis sinkron saat kamu masuk dari perangkat lain.',
                    style: TextStyle(
                      color: _AccountPalette.gray,
                      fontSize: 15.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  _sectionHeading(context, 'Akun'),
                  _darkSectionCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _AccountActionRow(
                          icon: Icons.logout_rounded,
                          title: 'Keluar',
                          subtitle: 'Akhiri sesi di perangkat ini',
                          onTap: _busy ? null : _signOut,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  _sectionHeading(context, 'Zona berbahaya'),
                  _darkSectionCard(
                    borderColor: const Color(0xFF673B39),
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpacing.sm,
                          children: [
                            const Icon(
                              AppIcons.delete,
                              color: _AccountPalette.danger,
                              size: 20,
                            ),
                            Text(
                              'Hapus akun',
                              style: AppType.cardTitle.copyWith(
                                color: _AccountPalette.danger,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Penghapusan permanen seharusnya menghapus akun dan data terkait. Fitur ini belum tersedia karena backend penghapusan aman belum disiapkan.',
                          style: TextStyle(
                            color: _AccountPalette.gray,
                            fontSize: 15.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _deleteAccount,
                            icon: const Icon(AppIcons.delete),
                            label: const Text('Hapus akun'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _AccountPalette.danger,
                              minimumSize: const Size.fromHeight(52),
                              side: const BorderSide(color: Color(0x99FF7770)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                        if (!widget.accountDeletionAvailable) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            'Belum tersedia — akun dan data kamu tidak akan dihapus.',
                            style: const TextStyle(color: _AccountPalette.gray),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  _sectionHeading(context, 'Privasi'),
                  _darkSectionCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _LinkRow(
                          label: 'Kebijakan Privasi',
                          onPressed: rawatinPrivacyPolicyUrl.startsWith('TODO_')
                              ? null
                              : widget.onOpenPrivacyPolicy ??
                                    () => _openExternalUrl(
                                      rawatinPrivacyPolicyUrl,
                                    ),
                          disabledHint:
                              rawatinPrivacyPolicyUrl.startsWith('TODO_')
                              ? 'Tautan belum dikonfigurasi'
                              : null,
                        ),
                        Divider(height: 1, color: _AccountPalette.divider),
                        _LinkRow(
                          label: 'Ketentuan Layanan',
                          onPressed: rawatinTermsUrl.startsWith('TODO_')
                              ? null
                              : widget.onOpenTerms ??
                                    () => _openExternalUrl(rawatinTermsUrl),
                          disabledHint: rawatinTermsUrl.startsWith('TODO_')
                              ? 'Tautan belum dikonfigurasi'
                              : null,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxxl),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _canUnlink(bool connected) => connected && widget.signInMethodCount > 1;

  Widget _buildHeroIdentity({required String name, required String initials}) {
    final compact = MediaQuery.sizeOf(context).width < 360;
    final avatarSize = compact ? 96.0 : 112.0;
    final avatarInset = compact ? 4.0 : 2.0;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_AccountPalette.panelSoft, _AccountPalette.charcoal],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        compact ? 12 : 20,
        24,
        compact ? 12 : 20,
        28,
      ),
      child: Column(
        children: [
          SizedBox(
            width: avatarSize,
            height: avatarSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: avatarSize - 4,
                  height: avatarSize - 4,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFF934F), _AccountPalette.orange],
                    ),
                    border: Border.all(color: _AccountPalette.ivory, width: 3),
                  ),
                  child: Center(
                    child: Text(
                      initials,
                      style: const TextStyle(
                        color: _AccountPalette.white,
                        fontSize: 42,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: avatarInset,
                  bottom: avatarInset,
                  child: Semantics(
                    label: 'Informasi foto profil',
                    button: true,
                    child: Material(
                      color: _AccountPalette.panel,
                      shape: const CircleBorder(
                        side: BorderSide(
                          color: _AccountPalette.ivory,
                          width: 2,
                        ),
                      ),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _showAvatarInfo,
                        child: const SizedBox(
                          width: 34,
                          height: 34,
                          child: Icon(
                            Icons.photo_camera_outlined,
                            color: _AccountPalette.white,
                            size: 17,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Halo, $name',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _AccountPalette.white,
              fontSize: compact ? 22 : 25,
              height: 1.15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          SelectableText(
            widget.email,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFD0D0D2), fontSize: 14),
          ),
          const SizedBox(height: AppSpacing.sm),
          Semantics(
            label: widget.emailVerified
                ? 'Email terverifikasi'
                : 'Email belum terverifikasi',
            child: _ProfileStatusPill(verified: widget.emailVerified),
          ),
          const SizedBox(height: AppSpacing.md),
          TextButton.icon(
            onPressed: _busy ? null : _editName,
            style: TextButton.styleFrom(
              foregroundColor: _AccountPalette.orange,
              backgroundColor: const Color(0x1AFF5A1F),
              minimumSize: const Size(44, 40),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              shape: const StadiumBorder(),
            ),
            icon: const Icon(AppIcons.edit, size: 16),
            label: const Text('Ubah nama'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAvatarInfo() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Foto profil'),
      content: const Text(
        'Avatar foto belum dapat diubah. Untuk saat ini, Rawatin menampilkan inisial dari nama akun kamu.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Mengerti'),
        ),
      ],
    ),
  );

  String? _lastMethodHint(bool connected) =>
      connected && widget.signInMethodCount <= 1
      ? 'Tambahkan cara masuk lain sebelum memutuskan cara masuk terakhir.'
      : null;

  Widget _sectionHeading(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Row(
      children: [
        Container(
          width: 3,
          height: 14,
          decoration: BoxDecoration(
            color: _AccountPalette.orange,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          title.toUpperCase(),
          style: AppType.eyebrow.copyWith(
            color: _AccountPalette.white,
            fontSize: 12,
            letterSpacing: 1.1,
          ),
        ),
      ],
    ),
  );

  Widget _darkSectionCard({
    required Widget child,
    EdgeInsetsGeometry? padding,
    Color borderColor = _AccountPalette.divider,
  }) => DecoratedBox(
    decoration: BoxDecoration(
      color: _AccountPalette.panel,
      border: Border.all(color: borderColor),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(
      padding: padding ?? const EdgeInsets.all(AppSpacing.lg),
      child: child,
    ),
  );
}

Future<void> _openExternalUrl(String value) async {
  final uri = Uri.parse(value);
  if (await canLaunchUrl(uri)) await launchUrl(uri);
}

class _MethodRow extends StatelessWidget {
  const _MethodRow({
    required this.icon,
    required this.title,
    required this.detail,
    this.connected = false,
    this.statusLabel,
    this.busy = false,
    this.canUnlink = false,
    this.lastMethodHint,
    this.stackTrailing = false,
    this.onConnect,
    this.onUnlink,
    this.trailing,
  });

  final Widget icon;
  final String title;
  final String detail;
  final bool connected;
  final String? statusLabel;
  final bool busy;
  final bool canUnlink;
  final String? lastMethodHint;
  final bool stackTrailing;
  final VoidCallback? onConnect;
  final VoidCallback? onUnlink;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final Widget action =
        trailing ??
        (connected
            ? OutlinedButton(
                onPressed: busy || !canUnlink ? null : onUnlink,
                key: ValueKey('disconnect-$title'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _AccountPalette.orange,
                  side: const BorderSide(color: Color(0x66FF5A1F)),
                  minimumSize: const Size(48, 48),
                ),
                child: const Text('Putuskan'),
              )
            : OutlinedButton(
                onPressed: busy ? null : onConnect,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _AccountPalette.orange,
                  side: const BorderSide(color: Color(0x66FF5A1F)),
                  minimumSize: const Size(116, 48),
                ),
                key: ValueKey('connect-$title'),
                child: busy
                    ? SizedBox(
                        key: ValueKey('loading-$title'),
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Hubungkan'),
              ));
    return Semantics(
      container: true,
      label: '$title. ${connected ? 'Terhubung' : detail}',
      liveRegion: connected,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: SizedBox(
                    width: 32,
                    height: 32,
                    child: Center(
                      child: IconTheme(
                        data: const IconThemeData(color: _AccountPalette.white),
                        child: icon,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.cardTitle.copyWith(
                                    color: _AccountPalette.white,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.xxs),
                                _ConnectionStatus(
                                  connected: connected,
                                  label: statusLabel,
                                ),
                                if (connected && detail.isNotEmpty)
                                  Text(
                                    detail,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: _AccountPalette.gray,
                                      fontSize: 14.5,
                                      height: 1.3,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (!stackTrailing) ...[
                            const SizedBox(width: AppSpacing.sm),
                            action,
                          ],
                        ],
                      ),
                      if (stackTrailing)
                        Align(alignment: Alignment.centerRight, child: action),
                    ],
                  ),
                ),
              ],
            ),
            if (connected && lastMethodHint != null)
              Padding(
                padding: const EdgeInsets.only(left: 44, top: AppSpacing.xs),
                child: Text(
                  lastMethodHint!,
                  style: const TextStyle(color: _AccountPalette.gray),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _UnavailableRow extends StatelessWidget {
  const _UnavailableRow({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$name tersedia di perangkat Android dan iOS',
      child: ListTile(
        minVerticalPadding: AppSpacing.md,
        leading: SizedBox(
          width: 32,
          height: 32,
          child: Icon(
            name == 'Google' ? Icons.g_mobiledata_rounded : Icons.apple_rounded,
            color: _AccountPalette.lightGray,
          ),
        ),
        title: Text(
          name,
          style: AppType.cardTitle.copyWith(color: _AccountPalette.white),
        ),
        subtitle: const Text(
          'Tersedia di perangkat Android & iOS',
          style: TextStyle(color: _AccountPalette.gray),
        ),
      ),
    );
  }
}

class _ConnectionStatus extends StatelessWidget {
  const _ConnectionStatus({required this.connected, this.label});

  final bool connected;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final color = connected ? const Color(0xFF61D69B) : _AccountPalette.gray;
    final background = connected
        ? const Color(0x1A61D69B)
        : const Color(0xFF303238);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          Icon(
            connected ? AppIcons.check : Icons.remove_rounded,
            size: 14,
            color: color,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(
              label ?? (connected ? 'Terhubung' : 'Belum terhubung'),
              softWrap: true,
              style: TextStyle(
                color: color,
                fontSize: 12,
                height: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileStatusPill extends StatelessWidget {
  const _ProfileStatusPill({required this.verified});

  final bool verified;

  @override
  Widget build(BuildContext context) {
    final color = verified ? const Color(0xFF61D69B) : _AccountPalette.amber;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: verified ? const Color(0x1A61D69B) : const Color(0x22FFC83D),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: .35)),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(
            verified ? Icons.check_circle_rounded : Icons.info_outline_rounded,
            size: 15,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            verified ? 'Email terverifikasi' : 'Email belum terverifikasi',
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountActionRow extends StatelessWidget {
  const _AccountActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const foreground = _AccountPalette.white;
    return Semantics(
      button: true,
      label: '$title. $subtitle',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Icon(icon, color: foreground, size: 21),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: foreground,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: _AccountPalette.gray,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: _AccountPalette.lightGray,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 24,
    height: 24,
    child: CustomPaint(painter: _GoogleGMarkPainter()),
  );
}

class _GoogleGMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = size.shortestSide * .38;
    final stroke = size.shortestSide * .19;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    const start = -2.55;
    for (final segment in <(double, double, Color)>[
      (start, 1.12, const Color(0xFF4285F4)),
      (start + 1.12, 1.08, const Color(0xFF34A853)),
      (start + 2.20, 1.05, const Color(0xFFFBBC05)),
      (start + 3.25, 1.04, const Color(0xFFEA4335)),
    ]) {
      paint.color = segment.$3;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        segment.$1,
        segment.$2,
        false,
        paint,
      );
    }
    paint
      ..style = PaintingStyle.fill
      ..color = const Color(0xFF4285F4);
    canvas.drawRect(
      Rect.fromLTWH(
        center.dx + radius * .05,
        center.dy - stroke * .42,
        radius * .95,
        stroke * .84,
      ),
      paint,
    );
    canvas.drawRect(
      Rect.fromLTWH(
        center.dx + radius * .62,
        center.dy - stroke * .42,
        radius * .55,
        stroke * .84,
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.label, this.onPressed, this.disabledHint});
  final String label;
  final VoidCallback? onPressed;
  final String? disabledHint;

  @override
  Widget build(BuildContext context) => ListTile(
    minVerticalPadding: AppSpacing.sm,
    title: Text(
      label,
      style: const TextStyle(
        color: _AccountPalette.white,
        fontWeight: FontWeight.w600,
      ),
    ),
    subtitle: disabledHint == null
        ? null
        : Text(
            disabledHint!,
            style: const TextStyle(color: _AccountPalette.gray),
          ),
    trailing: const Icon(
      Icons.open_in_new_rounded,
      size: 18,
      color: _AccountPalette.lightGray,
    ),
    onTap: onPressed,
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initialName});
  final String initialName;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nama tampilan'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: 40,
      textCapitalization: TextCapitalization.words,
      decoration: InputDecoration(
        labelText: 'Nama',
        errorText: _error,
        counterText: '',
      ),
      onChanged: (_) => setState(() => _error = null),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () {
          final value = _controller.text.trim();
          if (value.isEmpty) {
            setState(() => _error = 'Isi nama tampilan kamu.');
          } else if (value.characters.length > 40) {
            setState(() => _error = 'Nama maksimal 40 karakter.');
          } else {
            Navigator.pop(context, value);
          }
        },
        child: const Text('Simpan'),
      ),
    ],
  );
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.title, required this.confirmLabel});
  final String title;
  final String confirmLabel;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      obscureText: true,
      decoration: InputDecoration(
        labelText: 'Kata sandi baru',
        errorText: _error,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () {
          if (_controller.text.length < 6) {
            setState(() => _error = 'Gunakan minimal 6 karakter.');
          } else {
            Navigator.pop(context, _controller.text);
          }
        },
        child: Text(widget.confirmLabel),
      ),
    ],
  );
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.onReauthenticate});
  final Future<bool> Function(String password) onReauthenticate;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _reauthenticating = false;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Hapus akun Rawatin?'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tindakan ini menghapus profil, motor, riwayat servis, perjalanan, data lokal, dan data cloud secara permanen.',
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Kata sandi untuk masuk ulang',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _confirmation,
            decoration: const InputDecoration(
              labelText: 'Ketik HAPUS untuk mengonfirmasi',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed:
            !_reauthenticating &&
                _confirmation.text == 'HAPUS' &&
                _password.text.isNotEmpty
            ? () async {
                setState(() => _reauthenticating = true);
                try {
                  final valid = await widget.onReauthenticate(_password.text);
                  if (context.mounted) Navigator.pop(context, valid);
                } finally {
                  if (mounted) setState(() => _reauthenticating = false);
                }
              }
            : null,
        child: _reauthenticating
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Hapus akun'),
      ),
    ],
  );
}
