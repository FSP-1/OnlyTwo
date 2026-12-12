import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../appearance/appearance_screen.dart';
import '../appearance/appearance_settings.dart';
import '../backup/local_backup_screen.dart';
import '../bluetooth/bluetooth_screen.dart';
import '../chat/private_chat_screen.dart';
import '../encrypted_sms/encrypted_sms_screen.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/pairing_screen.dart';
import '../sms_probe/sms_probe_screen.dart';
import '../wifi_direct/wifi_direct_screen.dart';
import 'local_identity_repository.dart';

class LocalProfileScreen extends StatefulWidget {
  const LocalProfileScreen({
    super.key,
    required this.identity,
    required this.pairing,
    this.appearance,
  });

  final LocalIdentityRepository identity;
  final PairingRepository pairing;
  final AppearanceController? appearance;

  @override
  State<LocalProfileScreen> createState() => _LocalProfileScreenState();
}

class _LocalProfileScreenState extends State<LocalProfileScreen> {
  late final _model = _LocalProfileViewModel(widget.identity);
  PairingRepository get _pairing => widget.pairing;
  final _name = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await _model.load();
    if (mounted) _name.text = _model.profile?.displayName ?? '';
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (await _model.save(_name.text) && mounted) {
      _name.text = _model.profile!.displayName;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Mi perfil'),
      actions: [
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
                    child: const Text('Reintentar'),
                  ),
                ],
              ] else ...[
                Form(
                  key: _form,
                  child: TextFormField(
                    controller: _name,
                    enabled: !_model.busy,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del perfil',
                    ),
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: _model.busy ? null : (_) => _save(),
                    validator: (value) =>
                        LocalProfile.isValidName((value ?? '').trim())
                        ? null
                        : 'Usa hasta 40 caracteres en una sola línea.',
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _model.busy ? null : _save,
                  child: const Text('Guardar perfil'),
                ),
                if (_model.status != null) ...[
                  const SizedBox(height: 8),
                  Semantics(liveRegion: true, child: Text(_model.status!)),
                ],
                const SizedBox(height: 16),
                if (widget.appearance case final appearance?)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.palette_outlined),
                    title: const Text('Apariencia'),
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
                  title: const Text('Datos y copias'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => LocalBackupScreen(repository: _pairing),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Identificador de instalación'),
                const SizedBox(height: 8),
                SelectableText(profile.installationId),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PrivateChatScreen(repository: _pairing),
                    ),
                  ),
                  child: const Text('Chat privado'),
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PairingScreen(repository: _pairing),
                    ),
                  ),
                  child: const Text('Vincular dispositivos'),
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

  Future<bool> save(String name) => _run(
    () => _repository.saveDisplayName(name),
    success: 'Perfil guardado.',
    error: 'No se pudo guardar el perfil.',
  );

  Future<bool> _run(
    Future<LocalProfile> Function() action, {
    String? success,
    required String error,
  }) async {
    if (busy) return false;
    busy = true;
    status = null;
    notifyListeners();
    try {
      profile = await action();
      status = success;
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
