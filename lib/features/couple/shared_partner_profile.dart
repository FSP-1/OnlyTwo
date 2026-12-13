import 'dart:convert';
import 'dart:typed_data';

import '../album/album_photo.dart';
import '../identity/local_identity_repository.dart';

class SharedPartnerProfile {
  const SharedPartnerProfile(this.name, this.photo);

  final String name;
  final Uint8List? photo;

  Uint8List encode() {
    final text = utf8.encode(name);
    return Uint8List.fromList([text.length, ...text, ...?photo]);
  }

  static SharedPartnerProfile? assemble(List<AlbumPart> parts) {
    if (parts.isEmpty || parts.length != parts.first.total) return null;
    final ordered = [...parts]..sort((a, b) => a.index.compareTo(b.index));
    for (final (index, part) in ordered.indexed) {
      if (part.index != index || part.total != parts.length) return null;
    }
    final bytes = Uint8List.fromList([
      for (final part in ordered) ...part.bytes,
    ]);
    final end = bytes.first + 1;
    if (end > bytes.length) return null;
    try {
      final name = utf8.decode(bytes.sublist(1, end));
      if (!LocalProfile.isValidName(name)) return null;
      final photo = end == bytes.length
          ? null
          : Uint8List.sublistView(bytes, end);
      if (photo != null && !AlbumPhoto.supportsImage(photo)) return null;
      return SharedPartnerProfile(name, photo);
    } on FormatException {
      return null;
    }
  }
}
