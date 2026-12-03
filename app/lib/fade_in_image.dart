import 'package:material_ui/material_ui.dart';
import 'ui.dart' show kMotionMicro, kCurveMicro;

/// Premium media reveal: images fade in over [kMotionMicro] once their first
/// frame decodes instead of popping in abruptly. Frames that were already in
/// the image cache (wasSynchronouslyLoaded) and reduced-motion/high-contrast
/// users get the image instantly, with no animation and no extra frames.
///
/// Use as an [Image.frameBuilder]: when `frame == null` the caller's
/// placeholder is shown unchanged; once the first frame arrives the image
/// fades in. Scrolling away and back does not re-fade because cached frames
/// arrive synchronously.
ImageFrameBuilder mediaFadeInBuilder(Widget placeholder) {
  return (context, child, frame, wasSynchronouslyLoaded) {
    if (frame == null) return placeholder;
    if (wasSynchronouslyLoaded) return child;
    return _FadeInOnce(child: child);
  };
}

class _FadeInOnce extends StatefulWidget {
  const _FadeInOnce({required this.child});
  final Widget child;
  @override
  State<_FadeInOnce> createState() => _FadeInOnceState();
}

class _FadeInOnceState extends State<_FadeInOnce> with SingleTickerProviderStateMixin {
  late final AnimationController controller;
  late final Animation<double> opacity;

  @override
  void initState() {
    super.initState();
    controller = AnimationController(vsync: this, duration: kMotionMicro);
    opacity = CurvedAnimation(parent: controller, curve: kCurveMicro);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) || MediaQuery.highContrastOf(context)) {
      controller.value = 1;
    } else if (controller.status == AnimationStatus.dismissed) {
      controller.forward();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: opacity, child: widget.child);
}
