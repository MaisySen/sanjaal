import 'package:material_ui/material_ui.dart';

/// Segmented control that replaces the underlined Home sub-tabs inside the
/// header capsule. Same two destinations, same DefaultTabController; only the
/// control changes. Every option keeps a button role, its selected state and
/// its name for screen readers.
class GlassSegmentBar extends StatelessWidget implements PreferredSizeWidget {
  const GlassSegmentBar({super.key, required this.labels, required this.index, required this.onChanged});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  /// Capsule height for the current text scale. Kept under [preferredSize] so
  /// the app bar band never clips the labels.
  static double heightOf(BuildContext context) =>
      (32 * MediaQuery.textScalerOf(context).scale(1)).clamp(32.0, 38.0);

  @override
  Size get preferredSize => const Size.fromHeight(42);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final disabled = MediaQuery.of(context).disableAnimations;
    final h = heightOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
      child: SizedBox(
        height: h,
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: dark ? .30 : .05),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: (dark ? Colors.white : Colors.black).withValues(alpha: .05),
              width: .5,
            ),
          ),
          child: Row(children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(child: Semantics(
                button: true,
                selected: i == index,
                label: labels[i],
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: i == index ? null : () => onChanged(i),
                  child: AnimatedContainer(
                    duration: disabled ? Duration.zero : const Duration(milliseconds: 150),
                    curve: Curves.easeOut,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == index
                          ? (dark ? Colors.white.withValues(alpha: .10) : Colors.white.withValues(alpha: .92))
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: i == index
                          ? [BoxShadow(color: Colors.black.withValues(alpha: dark ? .35 : .10), blurRadius: 6, offset: const Offset(0, 2))]
                          : null,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.1,
                          letterSpacing: -.1,
                          fontWeight: i == index ? FontWeight.w700 : FontWeight.w500,
                          color: i == index ? scheme.onSurface : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              )),
          ]),
        ),
      ),
    );
  }
}
