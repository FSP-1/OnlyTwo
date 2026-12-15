import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

import '../../core/security/sensitive_clipboard.dart';

import '../archive/archived_relationships_screen.dart';
import '../help/app_help.dart';
import 'pairing_repository.dart';

class PairingScreen extends StatefulWidget {
  const PairingScreen({
    super.key,
    required this.repository,
    this.title = 'Vincular dispositivos',
    this.activeOverview,
  });

  final PairingRepository repository;
  final String title;
  final Widget? activeOverview;

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  late final _model = _PairingViewModel(widget.repository);
  final _incoming = TextEditingController();

  @override
  void initState() {
    super.initState();
    _model.load();
  }

  @override
  void dispose() {
    _incoming.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _receive() async {
    if (await _model.receive(_incoming.text) && mounted) _incoming.clear();
  }

  Future<void> _confirmUnlink() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const CopyText('¿Desvincular este dispositivo?'),
        content: const Text(
          'El vínculo terminará de inmediato en este móvil y quedará en el historial. '
          'Podrás copiar un aviso para que la otra persona cierre su vínculo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const CopyText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const CopyText('Desvincular'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted && await _model.unlink() && mounted) {
      _incoming.clear();
    }
  }

  Future<void> _copy(String code) async {
    final String message;
    try {
      await SensitiveClipboard.copy(code);
      message = 'Código copiado.';
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: CopyText('No se pudo copiar el código.')),
      );
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: CopyText(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: ListenableBuilder(
        listenable: _model,
        builder: (context, _) => CopyText(
          _model.view?.stage == PairingStage.active
              ? widget.title
              : 'Vincular dispositivos',
        ),
      ),
      actions: const [HelpButton(HelpTopic.pairing)],
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _model,
        builder: (context, _) {
          final view = _model.view;
          final stage = view?.stage;
          final outgoing = view?.outgoing;
          final comparison = view?.verificationCode;
          final response = view?.response;
          final canReceive = switch (stage) {
            PairingStage.idle ||
            PairingStage.waitingForResponse ||
            PairingStage.awaitingConfirmation ||
            PairingStage.active => true,
            _ => false,
          };
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (stage == PairingStage.active &&
                  widget.activeOverview != null) ...[
                widget.activeOverview!,
                const SizedBox(height: 16),
              ],
              if (stage != null) CopyText(_instructions(stage)),
              if (_model.busy) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
              ],
              if (_model.error != null) ...[
                const SizedBox(height: 8),
                Semantics(liveRegion: true, child: CopyText(_model.error!)),
                if (stage == null)
                  OutlinedButton(
                    onPressed: _model.busy ? null : _model.load,
                    child: const CopyText('Reintentar'),
                  ),
              ],
              if (stage == PairingStage.idle) ...[
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _model.busy ? null : _model.begin,
                  child: const CopyText('Crear invitación'),
                ),
              ],
              if (outgoing != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _model.busy ? null : () => _copy(outgoing),
                  icon: const Icon(Icons.copy),
                  label: CopyText(switch (stage) {
                    PairingStage.waitingForResponse => 'Copiar invitación',
                    PairingStage.verify => 'Copiar respuesta',
                    _ => 'Copiar confirmación',
                  }),
                ),
              ],
              if (response != null)
                OutlinedButton(
                  onPressed: _model.busy ? null : () => _copy(response),
                  child: const CopyText('Volver a copiar respuesta'),
                ),
              if (comparison != null) ...[
                const SizedBox(height: 16),
                const CopyText('Código de verificación'),
                const SizedBox(height: 8),
                SelectableText(
                  comparison,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
              if (stage == PairingStage.verify) ...[
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _model.busy ? null : _model.approve,
                  child: const CopyText('Los códigos coinciden y acepto'),
                ),
              ],
              if (canReceive) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: _incoming,
                  enabled: !_model.busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  minLines: 2,
                  maxLines: 3,
                  maxLength: maxPairingCodeLength,
                  decoration: InputDecoration(
                    labelText: tr(context, switch (stage) {
                      PairingStage.idle => 'Invitación de la otra persona',
                      PairingStage.waitingForResponse =>
                        'Respuesta de la otra persona',
                      PairingStage.active => 'Aviso de desvinculación',
                      _ => 'Confirmación o aviso de la otra persona',
                    }),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _model.busy ? null : _receive,
                  child: CopyText(switch (stage) {
                    PairingStage.idle => 'Abrir invitación',
                    PairingStage.waitingForResponse => 'Abrir respuesta',
                    PairingStage.active => 'Verificar aviso',
                    _ => 'Verificar código',
                  }),
                ),
              ],
              if (stage == PairingStage.active && view?.peerId != null) ...[
                const SizedBox(height: 16),
                const CopyText('Instalación vinculada'),
                const SizedBox(height: 8),
                SelectableText(view!.peerId!),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _model.busy ? null : _confirmUnlink,
                  child: const CopyText('Desvincular'),
                ),
              ],
              if (view != null) ...[
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(Icons.archive_outlined),
                  title: const CopyText('Relaciones archivadas'),
                  subtitle: Text(
                    tr(
                      context,
                      view.archives.length == 1
                          ? '1 relación'
                          : '{n} relaciones',
                      {'n': view.archives.length},
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ArchivedRelationshipsScreen(
                        archives: view.archives,
                        revocationNotice: widget.repository.revocationNotice,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    ),
  );

  String _instructions(PairingStage stage) => switch (stage) {
    PairingStage.idle => 'Una persona crea la invitación y la otra la pega aquí. Tienen 15 minutos para completar el intercambio.',
    PairingStage.waitingForResponse =>
      'Comparte la invitación con la otra persona y pega aquí su respuesta.',
    PairingStage.verify => 'Envía la respuesta si aparece el botón para copiarla. Después compara personalmente o por una llamada de confianza los ocho grupos del código. Acepta solo si todos coinciden.',
    PairingStage.awaitingConfirmation =>
      'Comparte tu confirmación y pega aquí la de la otra persona.',
    PairingStage.active => 'Vínculo activo. Si la otra persona sigue esperando, comparte de nuevo tu confirmación. Si te envió un aviso de desvinculación, puedes verificarlo aquí.',
  };
}

class _PairingViewModel extends ChangeNotifier {
  _PairingViewModel(this._repository);

  final PairingRepository _repository;
  PairingView? view;
  String? error;
  bool busy = false;
  bool _disposed = false;

  Future<bool> load() => _run(_repository.load);
  Future<bool> begin() => _run(_repository.begin);
  Future<bool> receive(String input) => _run(() => _repository.receive(input));
  Future<bool> approve() => _run(_repository.approve);
  Future<bool> unlink() => _run(_repository.unlink);

  Future<bool> _run(Future<PairingView> Function() action) async {
    if (busy) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      view = await action();
      return true;
    } on PairingException catch (failure) {
      error = failure.message;
      try {
        view = await _repository.load();
      } catch (_) {
        view = null;
      }
      return false;
    } catch (_) {
      error = 'No se pudo completar la vinculación. Vuelve a intentarlo.';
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
