import 'dart:convert';
import 'dart:typed_data';

const maxAlbumImageBytes = 24 * 1024;
const maxAlbumEdge = 320;
const maxAlbumCaptionBytes = 80;
const albumPartBytes = 440;
const _photoHeaderBytes = 9;
const maxAlbumParts =
    (maxAlbumImageBytes +
        maxAlbumCaptionBytes +
        _photoHeaderBytes +
        albumPartBytes -
        1) ~/
    albumPartBytes;

class AlbumPhoto {
  const AlbumPhoto({
    required this.id,
    required this.image,
    required this.caption,
    required this.createdAt,
    required this.incoming,
  });

  factory AlbumPhoto.restore(Object? encoded) {
    if (encoded case [String id, String blob, bool incoming]) {
      final photo = AlbumPhoto.decode(
        id,
        base64Decode(blob),
        incoming: incoming,
      );
      if (photo != null) return photo;
    }
    throw const FormatException('Invalid archived photo');
  }

  final String id;
  final Uint8List image;
  final String caption;
  final DateTime createdAt;
  final bool incoming;

  static bool supportsImage(List<int> bytes) {
    if (bytes.length < 20 ||
        bytes.length > maxAlbumImageBytes ||
        bytes[0] != 0xff ||
        bytes[1] != 0xd8 ||
        bytes[bytes.length - 2] != 0xff ||
        bytes.last != 0xd9) {
      return false;
    }
    var cursor = 2;
    while (cursor + 3 < bytes.length) {
      if (bytes[cursor++] != 0xff) return false;
      while (cursor < bytes.length && bytes[cursor] == 0xff) {
        cursor++;
      }
      if (cursor + 2 >= bytes.length) return false;
      final marker = bytes[cursor++];
      if (marker == 0xda || marker == 0xd9) return false;
      final length = (bytes[cursor] << 8) | bytes[cursor + 1];
      if (length < 2 || cursor + length > bytes.length) return false;
      if (marker == 0xc0 || marker == 0xc1 || marker == 0xc2) {
        if (length < 8) return false;
        final height = (bytes[cursor + 3] << 8) | bytes[cursor + 4];
        final width = (bytes[cursor + 5] << 8) | bytes[cursor + 6];
        return width > 0 &&
            height > 0 &&
            width <= maxAlbumEdge &&
            height <= maxAlbumEdge;
      }
      cursor += length;
    }
    return false;
  }

  static AlbumPhoto? decode(
    String id,
    List<int> blob, {
    required bool incoming,
  }) {
    if (blob.length <= _photoHeaderBytes ||
        blob.length >
            maxAlbumImageBytes + maxAlbumCaptionBytes + _photoHeaderBytes) {
      return null;
    }
    final captionLength = blob[8];
    final imageStart = _photoHeaderBytes + captionLength;
    if (captionLength > maxAlbumCaptionBytes || imageStart >= blob.length) {
      return null;
    }
    final bytes = Uint8List.fromList(blob);
    final image = Uint8List.sublistView(bytes, imageStart);
    final millis = ByteData.sublistView(bytes).getInt64(0);
    if (!supportsImage(image) || millis < 0 || millis > 253402300799999) {
      return null;
    }
    try {
      return AlbumPhoto(
        id: id,
        image: image,
        caption: utf8.decode(bytes.sublist(_photoHeaderBytes, imageStart)),
        createdAt: DateTime.fromMillisecondsSinceEpoch(millis),
        incoming: incoming,
      );
    } on FormatException {
      return null;
    }
  }

  Uint8List encode() {
    final text = utf8.encode(caption);
    final start = _photoHeaderBytes + text.length;
    final blob = Uint8List(start + image.length);
    ByteData.sublistView(blob).setInt64(0, createdAt.millisecondsSinceEpoch);
    blob[8] = text.length;
    blob.setRange(_photoHeaderBytes, start, text);
    blob.setRange(start, blob.length, image);
    return blob;
  }

  List<Object> stored() => [id, base64Encode(encode()), incoming];
}

class AlbumPart {
  const AlbumPart({
    required this.index,
    required this.total,
    required this.bytes,
  });

  final int index;
  final int total;
  final List<int> bytes;

  static AlbumPart? decode(int index, int total, List<int> bytes) {
    if (total < 1 ||
        total > maxAlbumParts ||
        index < 0 ||
        index >= total ||
        bytes.isEmpty ||
        bytes.length > albumPartBytes ||
        (index < total - 1 && bytes.length != albumPartBytes)) {
      return null;
    }
    return AlbumPart(index: index, total: total, bytes: bytes);
  }
}
