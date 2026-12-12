import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/appearance/appearance_settings.dart';
import 'package:onlytwo/features/appearance/onlytwo_theme.dart';
import 'package:onlytwo/features/appearance/retro_icon.dart';
import 'package:onlytwo/features/chat/chat_history.dart';
import 'package:onlytwo/features/chat/chat_message.dart';
import 'package:onlytwo/features/home/couple_home_screen.dart';
import 'package:onlytwo/features/identity/local_identity_repository.dart';

import 'private_chat_test.dart' show pair, peer;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets(
    'keeps the original couple emblem and uses pixel icons on the retro dashboard',
    (tester) async {
      await tester.runAsync(() => pair(peer('a'), peer('b')));
      final repository = peer('a');
      final home = CoupleHomeScreen(
        repository: repository,
        identity: LocalIdentityRepository(storageKey: 'identity.a'),
        onChat: () {},
        onCouple: () {},
        onCalendar: () {},
        onAlbum: () {},
        onJournal: () {},
        onTimeline: () {},
        onGoals: () {},
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildOnlyTwoTheme(
            const AppearanceSettings(),
            Brightness.light,
          ),
          home: home,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nuestro espacio'), findsOneWidget);
      expect(find.byIcon(Icons.person_rounded), findsNWidgets(2));
      expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(find.byType(RetroIcon), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildOnlyTwoTheme(
            const AppearanceSettings(style: AppearanceStyle.retro),
            Brightness.dark,
          ),
          home: home,
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Metas').hitTestable(), 160);
      final glyphs = tester
          .widgetList<RetroIcon>(find.byType(RetroIcon))
          .map((icon) => icon.glyph);
      expect(
        glyphs,
        containsAll([RetroGlyph.chat, RetroGlyph.calendar, RetroGlyph.flag]),
      );
      expect(find.byIcon(Icons.flag_outlined), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'styles both chat bubbles for Retro while keeping reactions in the footer',
    (tester) async {
      final date = DateTime(2026, 12, 12, 13);
      final history = ChatHistory(
        messages: [
          ChatMessage(
            id: 'a',
            text: 'Mensaje recibido',
            localTime: date,
            state: ChatMessageState.received,
          ),
          ChatMessage(
            id: 'b',
            text: 'Mensaje enviado',
            localTime: date,
            state: ChatMessageState.delivered,
          ),
        ],
        onReaction: (_, _) async {},
      );
      Future<void> render(AppearanceStyle style) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildOnlyTwoTheme(
              AppearanceSettings(style: style, seed: const Color(0xff28705c)),
              Brightness.light,
            ),
            home: Scaffold(body: history),
          ),
        );
        await tester.pumpAndSettle();
      }

      await render(AppearanceStyle.retro);
      final pixelBubbles = find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is ShapeDecoration &&
            (widget.decoration as ShapeDecoration).shape is PixelBorder,
      );
      expect(pixelBubbles, findsNWidgets(2));
      expect(
        tester
            .widget<Text>(find.textContaining('· Entregado'))
            .style
            ?.fontFamily,
        pixelFont,
      );
      expect(find.byTooltip('Reaccionar'), findsOneWidget);
      expect(
        tester.widget<RetroIcon>(find.byType(RetroIcon)).glyph,
        RetroGlyph.reaction,
      );
      expect(tester.takeException(), isNull);

      await render(AppearanceStyle.standard);
      expect(pixelBubbles, findsNothing);
      expect(find.byIcon(Icons.add_reaction_outlined), findsOneWidget);
    },
  );
}
