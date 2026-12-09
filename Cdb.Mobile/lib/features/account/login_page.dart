import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';

enum _Mode { login, register }

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  _Mode _mode = _Mode.login;
  String _username = '';
  String _password = '';
  String _displayName = '';
  late String _server = context.read<Api>().client.server;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    final auth = context.read<AuthController>();
    final client = context.read<Api>().client;

    if (_username.trim().isEmpty || _password.isEmpty) {
      setState(() => _error = 'Podaj nazwę użytkownika i hasło.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      if (client.serverConfigurable) {
        await client.setServer(_server);
      }
      if (_mode == _Mode.login) {
        await auth.login(_username, _password);
      } else {
        await auth.register(_username, _password, _displayName.trim().isEmpty ? null : _displayName);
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

  void _switch(_Mode mode) => setState(() {
    _mode = mode;
    _error = null;
  });

  @override
  Widget build(BuildContext context) {
    final client = context.read<Api>().client;
    final startupError = context.watch<AuthController>().startupError;
    final login = _mode == _Mode.login;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.s4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: AppCard(
                  padding: const EdgeInsets.all(Space.s5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Image.asset('assets/images/card_icon.png', width: 48, height: 48),
                          const SizedBox(width: Space.s3),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Czwarty do brydża',
                                  style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  login ? 'Zaloguj się, aby przeglądać swoje systemy.' : 'Załóż konto, aby tworzyć własne systemy.',
                                  style: const TextStyle(fontSize: AppText.sm, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.s5),
                      if (startupError != null && _error == null) ...[
                        PanelNote('Serwer nie odpowiada: $startupError', error: true),
                        const SizedBox(height: Space.s3),
                      ],
                      ...spaced([
                        Field(
                          label: 'Nazwa użytkownika',
                          child: TextBox(
                            value: _username,
                            autofocus: true,
                            autofillHints: const [AutofillHints.username],
                            onChanged: (value) => _username = value,
                          ),
                        ),
                        Field(
                          label: 'Hasło',
                          child: TextBox(
                            value: _password,
                            obscure: true,
                            autofillHints: [login ? AutofillHints.password : AutofillHints.newPassword],
                            onChanged: (value) => _password = value,
                            onSubmit: _submit,
                          ),
                        ),
                        if (!login)
                          Field(
                            label: 'Nazwa wyświetlana (opcjonalnie)',
                            child: TextBox(value: _displayName, autofillHints: const [AutofillHints.nickname], onChanged: (value) => _displayName = value),
                          ),
                        // Aplikacja nie jest serwowana przez serwer, więc musi wiedzieć, z którym rozmawia.
                        if (client.serverConfigurable)
                          Field(
                            label: 'Serwer',
                            hint: 'Adres serwera Czwartego do brydża. Zmieniaj tylko, jeśli korzystasz z własnej instalacji.',
                            child: TextBox(value: _server, placeholder: defaultServer, onChanged: (value) => _server = value),
                          ),
                      ], Space.s4),
                      if (_error != null) ...[const SizedBox(height: Space.s3), PanelNote(_error!, error: true)],
                      const SizedBox(height: Space.s5),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: AppButton(
                          label: _busy ? 'Chwileczkę…' : (login ? 'Zaloguj się' : 'Załóż konto'),
                          icon: AppIcon.logIn,
                          variant: ButtonVariant.primary,
                          onPressed: _busy ? null : _submit,
                        ),
                      ),
                      const SizedBox(height: Space.s4),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            login ? 'Nie masz konta?' : 'Masz już konto?',
                            style: const TextStyle(fontSize: AppText.sm, color: AppColors.textMuted),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: AppColors.accent),
                            onPressed: () => _switch(login ? _Mode.register : _Mode.login),
                            child: Text(
                              login ? 'Zarejestruj się' : 'Zaloguj się',
                              style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700),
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
        ),
      ),
    );
  }
}
