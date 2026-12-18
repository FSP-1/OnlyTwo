import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../integration/item_links_button.dart';
import '../integration/shared_item_link.dart';
import '../../core/l10n/onlytwo_localization.dart';

import '../../core/device/local_photo_picker.dart';
import '../help/app_help.dart';
import '../pairing/pairing_repository.dart';
import '../pairing/relationship_updates.dart';
import 'album_browser.dart';
import 'album_organization.dart';
import 'album_photo.dart';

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
  late Future<SharedAlbum> _album = widget.repository.loadAlbum();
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

  Future<bool> _change(Future<void> Function() action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) await _refresh();
      return true;
    } on PlatformException catch (error) {
      _error(error.message ?? 'No se pudo abrir la foto.');
    } on TransportException catch (error) {
      _error(error.message);
    } catch (_) {
      _error('No se pudo actualizar el álbum.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return false;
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

  Future<void> _editCollection(AlbumCollection? collection) async {
    var name = collection?.name ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: CopyText(collection == null ? 'Crear álbum' : 'Editar álbum'),
          content: TextFormField(
            initialValue: name,
            maxLength: maxAlbumNameLength,
            decoration: InputDecoration(
              labelText: tr(context, 'Nombre del álbum'),
            ),
            onChanged: (value) => update(() => name = value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const CopyText('Cancelar'),
            ),
            FilledButton(
              onPressed: name.trim().isEmpty
                  ? null
                  : () => Navigator.pop(context, name),
              child: const CopyText('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) {
      await _change(
        () => widget.repository.saveAlbumCollection(
          result,
          collection?.photoIds ?? const {},
          id: collection?.id,
        ),
      );
    }
  }

  Future<bool> _importInto(AlbumCollection collection) async {
    var imported = false;
    await _change(() async {
      final photos = await LocalPhotoPicker.pickMultiple();
      if (!mounted || photos.isEmpty) return;
      await widget.repository.importAlbumPhotos(
        photos,
        collectionId: collection.id,
      );
      imported = true;
    });
    return imported;
  }

  Future<void> _deleteCollection(AlbumCollection collection) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const CopyText('¿Eliminar este álbum?'),
        content: const CopyText('Sus fotos seguirán en Recuerdos.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const CopyText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const CopyText('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _change(
        () => widget.repository.removeAlbumCollection(collection.id),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const CopyText('Recuerdos'),
      actions: const [HelpButton(HelpTopic.album)],
    ),
    body: FutureBuilder<SharedAlbum>(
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
              child: AlbumBrowser(
                photos: album.photos,
                organization: album.organization,
                photoAction: (photo) => ItemLinksButton(
                  repository: widget.repository,
                  item: (
                    ref: (kind: SharedItemKind.photo, id: photo.id),
                    title: albumPhotoTitle(context, photo),
                  ),
                ),
                onRefresh: () async {
                  await _change(() async {});
                },
                onRemove: _busy ? null : _remove,
                onFavorite: _busy
                    ? null
                    : (photo, value) => _change(
                        () =>
                            widget.repository.setAlbumFavorite(photo.id, value),
                      ),
                onEdit: _busy ? null : _editCollection,
                onDelete: _busy ? null : _deleteCollection,
                onImport: _busy ? null : _importInto,
                onAdd: _busy
                    ? null
                    : (collection, ids) => _change(
                        () => widget.repository.addPhotosToAlbumCollection(
                          collection.id,
                          ids,
                        ),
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
  const ArchivedAlbumScreen({
    super.key,
    required this.photos,
    this.organization = const AlbumOrganization(),
  });

  final List<AlbumPhoto> photos;
  final AlbumOrganization organization;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const CopyText('Álbum archivado'),
      actions: const [HelpButton(HelpTopic.album, readOnly: true)],
    ),
    body: AlbumBrowser(photos: photos, organization: organization),
  );
}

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
            SizedBox(height: 144, child: albumImage(widget.image)),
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
