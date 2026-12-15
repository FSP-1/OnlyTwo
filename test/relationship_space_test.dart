import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/relationship/relationship_space.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets(
    'edits the existing anniversary from Us and preserves pairing date',
    (tester) async {
      await tester.runAsync(() async {
        final a = peer('a');
        await pair(a, peer('b'));
        await a.saveAnniversary(DateTime.utc(2020, 12, 10));
      });

      await tester.pumpWidget(
        MaterialApp(home: RelationshipSpace(repository: peer('a'))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nosotros'), findsOneWidget);
      final linkedDate = find.text('Fecha de vinculación de los móviles');
      expect(linkedDate, findsOneWidget);
      final linkedTile = find.ancestor(
        of: linkedDate,
        matching: find.byType(ListTile),
      );
      final originalLabel =
          (tester.widget<ListTile>(linkedTile).subtitle! as Text).data;

      await tester.tap(find.text('Fecha de inicio de la relación'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('11'));
      final dialog = find.byType(DatePickerDialog);
      final ok = MaterialLocalizations.of(tester.element(dialog)).okButtonLabel;
      await tester.tap(find.text(ok));
      await tester.pumpAndSettle();

      expect(
        (tester.widget<ListTile>(linkedTile).subtitle! as Text).data,
        originalLabel,
      );
      await tester.runAsync(() async {
        final sender = peer('a');
        final updated = await sender.loadCalendar();
        expect(updated.events.single.details.day, DateTime.utc(2020, 12, 11));
        final activity = await sender.loadCoupleActivity();
        final pending = activity.own.values.singleWhere(
          (entry) => entry.event.isCalendar,
        );
        final frame = await sender.prepareCoupleRetry(
          ChatTransport.wifiDirect,
          pending.event.id,
          incoming: false,
        );
        expect(frame, isNotNull);
        final receiver = peer('b');
        expect(
          await receiver.acceptChatMessage(ChatTransport.wifiDirect, frame!),
          isTrue,
        );
        expect(
          (await receiver.loadCalendar()).events.single.details.day,
          DateTime.utc(2020, 12, 11),
        );
      });
    },
  );
}
