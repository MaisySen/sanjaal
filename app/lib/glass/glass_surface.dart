import 'dart:ui';
import 'glass_settings.dart';
import 'refractive_glass.dart';

import 'package:material_ui/material_ui.dart';

/// Reviewed material port from PR1. Tint and optical highlights are separate
/// paint layers. Opaque controls can use the same shape without blur.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.radius = 20,
    this.tint,
    this.opacity,
    this.minOpacity,
    this.blur = 12,
    this.opaque = false,
    this.refractive = false,
  });
  final Widget child;
  final double radius, blur;
  final double? opacity, minOpacity;
  final Color? tint;
  final bool opaque, refractive;
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: glassSettings, builder: (context, _) {
    final scheme = Theme.of(context).colorScheme;
    final reduced =
        opaque || glassSettings.reduced ||
        MediaQuery.highContrastOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    final shape = BorderRadius.circular(radius);
    final base = tint ?? scheme.surface;
    final floor = minOpacity ?? (scheme.brightness == Brightness.light ? .55 : .70);
    final effectiveOpacity = (opacity ?? floor + (.92 - floor) * glassSettings.transparency).clamp(floor, 1.0);
    final floating = radius > 0;
    final dark = scheme.brightness == Brightness.dark;
    final body = ClipRRect(
      borderRadius: shape,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(
            child: reduced
                ? ColoredBox(color: base)
                : RefractiveGlass(
                    enabled: refractive,
                    radius: radius,
                    fallback: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                    child: ColoredBox(
                      color: base.withValues(alpha: effectiveOpacity),
                    ),
                  ),
          ),
          if (!reduced && radius > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: scheme.brightness == Brightness.light ? .10 : .04),
                        Colors.transparent,
                        Colors.black.withValues(alpha: scheme.brightness == Brightness.light ? .05 : 0),
                      ],
                      stops: const [0, .35, 1],
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                // Full-bleed headers (radius 0) get one bottom hairline, not a box.
                decoration: BoxDecoration(
                  borderRadius: shape,
                  border: radius == 0
                      ? Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: .7), width: .5))
                      : Border.all(color: scheme.outlineVariant),
                ),
              ),
            ),
          ),
          if (!reduced && radius > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.all(1),
                  // Inner rim: a second hairline just inside the outline. The
                  // top-left catch light and bottom shade together read as the
                  // edge of a glass lens rather than a flat tinted panel.
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(radius > 1 ? radius - 1 : 0),
                      border: Border.all(color: Colors.white.withValues(alpha: dark ? .10 : .22), width: 1),
                    ),
                  ),
                ),
              ),
            ),
          if (!reduced && radius > 0)
            Positioned(top: 0, left: radius * .5, right: radius * .5, height: 1,
              child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.transparent, Colors.white.withValues(alpha: .7), Colors.transparent]))))),
          Theme(data: Theme.of(context).copyWith(colorScheme: scheme.copyWith(onSurfaceVariant: scheme.onSurface)),
            child: DefaultTextStyle.merge(style: TextStyle(color: scheme.onSurface), child: IconTheme.merge(data: IconThemeData(color: scheme.onSurface), child: child))),
        ],
      ),
    );
    if (!floating || reduced) return body;
    // Floating glass casts one soft ambient shadow so the lens lifts off the
    // content scrolling beneath it. Kept deliberately subtle; the blur and
    // rims carry the effect, not the shadow. Reduced-transparency/high-contrast
    // surfaces stay fully flat.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .35 : .12), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: body,
    );
  });
}
