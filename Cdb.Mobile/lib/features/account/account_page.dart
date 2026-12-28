import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../shell/app_shell.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  static const routeName = '/account';

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  late String _displayName = context.read<AuthController>().user?.displayName ?? '';
  String _currentPassword = '';
  String _newPassword = '';
  String _repeatPassword = '';
  bool _busy = false;
  String? _notice;
  String? _error;

  Future<void> _run(Future<String> Function() operation) async {
    setState(() {
      _busy = true;
      _notice = null;
      _error = null;
    });
    try {
      final message = await operation();
      if (mounted) {
        setState(() => _notice = message);
      }
    } catch (reason) {
      if (mounted) {
        setState(() => _error = describeError(reason));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _saveProfile() => _run(() async {
    final auth = context.read<AuthController>();
    auth.applyUser(await context.read<Api>().updateProfile(_displayName.trim().isEmpty ? null : _displayName));
    return 'Zapisano profil.';
  });

  Future<void> _savePassword() async {
    if (_newPassword != _repeatPassword) {
      setState(() {
        _notice = null;
        _error = 'Nowe hasła nie są takie same.';
      });
      return;
    }
    if (_currentPassword.isEmpty || _newPassword.length < 6) {
      setState(() {
        _notice = null;
        _error = 'Podaj aktualne hasło i nowe, co najmniej 6 znaków.';
      });
      return;
    }
    await _run(() async {
      await context.read<Api>().changePassword(_currentPassword, _newPassword);
      setState(() {
        _currentPassword = '';
        _newPassword = '';
        _repeatPassword = '';
      });
      return 'Hasło zostało zmienione.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;
    if (user == null) {
      return const SizedBox.shrink();
    }

    return AppScaffold(
      title: 'Konto',
      body: ListView(
        padding: const EdgeInsets.all(Space.s4),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  user.name,
                  style: const TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: Space.s3),
                _Fact(label: 'Nazwa użytkownika', value: user.username),
                _Fact(label: 'Rola', value: user.isAdmin ? 'Administrator' : 'Użytkownik'),
                if (_notice != null) ...[
                  const SizedBox(height: Space.s3),
                  Text(
                    _notice!,
                    style: const TextStyle(color: AppColors.accent, fontSize: AppText.sm),
                  ),
                ],
                if (_error != null) ...[const SizedBox(height: Space.s3), PanelNote(_error!, error: true)],
                const SizedBox(height: Space.s5),
                const SectionTitle('Profil'),
                const SizedBox(height: Space.s3),
                Field(
                  label: 'Nazwa wyświetlana',
                  child: TextBox(
                    value: _displayName,
                    autofillHints: const [AutofillHints.nickname],
                    onChanged: (value) => _displayName = value,
                    onSubmit: _saveProfile,
                  ),
                ),
                const SizedBox(height: Space.s3),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AppButton(label: 'Zapisz', icon: AppIcon.check, variant: ButtonVariant.primary, onPressed: _busy ? null : _saveProfile),
                ),
                const SizedBox(height: Space.s5),
                const SectionTitle('Zmiana hasła'),
                const SizedBox(height: Space.s3),
                ...spaced([
                  Field(
                    label: 'Aktualne hasło',
                    child: TextBox(
                      value: _currentPassword,
                      obscure: true,
                      autofillHints: const [AutofillHints.password],
                      onChanged: (value) => _currentPassword = value,
                    ),
                  ),
                  Field(
                    label: 'Nowe hasło',
                    child: TextBox(
                      value: _newPassword,
                      obscure: true,
                      autofillHints: const [AutofillHints.newPassword],
                      onChanged: (value) => _newPassword = value,
                    ),
                  ),
                  Field(
                    label: 'Powtórz nowe hasło',
                    child: TextBox(
                      value: _repeatPassword,
                      obscure: true,
                      autofillHints: const [AutofillHints.newPassword],
                      onChanged: (value) => _repeatPassword = value,
                      onSubmit: _savePassword,
                    ),
                  ),
                ], Space.s3),
                const SizedBox(height: Space.s3),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AppButton(label: 'Zmień hasło', icon: AppIcon.key, onPressed: _busy ? null : _savePassword),
                ),
                if (!kIsWeb) ...[
                  const SizedBox(height: Space.s5),
                  const SectionTitle('Serwer'),
                  const SizedBox(height: Space.s2),
                  Text(
                    context.read<Api>().client.server,
                    style: const TextStyle(fontSize: AppText.sm, color: AppColors.textMuted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.s2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
        ),
        Text(value, style: const TextStyle(fontSize: AppText.base)),
      ],
    ),
  );
}
