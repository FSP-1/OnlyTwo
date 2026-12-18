import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';
import 'album_organization.dart';
import 'album_photo.dart';

enum _AlbumTab {
  photos('Fotos'),
  collections('Álbumes'),
  favorites('Favoritos');

  const _AlbumTab(this.label);

  final String label;
}

class AlbumBrowser extends StatefulWidget {
  const AlbumBrowser({
    super.key,
    required this.photos,
    required this.organization,
    this.onRefresh,
    this.onRemove,
    this.onFavorite,
    this.photoAction,
    this.onEdit,
    this.onDelete,
    this.onAdd,
    this.onImport,
  });

  final List<AlbumPhoto> photos;
  final AlbumOrganization organization;
  final Future<void> Function()? onRefresh;
  final Future<void> Function(AlbumPhoto)? onRemove;
  final Future<void> Function(AlbumPhoto, bool)? onFavorite;
  final Widget Function(AlbumPhoto)? photoAction;
  final Future<void> Function(AlbumCollection?)? onEdit;
  final Future<void> Function(AlbumCollection)? onDelete;
  final Future<bool> Function(AlbumCollection, Set<String>)? onAdd;
  final Future<bool> Function(AlbumCollection)? onImport;

  @override
  State<AlbumBrowser> createState() => _AlbumBrowserState();
}

class _AlbumBrowserState extends State<AlbumBrowser> {
  _AlbumTab _tab = _AlbumTab.photos;
  String? _selected;
  String? _addingTo;
  final _picked = <String>{};

  void _endSelection() => setState(() {
    _addingTo = null;
    _picked.clear();
  });

  @override
  Widget build(BuildContext context) {
    final organization = widget.organization;
    final collections = organization.collections;
    final selected = collections
        .where((item) => item.id == _selected)
        .firstOrNull;
    final photos = {for (final photo in widget.photos) photo.id: photo};
    final target = collections
        .where((item) => item.id == _addingTo)
        .firstOrNull;
    if (target != null) {
      final candidates = widget.photos
          .where((photo) => !target.photoIds.contains(photo.id))
          .toList();
      final ids = _picked.intersection(
        candidates.map((photo) => photo.id).toSet(),
      );
      final add = widget.onAdd;
      final importPhotos = widget.onImport;
      return Column(
        children: [
          ListTile(
            title: const CopyText('Seleccionar fotos'),
            subtitle: Text(target.name),
            leading: IconButton(
              tooltip: tr(context, 'Cancelar'),
              onPressed: _endSelection,
              icon: const Icon(Icons.arrow_back),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: importPhotos == null
                    ? null
                    : () async {
                        if (await importPhotos(target) && mounted) {
                          _endSelection();
                        }
                      },
                icon: const Icon(Icons.phone_android),
                label: const CopyText('Importar del móvil'),
              ),
              FilledButton(
                onPressed: ids.isEmpty || add == null
                    ? null
                    : () async {
                        if (await add(target, ids) && mounted) _endSelection();
                      },
                child: Text(
                  tr(context, 'Añadir selección ({n})', {'n': ids.length}),
                ),
              ),
            ],
          ),
          Expanded(
            child: _PhotoGrid(
              photos: candidates,
              favorites: const {},
              selected: ids,
              onSelect: add == null
                  ? null
                  : (photo) => setState(() {
                      if (!_picked.add(photo.id)) _picked.remove(photo.id);
                    }),
            ),
          ),
        ],
      );
    }

    Widget result;
    if (_tab == _AlbumTab.collections && selected == null) {
      result = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (collections.isEmpty) const CopyText('Todavía no hay álbumes.'),
          for (final item in collections)
            Card(
              child: ListTile(
                leading: _collectionCover(item, photos),
                title: Text(item.name),
                subtitle: Text(
                  tr(context, '{n} fotos', {
                    'n': item.photoIds.where(photos.containsKey).length,
                  }),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setState(() => _selected = item.id),
              ),
            ),
        ],
      );
    } else {
      final visible = switch (_tab) {
        _AlbumTab.photos => widget.photos,
        _AlbumTab.favorites =>
          widget.photos
              .where((photo) => organization.favorites.contains(photo.id))
              .toList(),
        _AlbumTab.collections =>
          widget.photos
              .where((photo) => selected!.photoIds.contains(photo.id))
              .toList(),
      };
      result = _PhotoGrid(
        photos: visible,
        favorites: organization.favorites,
        onRemove: widget.onRemove,
        onFavorite: widget.onFavorite,
        photoAction: widget.photoAction,
      );
    }
    final refresh = widget.onRefresh;
    return Column(
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final tab in _AlbumTab.values)
              ChoiceChip(
                selected: _tab == tab,
                label: CopyText(tab.label),
                onSelected: (_) => setState(() {
                  _tab = tab;
                  _selected = null;
                }),
              ),
          ],
        ),
        if (_tab == _AlbumTab.collections)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: selected == null
                ? Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: widget.onEdit == null
                        ? null
                        : TextButton.icon(
                            onPressed: () => widget.onEdit!(null),
                            icon: const Icon(Icons.create_new_folder_outlined),
                            label: const CopyText('Crear álbum'),
                          ),
                  )
                : ListTile(
                    leading: IconButton(
                      tooltip: tr(context, 'Volver a los álbumes'),
                      onPressed: () => setState(() => _selected = null),
                      icon: const Icon(Icons.arrow_back),
                    ),
                    title: Text(selected.name),
                    trailing: widget.onEdit == null
                        ? null
                        : PopupMenuButton<bool>(
                            tooltip: tr(context, 'Opciones del álbum'),
                            onSelected: (edit) => edit
                                ? widget.onEdit!(selected)
                                : widget.onDelete?.call(selected),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: true,
                                child: CopyText('Editar álbum'),
                              ),
                              PopupMenuItem(
                                value: false,
                                child: CopyText('Eliminar álbum'),
                              ),
                            ],
                          ),
                  ),
          ),
        if (_tab == _AlbumTab.collections &&
            selected != null &&
            widget.onAdd != null)
          TextButton.icon(
            onPressed: () => setState(() => _addingTo = selected.id),
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const CopyText('Añadir fotos'),
          ),
        Expanded(
          child:
              refresh == null ||
                  (_tab == _AlbumTab.collections && selected == null)
              ? result
              : RefreshIndicator(onRefresh: refresh, child: result),
        ),
      ],
    );
  }

  Widget _collectionCover(
    AlbumCollection item,
    Map<String, AlbumPhoto> photos,
  ) {
    final cover = item.photoIds.map((id) => photos[id]).nonNulls.firstOrNull;
    if (cover == null) return const Icon(Icons.photo_album_outlined);
    return SizedBox(
      width: 48,
      height: 48,
      child: albumImage(cover.image, fit: BoxFit.cover),
    );
  }
}

String albumPhotoTitle(BuildContext context, AlbumPhoto photo) =>
    photo.caption.isEmpty
    ? tr(context, photo.incoming ? 'Foto de tu pareja' : 'Tu foto')
    : photo.caption;

Future<void> openAlbumPhoto(
  BuildContext context,
  AlbumPhoto photo,
  Widget? action,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) => Scaffold(
      appBar: AppBar(
        title: Text(albumPhotoTitle(context, photo)),
        actions: [?action],
      ),
      body: SafeArea(
        child: SizedBox.expand(
          child: InteractiveViewer(maxScale: 4, child: albumImage(photo.image)),
        ),
      ),
    ),
  ),
);

Widget albumImage(Uint8List bytes, {BoxFit fit = BoxFit.contain}) =>
    Image.memory(
      bytes,
      fit: fit,
      errorBuilder: (_, _, _) =>
          const Center(child: Icon(Icons.broken_image_outlined)),
    );

class _PhotoGrid extends StatelessWidget {
  const _PhotoGrid({
    required this.photos,
    required this.favorites,
    this.onRemove,
    this.onFavorite,
    this.photoAction,
    this.selected,
    this.onSelect,
  });

  final List<AlbumPhoto> photos;
  final Set<String> favorites;
  final Set<String>? selected;
  final ValueChanged<AlbumPhoto>? onSelect;
  final Future<void> Function(AlbumPhoto)? onRemove;
  final Future<void> Function(AlbumPhoto, bool)? onFavorite;
  final Widget Function(AlbumPhoto)? photoAction;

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
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    InkWell(
                      onTap: selected == null
                          ? () => openAlbumPhoto(
                              context,
                              photo,
                              photoAction?.call(photo),
                            )
                          : onSelect == null
                          ? null
                          : () => onSelect!(photo),
                      child: albumImage(photo.image, fit: BoxFit.cover),
                    ),
                    if (selected != null)
                      PositionedDirectional(
                        top: 4,
                        end: 4,
                        child: Material(
                          shape: const CircleBorder(),
                          child: Checkbox(
                            value: selected!.contains(photo.id),
                            semanticLabel: albumPhotoTitle(context, photo),
                            onChanged: onSelect == null
                                ? null
                                : (_) => onSelect!(photo),
                          ),
                        ),
                      ),
                    if (onFavorite != null || favorites.contains(photo.id))
                      PositionedDirectional(
                        top: 4,
                        end: 4,
                        child: Material(
                          color: Theme.of(context).colorScheme.surface,
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: tr(
                              context,
                              favorites.contains(photo.id)
                                  ? 'Quitar de favoritos'
                                  : 'Añadir a favoritos',
                            ),
                            onPressed: onFavorite == null
                                ? null
                                : () => onFavorite!(
                                    photo,
                                    !favorites.contains(photo.id),
                                  ),
                            icon: Icon(
                              favorites.contains(photo.id)
                                  ? Icons.star
                                  : Icons.star_border,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              ListTile(
                dense: true,
                title: Text(
                  albumPhotoTitle(context, photo),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  MaterialLocalizations.of(context)
                      .formatCompactDate(photo.createdAt.toLocal()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
