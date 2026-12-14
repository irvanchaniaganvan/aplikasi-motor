import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/rawatin_logo.dart';
import '../../data/services/cloud_auth_service.dart';

enum LocalAccountMode { signIn, create }

class LocalAccountPage extends StatefulWidget {
  const LocalAccountPage({
    required this.onSubmit,
    this.initialMode = LocalAccountMode.signIn,
    this.initialEmail,
    this.cloudAuthEnabled = false,
    this.onOAuthSignIn,
    this.supportsGoogleOAuth = true,
    this.supportsAppleOAuth = true,
    this.onRequestPasswordReset,
    this.onCompletePasswordReset,
    super.key,
  });

  final Future<String?> Function(
    LocalAccountMode mode,
    String email,
    String password,
  )
  onSubmit;
  final LocalAccountMode initialMode;
  final String? initialEmail;
  final bool cloudAuthEnabled;
  final Future<String?> Function(CloudIdentityProvider provider)? onOAuthSignIn;
  final bool supportsGoogleOAuth;
  final bool supportsAppleOAuth;
  final Future<String?> Function(String email)? onRequestPasswordReset;
  final Future<String?> Function(
    String email,
    String recoveryLink,
    String newPassword,
  )?
  onCompletePasswordReset;

  @override
  State<LocalAccountPage> createState() => _LocalAccountPageState();
}

class _LocalAccountPageState extends State<LocalAccountPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _resetEmail = TextEditingController();
  final _recoveryLink = TextEditingController();
  final _newPassword = TextEditingController();
  late LocalAccountMode _mode;
  bool _busy = false;
  bool _passwordVisible = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    if (widget.initialEmail != null) _email.text = widget.initialEmail!;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _resetEmail.dispose();
    _recoveryLink.dispose();
    _newPassword.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final error = await widget.onSubmit(
        _mode,
        _email.text.trim(),
        _password.text,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Terjadi kesalahan. Coba lagi.';
      });
    }
  }

  Future<void> _submitOAuth(CloudIdentityProvider provider) async {
    final callback = widget.onOAuthSignIn;
    if (callback == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final error = await callback(provider);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Tidak dapat memulai login. Coba lagi.';
      });
    }
  }

  Future<void> _showPasswordReset() async {
    if (!widget.cloudAuthEnabled ||
        widget.onRequestPasswordReset == null ||
        widget.onCompletePasswordReset == null) {
      return;
    }
    _resetEmail.text = _email.text.trim();
    _recoveryLink.clear();
    _newPassword.clear();
    var sending = false;
    var recoveryRequested = false;
    String? error;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Atur ulang kata sandi'),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    recoveryRequested
                        ? 'Jangan buka tautannya dulu. Di email, klik kanan tombol reset lalu pilih Salin tautan. Tempel tautan itu di sini bersama kata sandi baru.'
                        : 'Kami akan mengirim tautan reset ke email akun Supabase kamu.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _resetEmail,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email akun'),
                  ),
                  if (recoveryRequested) ...[
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('recovery-link-input'),
                      controller: _recoveryLink,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Tautan reset dari email atau browser',
                        hintText: 'Tempel URL lengkap di sini',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('recovery-new-password-input'),
                      controller: _newPassword,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Kata sandi baru',
                        helperText: 'Minimal 6 karakter.',
                      ),
                    ),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: sending
                  ? null
                  : () async {
                      final email = _resetEmail.text.trim();
                      if (!email.contains('@')) {
                        setDialogState(
                          () => error = 'Masukkan email yang valid.',
                        );
                        return;
                      }
                      if (recoveryRequested &&
                          (_recoveryLink.text.trim().isEmpty ||
                              _newPassword.text.length < 6)) {
                        setDialogState(
                          () => error = 'Tempel tautan reset dari browser dan masukkan kata sandi baru minimal 6 karakter.',
                        );
                        return;
                      }
                      setDialogState(() {
                        sending = true;
                        error = null;
                      });
                      final result = recoveryRequested
                          ? await widget.onCompletePasswordReset!(
                              email,
                              _recoveryLink.text,
                              _newPassword.text,
                            )
                          : await widget.onRequestPasswordReset!(email);
                      if (!dialogContext.mounted) return;
                      if (result != null) {
                        setDialogState(() {
                          sending = false;
                          error = result;
                        });
                        return;
                      }
                      if (recoveryRequested) {
                        Navigator.pop(dialogContext);
                        if (!mounted) return;
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Kata sandi berhasil diubah. Silakan masuk dengan kata sandi baru.',
                            ),
                          ),
                        );
                      } else {
                        setDialogState(() {
                          sending = false;
                          recoveryRequested = true;
                        });
                      }
                    },
              child: Text(
                sending
                    ? 'Memproses…'
                    : recoveryRequested
                    ? 'Simpan kata sandi baru'
                    : 'Kirim tautan',
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCreating = _mode == LocalAccountMode.create;
    final colors = RawatinColors.of(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth < 380
                ? AppSpacing.md
                : AppSpacing.xxl;
            final verticalPadding = constraints.maxHeight < 560
                ? AppSpacing.md
                : AppSpacing.xxl;
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: verticalPadding,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - verticalPadding * 2)
                      .clamp(0, double.infinity),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const RawatinLogo(size: 48),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'RAWATIN',
                                      style: AppType.eyebrow.copyWith(
                                        color: colors.primaryDark,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Kamu yang gas, Rawatin yang ingat.',
                                      style: TextStyle(
                                        color: colors.muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xxl),
                          Text(
                            isCreating
                                ? 'Buat akun baru.'
                                : 'Selamat datang kembali.',
                            style: AppType.km.copyWith(
                              color: colors.ink,
                              fontSize: 34,
                              height: 1.02,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            isCreating
                                ? widget.cloudAuthEnabled
                                      ? 'Buat akun Rawatin untuk masuk dari perangkat lain.'
                                      : 'Akun demo lokal untuk menyimpan profil dan jadwal perawatan motormu.'
                                : widget.cloudAuthEnabled
                                ? 'Masuk dengan akun Rawatin kamu.'
                                : 'Masuk dengan akun yang sudah terdaftar di perangkat ini.',
                            style: TextStyle(
                              color: colors.muted,
                              height: 1.45,
                              fontSize: 13.5,
                            ),
                          ),
                          if (isCreating) ...[
                            const SizedBox(height: AppSpacing.sm),
                            _Note(
                              icon: AppIcons.infoOutline,
                              text: widget.cloudAuthEnabled
                                  ? 'Kamu bisa masuk di perangkat lain dengan akun ini. Konfirmasi email mungkin diperlukan.'
                                  : 'Satu akun lokal didukung per perangkat. Jika pernah mendaftar di sini, pilih Masuk.',
                            ),
                          ],
                          const SizedBox(height: AppSpacing.xl),
                          Container(
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(AppRadii.xl),
                              border: Border.all(color: colors.line),
                              boxShadow: [
                                BoxShadow(
                                  color: colors.shadow,
                                  blurRadius: 24,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Container(
                                  height: 5,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [colors.primary, colors.accent],
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(AppSpacing.xxl),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      SegmentedButton<LocalAccountMode>(
                                        showSelectedIcon: false,
                                        style: ButtonStyle(
                                          backgroundColor:
                                              WidgetStateProperty.resolveWith(
                                                (states) =>
                                                    states.contains(
                                                      WidgetState.selected,
                                                    )
                                                    ? colors.accent
                                                    : colors.surface,
                                              ),
                                          foregroundColor:
                                              WidgetStateProperty.resolveWith(
                                                (states) =>
                                                    states.contains(
                                                      WidgetState.selected,
                                                    )
                                                    ? colors.onAccent
                                                    : colors.inkSoft,
                                              ),
                                          side: WidgetStatePropertyAll(
                                            BorderSide(color: colors.line),
                                          ),
                                          textStyle:
                                              const WidgetStatePropertyAll(
                                                AppType.button,
                                              ),
                                        ),
                                        segments: const [
                                          ButtonSegment(
                                            value: LocalAccountMode.signIn,
                                            label: Text('Masuk'),
                                          ),
                                          ButtonSegment(
                                            value: LocalAccountMode.create,
                                            label: Text('Buat akun'),
                                          ),
                                        ],
                                        selected: {_mode},
                                        onSelectionChanged: (selection) {
                                          setState(() {
                                            _mode = selection.first;
                                            _error = null;
                                          });
                                        },
                                      ),
                                      const SizedBox(height: AppSpacing.xl),
                                      TextFormField(
                                        controller: _email,
                                        keyboardType:
                                            TextInputType.emailAddress,
                                        decoration: InputDecoration(
                                          labelText: 'Email',
                                          prefixIcon: Icon(
                                            AppIcons.mail,
                                            color: colors.muted,
                                            size: 20,
                                          ),
                                        ),
                                        validator: (value) =>
                                            value == null ||
                                                !value.contains('@')
                                            ? 'Masukkan email yang valid.'
                                            : null,
                                      ),
                                      const SizedBox(height: AppSpacing.md),
                                      TextFormField(
                                        key: const ValueKey(
                                          'account-password-input',
                                        ),
                                        controller: _password,
                                        obscureText: !_passwordVisible,
                                        decoration: InputDecoration(
                                          labelText: 'Kata sandi',
                                          prefixIcon: Icon(
                                            AppIcons.lock,
                                            color: colors.muted,
                                            size: 20,
                                          ),
                                          suffixIcon: IconButton(
                                            key: const ValueKey(
                                              'toggle-account-password-visibility',
                                            ),
                                            tooltip: _passwordVisible
                                                ? 'Sembunyikan kata sandi'
                                                : 'Tampilkan kata sandi',
                                            onPressed: () => setState(
                                              () => _passwordVisible =
                                                  !_passwordVisible,
                                            ),
                                            icon: Icon(
                                              _passwordVisible
                                                  ? Icons.visibility_off_rounded
                                                  : AppIcons.visibility,
                                            ),
                                          ),
                                          helperText: isCreating
                                              ? widget.cloudAuthEnabled
                                                    ? 'Minimal 6 karakter.'
                                                    : 'Minimal 4 karakter.'
                                              : null,
                                        ),
                                        validator: (value) =>
                                            value == null ||
                                                value.trim().length <
                                                    (widget.cloudAuthEnabled
                                                        ? 6
                                                        : 4)
                                            ? widget.cloudAuthEnabled
                                                  ? 'Gunakan minimal 6 karakter.'
                                                  : 'Gunakan minimal 4 karakter untuk demo.'
                                            : null,
                                      ),
                                      if (_error != null) ...[
                                        const SizedBox(height: AppSpacing.md),
                                        Container(
                                          padding: const EdgeInsets.all(
                                            AppSpacing.md,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colors.dueSoft,
                                            borderRadius: BorderRadius.circular(
                                              AppRadii.md,
                                            ),
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Icon(
                                                AppIcons.warning,
                                                color: colors.due,
                                                size: 18,
                                              ),
                                              const SizedBox(
                                                width: AppSpacing.sm,
                                              ),
                                              Expanded(
                                                child: Text(
                                                  _error!,
                                                  style: TextStyle(
                                                    color: colors.due,
                                                    fontSize: 12,
                                                    height: 1.4,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: AppSpacing.xl),
                                      FilledButton(
                                        onPressed: _busy ? null : _submit,
                                        style: FilledButton.styleFrom(
                                          minimumSize: const Size.fromHeight(
                                            52,
                                          ),
                                        ),
                                        child: Text(
                                          _busy
                                              ? 'Memproses…'
                                              : isCreating
                                              ? 'Buat akun'
                                              : 'Masuk',
                                        ),
                                      ),
                                      if (widget.cloudAuthEnabled &&
                                          widget.onOAuthSignIn != null &&
                                          (widget.supportsGoogleOAuth ||
                                              widget.supportsAppleOAuth)) ...[
                                        const SizedBox(height: AppSpacing.md),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Divider(
                                                color: colors.line,
                                              ),
                                            ),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: AppSpacing.md,
                                                  ),
                                              child: Text(
                                                'atau lanjutkan dengan',
                                                style: TextStyle(
                                                  color: colors.muted,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              child: Divider(
                                                color: colors.line,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: AppSpacing.sm),
                                        if (widget.supportsGoogleOAuth)
                                          OutlinedButton.icon(
                                            onPressed: _busy
                                                ? null
                                                : () => _submitOAuth(
                                                    CloudIdentityProvider
                                                        .google,
                                                  ),
                                            icon: const _GoogleBrandMark(),
                                            label: const Text(
                                              'Lanjutkan dengan Google',
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              minimumSize:
                                                  const Size.fromHeight(48),
                                            ),
                                          ),
                                        if (widget.supportsAppleOAuth)
                                          const SizedBox(height: AppSpacing.sm),
                                        if (widget.supportsAppleOAuth)
                                          OutlinedButton.icon(
                                            onPressed: _busy
                                                ? null
                                                : () => _submitOAuth(
                                                    CloudIdentityProvider.apple,
                                                  ),
                                            icon: const Icon(
                                              Icons.apple_rounded,
                                            ),
                                            label: const Text(
                                              'Lanjutkan dengan Apple',
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              minimumSize:
                                                  const Size.fromHeight(48),
                                            ),
                                          ),
                                      ],
                                      if (widget.cloudAuthEnabled &&
                                          !isCreating) ...[
                                        const SizedBox(height: AppSpacing.sm),
                                        TextButton(
                                          onPressed: _busy
                                              ? null
                                              : _showPasswordReset,
                                          child: const Text('Lupa kata sandi?'),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                AppIcons.lock,
                                color: colors.muted,
                                size: 14,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  widget.cloudAuthEnabled
                                      ? 'Kendaraan dan perawatan disinkronkan saat login. Foto dan nota hanya diunggah setelah persetujuanmu.'
                                      : 'Mode demo: akun dan data hanya tersimpan di perangkat ini. Ini belum merupakan autentikasi sungguhan.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: colors.muted,
                                    fontSize: 11.5,
                                    height: 1.45,
                                  ),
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
          },
        ),
      ),
    );
  }
}

class _GoogleBrandMark extends StatelessWidget {
  const _GoogleBrandMark();

  @override
  Widget build(BuildContext context) => const Text(
    'G',
    style: TextStyle(
      fontFamily: 'Arial',
      fontSize: 22,
      fontWeight: FontWeight.w700,
      color: Color(0xFF4285F4),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = RawatinColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceSoft,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: colors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: colors.check, size: 16),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: colors.muted, fontSize: 12, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
