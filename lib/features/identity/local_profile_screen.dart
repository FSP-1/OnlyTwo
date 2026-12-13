import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../appearance/appearance_screen.dart';
import '../appearance/appearance_settings.dart';
import '../backup/local_backup_screen.dart';
import '../bluetooth/bluetooth_screen.dart';
import '../chat/private_chat_screen.dart';
import '../encrypted_sms/encrypted_sms_screen.dart';
import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/pairing_screen.dart';
import '../sms_probe/sms_probe_screen.dart';
import '../wifi_direct/wifi_direct_screen.dart';
import 'local_identity_repository.dart';
import 'profile_editor.dart';

class LocalProfileScreen extends StatefulWidget {
  const LocalProfileScreen({
    super.key,
    required this.identity,
    required this.pairing,
    this.appearance,
    this.language,
  });

  final LocalIdentityRepository identity;
  final PairingRepository pairing;
  final AppearanceController? appearance;
  final LanguagePreference? language;

  @override
  State<LocalProfileScreen> createState() => _LocalProfileScreenState();
}

class _LocalProfileScreenState extends State<LocalProfileScreen> {
  late final _model = _LocalProfileViewModel(widget.identity);
  PairingRepository get _pairing => widget.pairing;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<bool> _load() => _model.load();

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const CopyText('Mi perfil'),
      actions: [
        const HelpButton(HelpTopic.settings),
        IconButton(
          tooltip: 'Wi-Fi Direct',
          icon: const Icon(Icons.wifi),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => WifiDirectScreen(repository: _pairing),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Bluetooth',
          icon: const Icon(Icons.bluetooth),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => BluetoothScreen(repository: _pairing),
            ),
          ),
        ),
        if (kDebugMode)
          IconButton(
            tooltip: 'SMS cifrado',
            icon: const Icon(Icons.lock_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => EncryptedSmsScreen(repository: _pairing),
              ),
            ),
          ),
        if (kDebugMode)
          IconButton(
            tooltip: 'Prueba SMS',
            icon: const Icon(Icons.sms_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SmsProbeScreen()),
            ),
          ),
      ],
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _model,
        builder: (context, _) {
          final profile = _model.profile;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (profile == null) ...[
                if (_model.busy) const LinearProgressIndicator(),
                if (_model.status != null) ...[
                  Text(_model.status!),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _model.busy ? null : _load,
                    child: const CopyText('Reintentar'),
                  ),
                ],
              ] else ...[
                ProfileEditor(
                  repository: widget.identity,
                  profile: profile,
                  afterSaved: _pairing.publishLocalProfile,
                ),
                if (widget.language case final language?)
                  ListTile(
                    leading: const Icon(Icons.language),
                    title: Text(tr(context, 'Idioma')),
                    trailing: DropdownButton<String>(
                      value: language.value.languageCode,
                      items: const [
                        DropdownMenuItem(value: 'es', child: Text('Español')),
                        DropdownMenuItem(value: 'en', child: Text('English')),
                      ],
                      onChanged: (value) async {
                        if (value == null) return;
                        try {
                          await language.select(value);
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  tr(context, 'No se pudo guardar el idioma.'),
                                ),
                              ),
                            );
                          }
                        }
                      },
                    ),
                  ),
                const SizedBox(height: 16),
                if (widget.appearance case final appearance?)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.palette_outlined),
                    title: const CopyText('Apariencia'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            AppearanceScreen(controller: appearance),
                      ),
                    ),
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.folder_outlined),
                  title: const CopyText('Datos y copias'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => LocalBackupScreen(repository: _pairing),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const CopyText('Identificador de instalación'),
                const SizedBox(height: 8),
                SelectableText(profile.installationId),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PrivateChatScreen(repository: _pairing),
                    ),
                  ),
                  child: const CopyText('Chat privado'),
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PairingScreen(repository: _pairing),
                    ),
                  ),
                  child: const CopyText('Vincular dispositivos'),
                ),
              ],
            ],
          );
        },
      ),
    ),
  );
}

class _LocalProfileViewModel extends ChangeNotifier {
  _LocalProfileViewModel(this._repository);

  final LocalIdentityRepository _repository;

  LocalProfile? profile;
  String? status;
  bool busy = false;
  bool _disposed = false;

  Future<bool> load() =>
      _run(_repository.load, error: 'No se pudo abrir la identidad local.');

  Future<bool> _run(
    Future<LocalProfile> Function() action, {
    required String error,
  }) async {
    if (busy) return false;
    busy = true;
    status = null;
    notifyListeners();
    try {
      profile = await action();
      return true;
    } catch (_) {
      status = error;
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
