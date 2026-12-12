import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onlytwo/features/appearance/appearance_screen.dart';
import 'package:onlytwo/features/appearance/appearance_settings.dart';
import 'package:onlytwo/features/appearance/onlytwo_theme.dart';
import 'package:onlytwo/main.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('builds every style from the same color in both modes', () {
    const seed = Color(0xff3d6a53);
    for (final brightness in Brightness.values) {
      final reference = buildOnlyTwoTheme(
        const AppearanceSettings(seed: seed),
        brightness,
      );
      for (final style in AppearanceStyle.values) {
        final theme = buildOnlyTwoTheme(
          AppearanceSettings(seed: seed, style: style),
          brightness,
        );
        expect(theme.brightness, brightness);
        expect(theme.colorScheme.primary, reference.colorScheme.primary);
        expect(theme.extension<VisualStyle>()!.style, style);
        if (style == AppearanceStyle.retro) {
          expect(theme.textTheme.titleLarge?.fontFamily, pixelFont);
          expect(theme.cardTheme.shape, isA<PixelBorder>());
        }
        if (style == AppearanceStyle.soft) {
          expect(theme.cardTheme.elevation, greaterThan(0));
          expect(theme.cardTheme.shape, isA<RoundedRectangleBorder>());
        }
      }
    }
  });

  test('persists style, seed and brightness independently', () async {
    final first = AppearanceController();
    final restored = AppearanceController();
    addTearDown(first.dispose);
    addTearDown(restored.dispose);
    await first.save(
      const AppearanceSettings(
        style: AppearanceStyle.soft,
        mode: ThemeMode.light,
        seed: Color(0xff125a9d),
      ),
    );
    await first.save(first.settings.copyWith(mode: ThemeMode.dark));
    await restored.ready;
    expect(restored.settings.style, AppearanceStyle.soft);
    expect(restored.settings.mode, ThemeMode.dark);
    expect(restored.settings.seed.toARGB32(), 0xff125a9d);
    expect(
      AppearanceSettings.decode('desconocido').style,
      AppearanceStyle.standard,
    );
  });

  testWidgets(
    'changes style, palette and mode from Ajustes and shows the supplied icon',
    (tester) async {
      tester.view.physicalSize = const Size(385, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const OnlyTwoApp());
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<Image>(find.byType(Image))
            .any(
              (widget) =>
                  widget.image is AssetImage &&
                  (widget.image as AssetImage).assetName == brandIconAsset,
            ),
        isTrue,
      );
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      final appearance = find.text('Apariencia');
      await tester.scrollUntilVisible(
        appearance,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(appearance);
      await tester.pumpAndSettle();

      Future<void> tapVisible(Finder finder) async {
        await tester.scrollUntilVisible(
          finder,
          100,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      ThemeData visibleTheme() =>
          Theme.of(tester.element(find.byType(AppearanceScreen)));
      await tapVisible(find.byKey(const ValueKey(AppearanceStyle.retro)));
      expect(
        visibleTheme().extension<VisualStyle>()!.style,
        AppearanceStyle.retro,
      );
      expect(visibleTheme().textTheme.titleLarge?.fontFamily, pixelFont);
      expect(tester.takeException(), isNull);
      await tapVisible(find.text('Oscuro'));
      expect(visibleTheme().brightness, Brightness.dark);
      await tapVisible(find.text('Color personalizado'));
      await tester.enterText(find.byType(TextField), '148451');
      await tester.pump();
      await tester.tap(find.text('Aplicar color'));
      await tester.pumpAndSettle();
      final expected = buildOnlyTwoTheme(
        const AppearanceSettings(seed: Color(0xff148451)),
        Brightness.dark,
      );
      expect(visibleTheme().colorScheme.primary, expected.colorScheme.primary);
      await tapVisible(find.byKey(const ValueKey(AppearanceStyle.soft)));
      expect(
        visibleTheme().extension<VisualStyle>()!.style,
        AppearanceStyle.soft,
      );
      expect(visibleTheme().brightness, Brightness.dark);
      expect(visibleTheme().colorScheme.primary, expected.colorScheme.primary);
      expect(tester.takeException(), isNull);
    },
  );
}
