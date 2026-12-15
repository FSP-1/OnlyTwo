import 'album_photo.dart';

const maxAlbumNameLength = 60;

typedef SharedAlbum = ({
  bool active,
  List<AlbumPhoto> photos,
  int pending,
  AlbumOrganization organization,
});

class AlbumCollection {
  const AlbumCollection(this.id, this.name, this.photoIds);

  factory AlbumCollection.decode(Object? stored) {
    if (stored case [String id, String name, List<Object?> photoIds]) {
      if (name.trim().isNotEmpty && photoIds.every((id) => id is String)) {
        return AlbumCollection(
          id,
          name,
          Set.unmodifiable(photoIds.cast<String>()),
        );
      }
    }
    throw const FormatException('Invalid album collection');
  }

  final String id;
  final String name;
  final Set<String> photoIds;

  List<Object> encode() => [id, name, photoIds.toList()];
}

class AlbumCollectionChange {
  const AlbumCollectionChange.rename(String this.name) : photoId = null;
  const AlbumCollectionChange.add(String this.photoId) : name = null;
  const AlbumCollectionChange.remove() : name = null, photoId = null;

  final String? name;
  final String? photoId;

  bool get removed => name == null && photoId == null;
  int get kind => photoId != null
      ? 2
      : removed
      ? 0
      : 1;
}

/// Gallery organization. The active relationship stores favorites locally and
/// derives collections from shared operations. Archives keep a read-only copy.
class AlbumOrganization {
  const AlbumOrganization({
    this.collections = const [],
    this.favorites = const {},
  });

  factory AlbumOrganization.decode(Object? stored) {
    if (stored == null) return const AlbumOrganization();
    if (stored case [List<Object?> collections, List<Object?> favorites]) {
      if (favorites.every((id) => id is String)) {
        return AlbumOrganization(
          collections: List.unmodifiable(
            collections.map(AlbumCollection.decode),
          ),
          favorites: Set.unmodifiable(favorites.cast<String>()),
        );
      }
    }
    throw const FormatException('Invalid album organization');
  }

  final List<AlbumCollection> collections;
  final Set<String> favorites;

  bool get isEmpty => collections.isEmpty && favorites.isEmpty;

  List<Object> encode() => [
    collections.map((item) => item.encode()).toList(),
    favorites.toList(),
  ];

  AlbumOrganization withFavorite(String id, bool enabled) => AlbumOrganization(
    collections: collections,
    favorites: Set.unmodifiable(
      enabled ? {...favorites, id} : favorites.difference({id}),
    ),
  );

  AlbumOrganization withoutPhoto(String id) => AlbumOrganization(
    collections: List.unmodifiable([
      for (final item in collections)
        if (item.photoIds.contains(id))
          AlbumCollection(
            item.id,
            item.name,
            Set.unmodifiable(item.photoIds.difference({id})),
          )
        else
          item,
    ]),
    favorites: Set.unmodifiable(favorites.difference({id})),
  );
}
