import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../album/shared_album_screen.dart';
import '../chat/chat_history.dart';
import '../goals/shared_goals_screen.dart';
import '../journal/couple_journal_screen.dart';
import '../timeline/relationship_timeline_screen.dart';
import 'pairing_repository.dart';

class PairingScreen extends StatefulWidget {
  const PairingScreen({super.key, required this.repository});

  final PairingRepository repository;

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
        title: const Text('¿Desvincular este dispositivo?'),
        content: const Text(
          'El vínculo terminará de inmediato en este móvil y quedará en el historial. '
          'Podrás copiar un aviso para que la otra persona cierre su vínculo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Desvincular'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted && await _model.unlink() && mounted) {
      _incoming.clear();
    }
  }

  Future<void> _copyNotice(ArchivedRelationship archive) async {
    final String notice;
    try {
      notice = await _model.revocationNotice(archive.relationshipId);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo preparar el aviso de desvinculación.'),
        ),
      );
      return;
    }
    if (mounted) await _copy(notice);
  }

  Future<void> _copy(String code) async {
    final String message;
    try {
      await Clipboard.setData(ClipboardData(text: code));
      message = 'Código copiado.';
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo copiar el código.')),
      );
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Vincular dispositivos')),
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
              if (stage != null) Text(_instructions(stage)),
              if (_model.busy) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
              ],
              if (_model.error != null) ...[
                const SizedBox(height: 8),
                Semantics(liveRegion: true, child: Text(_model.error!)),
                if (stage == null)
                  OutlinedButton(
                    onPressed: _model.busy ? null : _model.load,
                    child: const Text('Reintentar'),
                  ),
              ],
              if (stage == PairingStage.idle) ...[
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _model.busy ? null : _model.begin,
                  child: const Text('Crear invitación'),
                ),
              ],
              if (outgoing != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _model.busy ? null : () => _copy(outgoing),
                  icon: const Icon(Icons.copy),
                  label: Text(switch (stage) {
                    PairingStage.waitingForResponse => 'Copiar invitación',
                    PairingStage.verify => 'Copiar respuesta',
                    _ => 'Copiar confirmación',
                  }),
                ),
              ],
              if (response != null)
                OutlinedButton(
                  onPressed: _model.busy ? null : () => _copy(response),
                  child: const Text('Volver a copiar respuesta'),
                ),
              if (comparison != null) ...[
                const SizedBox(height: 16),
                const Text('Código de verificación'),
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
                  child: const Text('Los códigos coinciden y acepto'),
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
                    labelText: switch (stage) {
                      PairingStage.idle => 'Invitación de la otra persona',
                      PairingStage.waitingForResponse =>
                        'Respuesta de la otra persona',
                      PairingStage.active => 'Aviso de desvinculación',
                      _ => 'Confirmación o aviso de la otra persona',
                    },
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _model.busy ? null : _receive,
                  child: Text(switch (stage) {
                    PairingStage.idle => 'Abrir invitación',
                    PairingStage.waitingForResponse => 'Abrir respuesta',
                    PairingStage.active => 'Verificar aviso',
                    _ => 'Verificar código',
                  }),
                ),
              ],
              if (stage == PairingStage.active && view?.peerId != null) ...[
                const SizedBox(height: 16),
                const Text('Instalación vinculada'),
                const SizedBox(height: 8),
                SelectableText(view!.peerId!),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _model.busy ? null : _confirmUnlink,
                  child: const Text('Desvincular'),
                ),
              ],
              if (view != null && view.archives.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Relaciones archivadas',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final archive in view.archives) _archiveTile(archive),
              ],
            ],
          );
        },
      ),
    ),
  );

  Widget _archiveTile(ArchivedRelationship archive) {
    final endedAt = archive.endedAt;
    final date = MaterialLocalizations.of(context).formatCompactDate(endedAt);
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(endedAt),
      alwaysUse24HourFormat: true,
    );
    return ExpansionTile(
      key: ValueKey(archive.relationshipId),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: Text('Archivada · $date $time'),
      subtitle: Text(
        archive.endedLocally
            ? 'Desvinculada en este móvil'
            : 'Desvinculada por la otra persona',
      ),
      children: [
        const Text('Identificador de relación'),
        SelectableText(archive.relationshipId),
        const SizedBox(height: 8),
        const Text('Instalación anterior'),
        SelectableText(archive.peerId),
        TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => RelationshipTimelineScreen.archived(
                milestones: archive.timeline,
              ),
            ),
          ),
          child: const Text('Ver línea del tiempo'),
        ),
        if (archive.goals.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    SharedGoalsScreen.archived(goals: archive.goals),
              ),
            ),
            child: const Text('Ver metas archivadas'),
          ),
        if (archive.journal.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    CoupleJournalScreen.archived(entries: archive.journal),
              ),
            ),
            child: const Text('Ver diario archivado'),
          ),
        if (archive.photos.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ArchivedAlbumScreen(photos: archive.photos),
              ),
            ),
            child: const Text('Ver álbum archivado'),
          ),
        if (archive.messages.isNotEmpty) ...[
          const SizedBox(height: 8),
          ChatHistory(messages: archive.messages),
        ],
        if (archive.endedLocally)
          OutlinedButton.icon(
            onPressed: _model.busy ? null : () => _copyNotice(archive),
            icon: const Icon(Icons.copy),
            label: const Text('Copiar aviso de desvinculación'),
          ),
      ],
    );
  }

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

  Future<String> revocationNotice(String relationshipId) =>
      _repository.revocationNotice(relationshipId);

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
