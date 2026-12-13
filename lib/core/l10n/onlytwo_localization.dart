import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

class LanguagePreference extends ValueNotifier<Locale> {
  LanguagePreference() : super(const Locale('es', 'ES'));

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );
  static const _key = 'onlytwo.language';

  Future<void> load() async {
    try {
      final saved = await _storage.read(key: _key);
      if (!_closed && saved == 'en') value = const Locale('en', 'US');
    } catch (_) {
      // Spanish remains available if settings cannot be read.
    }
  }

  Future<void> select(String language) async {
    await _storage.write(key: _key, value: language);
    if (!_closed) {
      value = language == 'en'
          ? const Locale('en', 'US')
          : const Locale('es', 'ES');
    }
  }

  bool _closed = false;
  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}

class OnlyTwoLocalization {
  const OnlyTwoLocalization(this.messages);
  final Map<String, String> messages;
  static const delegate = _OnlyTwoDelegate();
}

class _OnlyTwoDelegate extends LocalizationsDelegate<OnlyTwoLocalization> {
  const _OnlyTwoDelegate();

  @override
  bool isSupported(Locale locale) => ['es', 'en'].contains(locale.languageCode);

  @override
  Future<OnlyTwoLocalization> load(Locale locale) async {
    if (locale.languageCode == 'es') return const OnlyTwoLocalization({});
    final file = await rootBundle.loadString('assets/i18n/onlytwo_en.json');
    final map = (jsonDecode(file) as Map<String, dynamic>)
        .cast<String, String>();
    return OnlyTwoLocalization(map);
  }

  @override
  bool shouldReload(_OnlyTwoDelegate old) => false;
}

String tr(
  BuildContext context,
  String source, [
  Map<String, Object> values = const {},
]) {
  final messages = Localizations.of<OnlyTwoLocalization>(
    context,
    OnlyTwoLocalization,
  )?.messages;
  final translated = messages?[source] ?? source;
  return values.entries.fold(
    translated,
    (text, entry) => text.replaceAll('{${entry.key}}', entry.value.toString()),
  );
}

class CopyText extends StatelessWidget {
  const CopyText(
    this.source, {
    super.key,
    this.style,
    this.textAlign,
    this.overflow,
    this.maxLines,
  });
  final String source;
  final TextStyle? style;
  final TextAlign? textAlign;
  final TextOverflow? overflow;
  final int? maxLines;
  @override
  Widget build(BuildContext context) => Text(
    tr(context, source),
    style: style,
    textAlign: textAlign,
    overflow: overflow,
    maxLines: maxLines,
  );
}
