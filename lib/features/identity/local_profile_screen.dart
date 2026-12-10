import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../sms_probe/sms_probe_screen.dart';
import 'local_identity_repository.dart';

class LocalProfileScreen extends StatefulWidget {
  const LocalProfileScreen({super.key});

  @override
  State<LocalProfileScreen> createState() => _LocalProfileScreenState();
}

class _LocalProfileScreenState extends State<LocalProfileScreen> {
  final _model = _LocalProfileViewModel();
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
                const Text('Identificador de instalación'),
                const SizedBox(height: 8),
                SelectableText(profile.installationId),
              ],
            ],
          );
        },
      ),
    ),
  );
}

class _LocalProfileViewModel extends ChangeNotifier {
  final _repository = LocalIdentityRepository();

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
