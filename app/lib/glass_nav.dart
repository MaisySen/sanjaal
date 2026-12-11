import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'ph.dart';
import 'ui.dart' show kMotionMicro, kCurveMicro;
import 'glass/glass_surface.dart';
import 'glass/glass_settings.dart';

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

  /// Band above the icons that holds a badge at large text, so the badge never
  /// sits on top of its own icon.
  static const double _badgeBand = 30;

  /// Height the capsule needs for icons plus the selected label at this text scale,
  /// and for the badge band when large text carries a badge.
  static double _barHeight(BuildContext context, {bool badgeBand = false}) =>
      (_largeText(context) ? 74.0 : 58.0) + (badgeBand ? _badgeBand : 0);

  /// Space content must leave so nothing hides behind the floating bar: the
  /// capsule, its 8 px lift, a 16 px gap, and the system bottom inset. At large
  /// text it reserves the badge band too, since an unread count can appear at any
  /// time without the page rebuilding its padding.
  static double contentInset(BuildContext context) =>
      _barHeight(context, badgeBand: _largeText(context)) + 8 + 16 + MediaQuery.viewPaddingOf(context).bottom;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: glassSettings, builder: (context, _) {
    final parentTheme = Theme.of(context);
    final scheme = immersive ? parentTheme.colorScheme.copyWith(brightness: Brightness.dark, primary: const Color(0xFFFF5468), surface: const Color(0xFF101114), onSurface: Colors.white, onSurfaceVariant: Colors.white70, surfaceContainerHighest: Colors.white, outlineVariant: Colors.white24) : parentTheme.colorScheme;
    final largeText = _largeText(context);
    final collapsed = compact && !MediaQuery.of(context).accessibleNavigation && !largeText;
    // Large text gives the badge its own band above the icons; at normal text it
    // keeps Material's corner placement on the icon.
    final badgeBand = largeText && items.any((item) => item.badge > 0);
    final bar = AnimatedContainer(
      duration: largeText || MediaQuery.of(context).disableAnimations ? Duration.zero : kMotionMicro,
      height: collapsed ? 50 : _barHeight(context, badgeBand: badgeBand),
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
    if (badgeLabel != null && !badgeBand) {
      icon = Stack(clipBehavior: Clip.none, children: [icon,
        Positioned(top: -6, right: -10, child: Badge(label: badgeLabel)),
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
            duration: MediaQuery.of(context).disableAnimations ? Duration.zero : kMotionMicro,
            curve: kCurveMicro,
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(27),
            ),
            // The bar height animates between collapsed and expanded while the label row is
            // already laid out, so the content scales down for those frames instead of overflowing.
            child: SizedBox.expand(child: FittedBox(fit: BoxFit.scaleDown, child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (badgeBand) SizedBox(height: GlassNavBar._badgeBand, child: Center(child: badgeLabel == null ? const SizedBox.shrink() : Badge(label: badgeLabel))),
              icon,
              const SizedBox(height: 3),
              AnimatedContainer(
                duration: MediaQuery.of(context).disableAnimations ? Duration.zero : kMotionMicro,
                curve: kCurveMicro,
                width: 4, height: 4,
                decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? scheme.primary : Colors.transparent),
              ),
              if (showLabel) const SizedBox(height: 3),
              if (showLabel) FittedBox(fit: BoxFit.scaleDown, child: Text(item.label, textAlign: TextAlign.center, maxLines: 1, softWrap: false, style: TextStyle(fontSize: 12, height: 1.1, fontWeight: FontWeight.w700, color: color))),
            ]))),
          ),
        ),
      ),
    ));
  }
}
