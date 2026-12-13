import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'ph.dart';
import 'glass/glass_surface.dart';
import 'glass/glass_settings.dart';
import 'glass/motion.dart';

class NavItem {
  const NavItem(this.label, this.icon, this.selectedIcon, {this.badge = 0});
  final String label;
  final String icon;
  final String selectedIcon;
  final int badge;
}

/// Floating bar. Content scrolls under it (the Scaffold uses extendBody), the bar blurs
/// what is behind it. With Reduce Transparency on, it falls back to a solid surface.
///
/// Only the selected tab shows its label, so the bar carries five icons and one
/// word. Every tab keeps its accessible name, its button role and its selected
/// state whether or not the label is drawn.
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({super.key, required this.items, required this.index, required this.onSelected, this.compact = false, this.immersive = false, this.onTouch});
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelected;
  final bool compact, immersive;
  final VoidCallback? onTouch;

  static bool _largeText(BuildContext context) => MediaQuery.textScalerOf(context).scale(12) > 15;

  /// Room a badge gets above the icons so it can never touch the capsule rim.
  /// At normal text the badge keeps its seat on the icon's corner and the bar
  /// gains this much headroom; at large text it gets a band of its own.
  ///
  /// Both are reserved whether or not a count exists. Reserving them only when a
  /// badge was present made the bar grow 16 dp at normal text and 34 dp at large
  /// text the moment a message arrived, which reflowed the list under it. One
  /// height per text scale is worth the empty space.
  static const double _badgeHeadroom = 16;
  static const double _badgeBand = 34;

  /// The count stops growing past this factor. A badge is a count, not body
  /// copy, and letting it scale to 1.8x is what made it fill the whole band.
  static const double _badgeScaleCap = 1.3;

  static double _badgeRoom(BuildContext context) => _largeText(context) ? _badgeBand : _badgeHeadroom;

  /// Height the capsule needs for icons plus the selected label at this text scale,
  /// plus badge room, which is always included so the height never depends on state.
  static double _barHeight(BuildContext context) =>
      (_largeText(context) ? 74.0 : 58.0) + _badgeRoom(context);

  /// Space content must leave so nothing hides behind the floating bar: the
  /// capsule, its 8 px lift, a 16 px gap, and the system bottom inset. It always
  /// includes badge room, since an unread count can appear at any time without
  /// the page rebuilding its padding.
  static double contentInset(BuildContext context) =>
      _barHeight(context) + 8 + 16 + MediaQuery.viewPaddingOf(context).bottom;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: glassSettings, builder: (context, _) {
    final parentTheme = Theme.of(context);
    final scheme = immersive ? parentTheme.colorScheme.copyWith(brightness: Brightness.dark, primary: const Color(0xFFFF5468), surface: const Color(0xFF101114), onSurface: Colors.white, onSurfaceVariant: Colors.white70, surfaceContainerHighest: Colors.white, outlineVariant: Colors.white24) : parentTheme.colorScheme;
    final largeText = _largeText(context);
    final collapsed = compact && !MediaQuery.of(context).accessibleNavigation && !largeText;
    // Large text gives the badge its own band above the icons; at normal text it
    // keeps Material's corner placement on the icon, inside the headroom above.
    // The band is reserved at large text whether or not a count exists, so the
    // bar's height never depends on state.
    final badgeBand = largeText;
    final bar = AnimatedContainer(
      duration: largeText ? Duration.zero : SanjaalMotion.of(context, SanjaalMotion.micro),
      height: collapsed ? 50 : _barHeight(context),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: scheme.brightness == Brightness.dark ? .38 : .30),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white.withValues(alpha: scheme.brightness == Brightness.dark ? .14 : .55), width: .5),
      ),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Row(children: [
        for (var i = 0; i < items.length; i++)
          Expanded(child: _Item(item: items[i], compact: collapsed, badgeBand: badgeBand, selected: i == index, onTap: () => onSelected(i))),
      ])),
    );
    return Theme(data: parentTheme.copyWith(colorScheme: scheme), child: SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: LayoutBuilder(builder: (context, bounds) {
        // Keep PR1's five destinations, without shrinking touch
        // targets when the capsule compacts on a narrow phone. SafeArea has
        // already removed horizontal system insets from these constraints.
        final preferredMargin = collapsed ? 26.0 : 14.0;
        final minimumWidth = items.length * 48.0 + 14.0;
        final margin = ((bounds.maxWidth - minimumWidth) / 2).clamp(0.0, preferredMargin);
        return Listener(
        onPointerDown: (_) => onTouch?.call(),
        child: Padding(
        padding: EdgeInsets.fromLTRB(margin, 0, margin, 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: GlassSurface(refractive: true, radius: 26, blur: 30, minOpacity: .10, opacity: .22 + .26 * glassSettings.transparency, singleRim: true, atmosphere: true, child: bar),
        ),
      ));
      }),
    ));
  });
}

class _Item extends StatelessWidget {
  const _Item({required this.item, required this.selected, required this.onTap, required this.compact, required this.badgeBand});
  final bool compact, badgeBand;
  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // v4: active tab is foreground with a small accent dot beneath; no pill fill.
    final color = selected ? scheme.onSurface : scheme.onSurfaceVariant;
    Widget icon = Stack(children: [
      Transform.translate(offset: const Offset(0, 1), child: Opacity(opacity: .45, child: PhIcon(selected ? item.selectedIcon : item.icon, size: 26, color: scheme.brightness == Brightness.light ? Colors.white : Colors.black))),
      PhIcon(selected ? item.selectedIcon : item.icon, size: 26, color: color),
    ]);
    final badgeLabel = item.badge > 0
        ? Text(item.badge > 99 ? '99+' : '${item.badge}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))
        : null;
    // The count is clamped so the badge keeps a fixed size whatever the text
    // scale, which is what guarantees the clearance inside the band.
    final badge = badgeLabel == null ? null : MediaQuery.withClampedTextScaling(maxScaleFactor: GlassNavBar._badgeScaleCap, child: Badge(label: badgeLabel));
    // Expanded keeps the corner seat on the icon. Compact draws the badge in an
    // unscaled layer instead (the Stack below), because the column's fit is what
    // shrank the pill and its count.
    if (badge != null && !badgeBand && !compact) {
      icon = Stack(clipBehavior: Clip.none, children: [icon,
        Positioned(top: -4, right: -10, child: badge),
      ]);
    }
    final showLabel = selected && !compact;
    return Tooltip(message: item.label, child: Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!selected) HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: AnimatedContainer(
            duration: SanjaalMotion.of(context, SanjaalMotion.micro),
            curve: SanjaalMotion.standard,
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(27),
            ),
            // The bar height animates between collapsed and expanded while the label row is
            // already laid out, so the content scales down for those frames instead of overflowing.
            // The column is given the item's own width so a wide label cannot widen it: before
            // this, at 1.8x the outer FittedBox shrank the whole column, icon included, and the
            // selected tab's glyph came out smaller and lower than the other four.
            child: LayoutBuilder(builder: (context, itemBox) => SizedBox.expand(child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: itemBox.maxWidth, child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (badgeBand) SizedBox(height: GlassNavBar._badgeBand, child: Center(child: badge ?? const SizedBox.shrink())),
              icon,
              const SizedBox(height: 2),
              AnimatedContainer(
                duration: SanjaalMotion.of(context, SanjaalMotion.micro),
                curve: SanjaalMotion.standard,
                width: 4, height: 4,
                decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? scheme.primary : Colors.transparent),
              ),
              // Every tab reserves the label slot, selected or not, so all five icons
              // sit on one baseline and a badge lands at the same height on any tab.
              // Only the selected tab draws text into it.
              const SizedBox(height: 2),
              // The slot takes the item's full width and scales the label inside
              // itself. Without the width the column is as wide as the label, and
              // at 1.8x a wide word made the outer FittedBox shrink the whole
              // column, icon included, so the selected icon came out smaller and
              // sat lower than the other four.
              SizedBox(
                height: MediaQuery.textScalerOf(context).scale(12) * 1.1,
                width: double.infinity,
                child: showLabel
                    ? FittedBox(fit: BoxFit.scaleDown, child: Text(item.label, textAlign: TextAlign.center, maxLines: 1, softWrap: false, style: TextStyle(fontSize: 12, height: 1.1, fontWeight: FontWeight.w700, color: color)))
                    : const SizedBox.shrink(),
              ),
            ]))),
              // The compact badge is not part of the fit. The item box starts 5 dp
              // inside the capsule rim and the icon's top edge is that same line, so
              // top 0 puts the pill's top edge 5 dp below the rim while it still
              // overlaps the icon's top-right corner. The right inset keeps its right
              // edge 4 dp past the 26 dp icon, whatever the item's width.
              if (badge != null && !badgeBand && compact)
                Positioned(top: 0, right: (itemBox.maxWidth - 26) / 2 - 4, child: badge),
            ]))),
          ),
        ),
      ),
    ));
  }
}
