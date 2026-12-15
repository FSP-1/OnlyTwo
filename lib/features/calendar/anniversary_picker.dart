import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

Future<DateTime?> pickAnniversaryDate(
  BuildContext context,
  DateTime day, {
  String label = 'Fecha de aniversario',
}) {
  final first = DateTime(1900);
  final date = DateTime(day.year, day.month, day.day);
  return showDatePicker(
    context: context,
    initialDate: date.isBefore(first) ? first : date,
    firstDate: first,
    lastDate: DateTime(9999, 12, 31),
    helpText: tr(context, label),
  );
}
