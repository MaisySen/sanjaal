import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'ph.dart';
import 'session_bound_state.dart';
import 'ui.dart';

/// Compact media preview with an explicit, scrollable full-text reading route.
class FullCaption extends StatefulWidget {
  const FullCaption({super.key, required this.session, required this.text, required this.author, required this.style});
  final Session session;
  final String text, author;
  final TextStyle style;
  @override
  State<FullCaption> createState() => _FullCaptionState();
}
class _FullCaptionState extends State<FullCaption> with SessionBoundState<FullCaption> {
  @override Session get viewSession => widget.session;
  int _revision = 0;
  Route<void>? _sheet;
  NavigatorState? _navigator;
  void _closeSheet() {
    final route = _sheet, navigator = _navigator;
    _sheet = null; _navigator = null;
    if (route == null || navigator == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && route.isActive && identical(route.navigator, navigator)) navigator.removeRoute(route);
    });
  }
  @override void didUpdateWidget(covariant FullCaption oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text || oldWidget.author != widget.author) {
      _revision++;
      _closeSheet();
    }
  }
  @override void sessionRetired() => _closeSheet();
  @override void dispose() { _closeSheet(); super.dispose(); }
  Future<void> _open(int revision) async {
    if (!mounted || !sessionActive || revision != _revision || _sheet != null || ModalRoute.of(context)?.isCurrent != true) return;
    // Set the route synchronously so two taps cannot open duplicate sheets.
    final navigator = Navigator.of(context);
    final session = widget.session, text = widget.text, author = widget.author;
    final route = ModalBottomSheetRoute<void>(
      isScrollControlled: true,
      showDragHandle: MediaQuery.sizeOf(context).height >= 240,
      useSafeArea: true,
      builder: (_) => _CaptionSheet(session: session, text: text, author: author),
    );
    _sheet = route; _navigator = navigator;
    try { await navigator.push(route); }
    finally { if (identical(_sheet, route)) { _sheet = null; _navigator = null; } }
  }
  @override Widget build(BuildContext context) {
    final revision = _revision;
    return !sessionActive ? const SizedBox.shrink() : Semantics(
    button: true,
    label: t_('Read full caption'),
    child: InkWell(onTap: () => _open(revision), child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(widget.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: widget.style),
        Text(t_('Read full caption'), maxLines: 1, overflow: TextOverflow.ellipsis, style: widget.style.copyWith(decoration: TextDecoration.underline)),
      ]),
    )),
  );
  }
}
class _CaptionSheet extends StatefulWidget {
  const _CaptionSheet({required this.session, required this.text, required this.author});
  final Session session;
  final String text, author;
  @override State<_CaptionSheet> createState() => _CaptionSheetState();
}
class _CaptionSheetState extends State<_CaptionSheet> with SessionBoundState<_CaptionSheet> {
  @override Session get viewSession => widget.session;
  @override Widget build(BuildContext context) {
    if (!sessionActive) return const SizedBox.shrink();
    return SizedBox(height: MediaQuery.sizeOf(context).height * (MediaQuery.sizeOf(context).height < 240 ? 1 : .75), child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 8, 8, 8), child: Row(children: [
        Expanded(child: Text('@${widget.author}', maxLines: MediaQuery.sizeOf(context).height < 240 ? 1 : 2, overflow: TextOverflow.ellipsis, style: MediaQuery.sizeOf(context).height < 240 ? Theme.of(context).textTheme.titleMedium?.copyWith(fontSize:14) : Theme.of(context).textTheme.titleMedium)),
        IconButton(tooltip: t_('Close'), onPressed: () => Navigator.pop(context), icon: const PhIcon('x')),
      ])),
      const Divider(height: 1),
      Expanded(child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: SelectableText(widget.text, style: Theme.of(context).textTheme.bodyLarge))),
    ]));
  }
}
