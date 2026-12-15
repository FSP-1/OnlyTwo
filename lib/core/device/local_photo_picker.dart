import 'package:flutter/services.dart';

class LocalPhotoPicker {
  static const channel = MethodChannel('onlytwo/album_picker');

  static Future<Uint8List?> pick() => channel.invokeMethod<Uint8List>('pick');

  static Future<List<Uint8List>> pickMultiple() async =>
      await channel.invokeListMethod<Uint8List>('pickMultiple') ?? const [];
}
