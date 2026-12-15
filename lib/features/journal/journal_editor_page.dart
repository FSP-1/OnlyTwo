import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import '../album/album_browser.dart';
import '../album/album_photo.dart';
import '../pairing/pairing_repository.dart';
import 'journal_entry.dart';

typedef JournalDraft = ({String text, JournalDetails details});

class JournalEditorPage extends StatefulWidget {
  const JournalEditorPage({
    super.key,
    this.entry,
    this.initialTitle = '',
    this.localOnly = false,
    required this.loadPhotos,
    required this.onSave,
  });

  final JournalEntry? entry;
  final String initialTitle;
  final bool localOnly;

  static Future<void> open(
    BuildContext context,
    PairingRepository repository, {
    JournalEntry? entry,
    String initialTitle = '',
    bool localOnly = false,
  }) {
    final saveLocally = entry?.localOnly ?? localOnly;
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => JournalEditorPage(
          entry: entry,
          initialTitle: initialTitle,
          localOnly: saveLocally,
          loadPhotos: () async => (await repository.loadAlbum()).photos,
          onSave: (draft) => saveLocally
              ? repository.savePrivateJournalEntry(
                  draft.text,
                  id: entry?.id,
                  details: draft.details,
                )
              : repository.saveJournalEntry(
                  draft.text,
                  id: entry?.id,
                  details: draft.details,
                ),
        ),
      ),
    );
  }

  final Future<List<AlbumPhoto>> Function() loadPhotos;
  final Future<void> Function(JournalDraft) onSave;

  @override
  State<JournalEditorPage> createState() => _JournalEditorPageState();
}

class _JournalEditorPageState extends State<JournalEditorPage> {
  late final _initial = widget.entry?.note;
  late final _initialTitle = _initial?.details.title ?? widget.initialTitle;
  late String _title = _initialTitle;
  late String _text = _initial?.text ?? '';
  late DateTime _date = _initial?.entryDate ?? DateTime.now();
  late String? _photoId = _initial?.details.photoId;
  AlbumPhoto? _preview;
  bool _saving = false;
  bool _picking = false;
  bool _changingDate = false;
  bool _allowPop = false;
  String? _error;

  bool get _dirty =>
      _title != _initialTitle ||
      _text != (_initial?.text ?? '') ||
      _changingDate ||
      _photoId != _initial?.details.photoId;

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
      helpText: tr(context, 'Fecha de la entrada'),
    );
    if (date != null && mounted) {
      setState(() {
        _date = date;
        _changingDate = true;
      });
    }
  }

  Future<void> _pickPhoto() async {
    setState(() => _picking = true);
    try {
      final photos = await widget.loadPhotos();
      if (!mounted) return;
      final photo = await showDialog<AlbumPhoto>(
        context: context,
        builder: (context) => AlertDialog(
          title: const CopyText('Elegir de Recuerdos'),
          content: SizedBox(
            width: 420,
            height: 300,
            child: photos.isEmpty
                ? const Center(child: CopyText('Todavía no hay fotos.'))
                : GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 140,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                        ),
                    itemCount: photos.length,
                    itemBuilder: (_, index) {
                      final photo = photos[index];
                      return Semantics(
                        button: true,
                        label: albumPhotoTitle(context, photo),
                        child: InkWell(
                          onTap: () => Navigator.pop(context, photo),
                          child: albumImage(photo.image, fit: BoxFit.cover),
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const CopyText('Cancelar'),
            ),
          ],
        ),
      );
      if (photo != null && mounted) {
        setState(() {
          _photoId = photo.id;
          _preview = photo;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo abrir la foto.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave((
        text: _text,
        details: (
          title: _title,
          day: _initial == null || _changingDate ? _date : _initial.details.day,
          photoId: _photoId,
        ),
      ));
      if (mounted) _close();
    } on TransportException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo guardar el cambio.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _close() {
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  Future<void> _confirmDiscard() async {
    if (_saving || _picking) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const CopyText('¿Salir sin guardar?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const CopyText('Seguir editando'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const CopyText('Descartar cambios'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) _close();
  }

  @override
  Widget build(BuildContext context) {
    final bytes = utf8.encode(_text.trim()).length;
    final limit = JournalNote.textLimit(_title, hasPhoto: _photoId != null);
    final tooLong = utf8.encode(_title.trim()).length > maxJournalTitleBytes;
    final ready = !_saving && !_picking;
    return PopScope(
      canPop: _allowPop || (ready && !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: CopyText(
            widget.entry == null ? 'Nueva entrada' : 'Editar entrada',
          ),
          actions: [
            TextButton(
              onPressed: ready && bytes > 0 && bytes <= limit && !tooLong
                  ? _save
                  : null,
              child: const CopyText('Guardar'),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              CopyText(
                widget.localOnly ? 'Solo en este móvil' : 'Entrada compartida',
              ),
              if (_error case final message?)
                CopyText(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: ready ? _pickDate : null,
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(
                    MaterialLocalizations.of(context).formatFullDate(_date),
                  ),
                ),
              ),
              TextFormField(
                initialValue: _title,
                enabled: ready,
                style: Theme.of(context).textTheme.headlineSmall,
                decoration: InputDecoration(
                  labelText: tr(context, 'Título'),
                  errorText: tooLong
                      ? tr(context, 'El título es demasiado largo.')
                      : null,
                ),
                onChanged: (value) => setState(() => _title = value),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: _text,
                enabled: ready,
                minLines: 8,
                maxLines: null,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: tr(context, 'Entrada'),
                  counterText: '$bytes / $limit bytes',
                  errorText: bytes > limit
                      ? tr(context, 'La entrada es demasiado larga.')
                      : null,
                  alignLabelWithHint: true,
                ),
                onChanged: (value) => setState(() => _text = value),
              ),
              if (_preview case final photo?)
                SizedBox(height: 160, child: albumImage(photo.image)),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: ready ? _pickPhoto : null,
                    icon: const Icon(Icons.photo_outlined),
                    label: CopyText(
                      _photoId == null
                          ? 'Elegir de Recuerdos'
                          : 'Cambiar foto enlazada',
                    ),
                  ),
                  if (_photoId != null)
                    TextButton(
                      onPressed: ready
                          ? () => setState(() {
                              _photoId = null;
                              _preview = null;
                            })
                          : null,
                      child: const CopyText('Quitar foto enlazada'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
