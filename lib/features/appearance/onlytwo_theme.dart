import 'dart:math' as math;

// nes_ui uses Flutter's native Theme, independently of material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as native;
import 'package:material_ui/material_ui.dart';
import 'package:nes_ui/nes_ui.dart' as nes;

import 'appearance_settings.dart';

const pixelFont = 'Press Start 2P';

class VisualStyle extends ThemeExtension<VisualStyle> {
  const VisualStyle(this.style);
  final AppearanceStyle style;

  static AppearanceStyle of(BuildContext context) =>
      Theme.of(context).extension<VisualStyle>()?.style ??
      AppearanceStyle.standard;

  @override
  VisualStyle copyWith({AppearanceStyle? style}) =>
      VisualStyle(style ?? this.style);

  @override
  VisualStyle lerp(covariant VisualStyle? other, double t) =>
      t < .5 ? this : other ?? this;
}

ThemeData buildOnlyTwoTheme(
  AppearanceSettings settings,
  Brightness brightness,
) {
  final colors = ColorScheme.fromSeed(
    seedColor: settings.seed,
    brightness: brightness,
  );
  final base = ThemeData(
    colorScheme: colors,
    extensions: [VisualStyle(settings.style)],
  );
  if (settings.style == AppearanceStyle.standard) return base;

  final retro = settings.style == AppearanceStyle.retro;
  final shape = retro
      ? PixelBorder(side: BorderSide(color: colors.outline, width: 2))
      : RoundedRectangleBorder(borderRadius: BorderRadius.circular(22));
  final outline = retro
      ? PixelBorder(side: BorderSide(color: colors.outline, width: 2))
      : shape;
  final text = base.textTheme;
  return base.copyWith(
    textTheme: retro
        ? text.copyWith(
            headlineMedium: text.headlineMedium?.copyWith(
              fontFamily: pixelFont,
              fontSize: 17,
              height: 1.65,
            ),
            headlineSmall: text.headlineSmall?.copyWith(
              fontFamily: pixelFont,
              fontSize: 13,
              height: 1.65,
            ),
            titleLarge: text.titleLarge?.copyWith(
              fontFamily: pixelFont,
              fontSize: 15,
              height: 1.55,
            ),
            titleMedium: text.titleMedium?.copyWith(
              fontFamily: pixelFont,
              fontSize: 11,
              height: 1.6,
            ),
          )
        : text,
    appBarTheme: AppBarThemeData(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
    ),
    cardTheme: CardThemeData(
      shape: shape,
      color: retro ? colors.surface : colors.surfaceContainerLow,
      elevation: retro ? 0 : 4,
      shadowColor: colors.shadow.withValues(alpha: .24),
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: DialogThemeData(shape: shape),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        elevation: retro ? 0 : 4,
        shadowColor: colors.shadow.withValues(alpha: .35),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: outline,
        side: BorderSide(color: colors.outline, width: retro ? 2 : 1),
        backgroundColor: retro ? null : colors.surfaceContainerLow,
        elevation: retro ? 0 : 2,
        shadowColor: colors.shadow.withValues(alpha: .30),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.surfaceContainer,
      indicatorShape: shape,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: colors.surfaceContainerLow,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(retro ? 0 : 16),
      ),
    ),
  );
}

class AppearancePanel extends StatelessWidget {
  const AppearancePanel({
    super.key,
    required this.child,
    this.featured = false,
    this.featuredGradient,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  final Widget child;
  final bool featured;
  final Gradient? featuredGradient;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final style = VisualStyle.of(context);
    final background = featured
        ? colors.surfaceContainerHigh
        : colors.surfaceContainerLowest;
    final content = Padding(padding: padding, child: child);
    final interactive = onTap == null
        ? content
        : Material(
            color: Colors.transparent,
            child: InkWell(onTap: onTap, child: content),
          );
    if (style == AppearanceStyle.retro) {
      final material = native.ThemeData(
        colorScheme: native.ColorScheme.fromSeed(
          seedColor: colors.primary,
          brightness: colors.brightness,
        ),
        fontFamily: pixelFont,
      );
      return native.Theme(
        data: nes.flutterNesTheme(
          brightness: colors.brightness,
          primaryColor: colors.primary,
          textTheme: material.textTheme,
          nesTheme: const nes.NesTheme(pixelSize: 2),
        ),
        child: nes.NesContainer(
          backgroundColor: background,
          borderColor: colors.outline,
          padding: const EdgeInsets.all(3),
          child: interactive,
        ),
      );
    }
    final radius = BorderRadius.circular(featured ? 28 : 20);
    final soft = style == AppearanceStyle.soft;
    final light = colors.brightness == Brightness.light;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        gradient:
            featuredGradient ??
            (featured
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [colors.primaryContainer, background],
                  )
                : null),
        borderRadius: radius,
        border: Border.all(color: colors.outlineVariant),
        boxShadow: soft
            ? [
                BoxShadow(
                  color: colors.shadow.withValues(alpha: light ? .19 : .48),
                  offset: const Offset(5, 6),
                  blurRadius: 13,
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: light ? .78 : .12),
                  offset: const Offset(-4, -4),
                  blurRadius: 12,
                ),
              ]
            : null,
      ),
      child: ClipRRect(borderRadius: radius, child: interactive),
    );
  }
}

class PixelBorder extends OutlinedBorder {
  const PixelBorder({super.side});

  @override
  PixelBorder copyWith({BorderSide? side}) =>
      PixelBorder(side: side ?? this.side);

  @override
  PixelBorder scale(double t) => PixelBorder(side: side.scale(t));

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final step = math.min(3.0, rect.shortestSide / 4);
    final Rect(:left, :right, :top, :bottom) = rect;
    return Path()
      ..moveTo(left + 2 * step, top)
      ..lineTo(right - 2 * step, top)
      ..lineTo(right - 2 * step, top + step)
      ..lineTo(right - step, top + step)
      ..lineTo(right - step, top + 2 * step)
      ..lineTo(right, top + 2 * step)
      ..lineTo(right, bottom - 2 * step)
      ..lineTo(right - step, bottom - 2 * step)
      ..lineTo(right - step, bottom - step)
      ..lineTo(right - 2 * step, bottom - step)
      ..lineTo(right - 2 * step, bottom)
      ..lineTo(left + 2 * step, bottom)
      ..lineTo(left + 2 * step, bottom - step)
      ..lineTo(left + step, bottom - step)
      ..lineTo(left + step, bottom - 2 * step)
      ..lineTo(left, bottom - 2 * step)
      ..lineTo(left, top + 2 * step)
      ..lineTo(left + step, top + 2 * step)
      ..lineTo(left + step, top + step)
      ..lineTo(left + 2 * step, top + step)
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect.deflate(side.width), textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || rect.isEmpty) return;
    canvas.drawPath(getOuterPath(rect.deflate(side.width / 2)), side.toPaint());
  }
}
