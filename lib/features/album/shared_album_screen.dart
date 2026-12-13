import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

import '../../core/device/local_photo_picker.dart';
import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/relationship_updates.dart';
import 'album_photo.dart';

typedef _Album = ({bool active, List<AlbumPhoto> photos, int pending});

class SharedAlbumScreen extends StatefulWidget {
  const SharedAlbumScreen({
    super.key,
    required this.repository,
    this.automaticSync = false,
  });

  final PairingRepository repository;
  final bool automaticSync;

  @override
  State<SharedAlbumScreen> createState() => _SharedAlbumScreenState();
}

class _SharedAlbumScreenState extends State<SharedAlbumScreen>
    with RelationshipUpdates<SharedAlbumScreen> {
  late Future<_Album> _album = widget.repository.loadAlbum();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    watchRelationship(widget.repository, _refresh);
  }

  Future<void> _refresh() async {
    final future = widget.repository.loadAlbum();
    setState(() {
      _album = future;
    });
    await future;
  }

  Future<void> _change(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) await _refresh();
    } on PlatformException catch (error) {
      _error(error.message ?? 'No se pudo abrir la foto.');
    } on TransportException catch (error) {
      _error(error.message);
    } catch (_) {
      _error('No se pudo actualizar el álbum.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _error(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: CopyText(message)));
    }
  }

  Future<void> _add() => _change(() async {
    final image = await LocalPhotoPicker.pick();
    if (image == null || !mounted) return;
    final caption = await showDialog<String>(
      context: context,
      builder: (_) => _PhotoCaptionDialog(image: image),
    );
    if (caption != null) await widget.repository.addAlbumPhoto(image, caption);
  });

  Future<void> _remove(AlbumPhoto photo) => _change(() async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const CopyText('¿Quitar esta foto?'),
        content: const CopyText(
          'Se quitará del álbum compartido al sincronizar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const CopyText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const CopyText('Quitar'),
          ),
        ],
      ),
    );
    if (remove == true) await widget.repository.removeAlbumPhoto(photo.id);
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const CopyText('Recuerdos'),
      actions: const [HelpButton(HelpTopic.album)],
    ),
    body: FutureBuilder<_Album>(
      future: _album,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => _change(() async {}),
              child: const CopyText('Volver a cargar el álbum'),
            ),
          );
        }
        final album = snapshot.data;
        if (album == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!album.active) {
          return const Center(
            child: CopyText('Vincula los móviles para usar el álbum.'),
          );
        }
        return Column(
          children: [
            if (_busy) const LinearProgressIndicator(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _busy ? null : _add,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: const CopyText('Añadir foto'),
                  ),
                  if (album.pending > 0) ...[
                    Text(
                      tr(
                        context,
                        album.pending == 1
                            ? '1 cambio pendiente'
                            : '{n} cambios pendientes',
                        {'n': album.pending},
                      ),
                    ),
                    if (!widget.automaticSync)
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => Navigator.pop(context, true),
                        child: const CopyText('Ir al chat para sincronizar'),
                      ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _change(() async {}),
                child: _PhotoGrid(
                  photos: album.photos,
                  onRemove: _busy ? null : _remove,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class ArchivedAlbumScreen extends StatelessWidget {
  const ArchivedAlbumScreen({super.key, required this.photos});

  final List<AlbumPhoto> photos;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const CopyText('Álbum archivado'),
      actions: const [HelpButton(HelpTopic.album, readOnly: true)],
    ),
    body: _PhotoGrid(photos: photos),
  );
}

class _PhotoGrid extends StatelessWidget {
  const _PhotoGrid({required this.photos, this.onRemove});

  final List<AlbumPhoto> photos;
  final Future<void> Function(AlbumPhoto)? onRemove;

  @override
  Widget build(BuildContext context) {
    if (photos.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: const [Center(child: CopyText('Todavía no hay fotos.'))],
      );
    }
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisExtent: 210,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: photos.length,
      itemBuilder: (context, index) {
        final photo = photos[index];
        return Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: Text(
                        photo.caption.isEmpty ? 'Recuerdo' : photo.caption,
                      ),
                      content: _image(photo.image),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const CopyText('Cerrar'),
                        ),
                      ],
                    ),
                  ),
                  child: _image(photo.image, fit: BoxFit.cover),
                ),
              ),
              ListTile(
                dense: true,
                title: Text(
                  photo.caption.isEmpty
                      ? (photo.incoming ? 'Foto de tu pareja' : 'Tu foto')
                      : photo.caption,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  MaterialLocalizations.of(context)
                      .formatCompactDate(photo.createdAt.toLocal()),
                ),
                trailing: !photo.incoming && onRemove != null
                    ? IconButton(
                        tooltip: tr(context, 'Quitar foto'),
                        onPressed: () => onRemove!(photo),
                        icon: const Icon(Icons.delete_outline),
                      )
                    : null,
              ),
            ],
          ),
        );
      },
    );
  }
}

Widget _image(Uint8List bytes, {BoxFit fit = BoxFit.contain}) => Image.memory(
  bytes,
  fit: fit,
  errorBuilder: (_, _, _) =>
      const Center(child: Icon(Icons.broken_image_outlined)),
);

class _PhotoCaptionDialog extends StatefulWidget {
  const _PhotoCaptionDialog({required this.image});

  final Uint8List image;

  @override
  State<_PhotoCaptionDialog> createState() => _PhotoCaptionDialogState();
}

class _PhotoCaptionDialogState extends State<_PhotoCaptionDialog> {
  String _caption = '';

  @override
  Widget build(BuildContext context) {
    final tooLong = utf8.encode(_caption.trim()).length > maxAlbumCaptionBytes;
    return AlertDialog(
      title: const CopyText('Añadir recuerdo'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 144, child: _image(widget.image)),
            TextField(
              decoration: InputDecoration(
                labelText: tr(context, 'Pie de foto (opcional)'),
                errorText: tooLong ? 'Máximo 80 bytes' : null,
              ),
              onChanged: (value) => setState(() => _caption = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const CopyText('Cancelar'),
        ),
        FilledButton(
          onPressed: tooLong ? null : () => Navigator.pop(context, _caption),
          child: const CopyText('Guardar foto'),
        ),
      ],
    );
  }
}
