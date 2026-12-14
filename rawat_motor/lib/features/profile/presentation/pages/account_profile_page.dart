import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

class AccountProfilePage extends StatefulWidget {
  const AccountProfilePage({
    required this.email,
    required this.googleConnected,
    required this.appleConnected,
    required this.onLinkGoogle,
    required this.onLinkApple,
    super.key,
  });

  final String email;
  final bool googleConnected;
  final bool appleConnected;
  final Future<bool> Function() onLinkGoogle;
  final Future<bool> Function() onLinkApple;

  @override
  State<AccountProfilePage> createState() => _AccountProfilePageState();
}

class _AccountProfilePageState extends State<AccountProfilePage> {
  late bool _googleConnected = widget.googleConnected;
  late bool _appleConnected = widget.appleConnected;

  Future<void> _linkProvider({required bool google}) async {
    final linked = await (google
        ? widget.onLinkGoogle()
        : widget.onLinkApple());
    if (!mounted) return;
    if (!linked) return;
    setState(() {
      if (google) {
        _googleConnected = true;
      } else {
        _appleConnected = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = RawatinColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Profil & akun')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 25,
                      backgroundColor: colors.primarySoft,
                      foregroundColor: colors.primaryDark,
                      child: const Icon(AppIcons.person),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Akun Rawatin',
                            style: AppType.cardTitle.copyWith(
                              color: colors.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.email,
                            style: TextStyle(color: colors.muted),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              'METODE MASUK',
              style: AppType.eyebrow.copyWith(color: colors.muted),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Hubungkan provider agar bisa masuk ke akun Rawatin yang sama dengan cara lain.',
              style: TextStyle(color: colors.muted, height: 1.45),
            ),
            const SizedBox(height: AppSpacing.md),
            _ProviderTile(
              name: 'Google',
              icon: Icons.g_mobiledata_rounded,
              connected: _googleConnected,
              onConnect: () => _linkProvider(google: true),
            ),
            const SizedBox(height: AppSpacing.sm),
            _ProviderTile(
              name: 'Apple',
              icon: Icons.apple_rounded,
              connected: _appleConnected,
              onConnect: () => _linkProvider(google: false),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Provider yang dihubungkan akan membuka akun Rawatin ini, sehingga data kendaraan dan perawatan tetap sama.',
              style: TextStyle(color: colors.muted, fontSize: 12, height: 1.45),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({
    required this.name,
    required this.icon,
    required this.connected,
    required this.onConnect,
  });

  final String name;
  final IconData icon;
  final bool connected;
  final Future<void> Function() onConnect;

  @override
  Widget build(BuildContext context) {
    final colors = RawatinColors.of(context);
    return Card(
      child: ListTile(
        leading: Icon(icon, size: 30, color: colors.inkSoft),
        title: Text(name, style: AppType.cardTitle.copyWith(color: colors.ink)),
        subtitle: Text(connected ? 'Terhubung ke akun ini' : 'Belum terhubung'),
        trailing: connected
            ? Icon(Icons.check_circle_rounded, color: colors.safe)
            : OutlinedButton(
                onPressed: onConnect,
                child: const Text('Hubungkan'),
              ),
      ),
    );
  }
}
