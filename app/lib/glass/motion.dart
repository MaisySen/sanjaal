import 'package:material_ui/material_ui.dart';

/// Motion tokens for the glass shell.
///
/// One table, no per-screen values. The numbers follow the Liquid Glass
/// specification's motion tokens (press, icon press, disclosure, stage,
/// numeric spring) mapped onto Sanjaal's existing 150 ms / 250 ms rhythm, so a
/// tap, a segment change and a sheet all move at the same measured pace the
/// rest of the app already uses.
///
/// Reduce-motion is not a separate animation set: every duration and scale here
/// collapses to zero or one when the platform asks for reduced motion.
class SanjaalMotion {
  const SanjaalMotion._();

  /// Colour, opacity and label fades. The app's existing micro-transition.
  static const Duration micro = Duration(milliseconds: 150);

  /// Press feedback on a glass control (scale [pressScale]).
  static const Duration press = Duration(milliseconds: 90);

  /// Press feedback on an icon-only control (scale [iconPressScale]).
  static const Duration iconPress = Duration(milliseconds: 80);

  /// A control that opens or reveals something (segment thumb, disclosure).
  static const Duration disclosure = Duration(milliseconds: 240);

  /// A sheet or the nav morph.
  static const Duration sheet = Duration(milliseconds: 250);

  /// A whole-surface change, such as a route transition.
  static const Duration stage = Duration(milliseconds: 380);

  /// Default easing for colour and press.
  static const Curve standard = Curves.easeOut;

  /// Easing for anything that changes shape or reveals content.
  static const Curve emphasized = Cubic(0.22, 1, 0.36, 1);

  static const double pressScale = .985;
  static const double iconPressScale = .96;

  /// Spring parameters for a number that rolls (wallet balance, counters).
  /// response 0.28 s, damping fraction 0.84, as the spec's numeric spring.
  static const double numericResponse = .28;
  static const double numericDampingFraction = .84;

  /// Duration honouring the platform's reduced-motion setting.
  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.of(context).disableAnimations ? Duration.zero : duration;

  /// Scale honouring the platform's reduced-motion setting.
  static double scaleOf(BuildContext context, double scale) =>
      MediaQuery.of(context).disableAnimations ? 1 : scale;
}
