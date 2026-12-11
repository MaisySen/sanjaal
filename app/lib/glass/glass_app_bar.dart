import 'package:material_ui/material_ui.dart';
import 'glass_surface.dart';

/// Floating glass shell drawn behind every app bar.
///
/// The bar itself is transparent and the capsule is painted inside the app bar
/// band, so every screen keeps its existing layout, safe area and scroll
/// behaviour while the shell reads as one floating lens. Content does not
/// scroll under the capsule yet: that needs a real-device check, so this stays
/// a shell-only change.
class GlassHeaderShell extends StatelessWidget {
  const GlassHeaderShell({super.key});
  static const double horizontal = 8;
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontal),
        child: GlassSurface(
          radius: 24,
          blur: 30,
          singleRim: true,
          atmosphere: true,
          child: SizedBox.expand(),
        ),
      );
}

/// PR1's shared glass header, retaining AppBar navigation and accessibility.
class ReviewedAppBar extends AppBar {
  ReviewedAppBar({
    Key? key,
    Widget? title,
    Widget? leading,
    List<Widget>? actions,
    PreferredSizeWidget? bottom,
    bool? centerTitle,
    double? toolbarHeight,
    bool? automaticallyImplyLeading,
    double? titleSpacing,
  }) : super(
          key: key,
          title: title,
          leading: leading,
          actions: actions,
          bottom: bottom,
          centerTitle: centerTitle,
          toolbarHeight: toolbarHeight,
          // AppBar's own default is true; keep the wrapper nullable and pass it through.
          automaticallyImplyLeading: automaticallyImplyLeading ?? true,
          titleSpacing: titleSpacing,
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          flexibleSpace: const GlassHeaderShell(),
        );
}

/// Fixed short underline from PR1. TabBar still owns focus, swipe and semantics.
class PRSegmentIndicator extends Decoration {
  const PRSegmentIndicator(this.color);
  final Color color;
  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _SegmentPainter(color);
}
class _SegmentPainter extends BoxPainter {
  _SegmentPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration config) {
    final size = config.size;
    if (size == null) return;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(offset.dx + (size.width - 28) / 2, offset.dy + size.height - 4, 28, 3), const Radius.circular(999)), Paint()..color = color);
  }
}
