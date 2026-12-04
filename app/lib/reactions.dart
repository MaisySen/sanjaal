import 'glass/glass_sheet.dart';
import 'ph.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'session_bound_state.dart';
import 'ui.dart';

const reactionKinds = ['like', 'love', 'laugh', 'wow', 'sad', 'angry'];
const reactionEmoji = {
  'like': '\u{1F44D}',
  'love': '\u{2764}\u{FE0F}',
  'laugh': '\u{1F602}',
  'wow': '\u{1F62E}',
  'sad': '\u{1F622}',
  'angry': '\u{1F621}',
};

/// Tap to react with a heart (tap again to remove). Long press to pick one of six reactions.
class ReactionButton extends StatefulWidget {
  const ReactionButton({super.key, required this.session, required this.post, this.dark = false, this.onCount, this.showCount = true});
  final Session session;
  final Map<String, dynamic> post;
  final bool dark;
  final void Function(int count)? onCount;
  // Feed cards show the bold "N likes" line below the action row, so they
  // pass showCount: false to avoid repeating the number beside the heart.
  final bool showCount;

  @override
  State<ReactionButton> createState() => _ReactionButtonState();
}

class _ReactionButtonState extends State<ReactionButton> with SessionBoundState<ReactionButton> {
  @override Session get viewSession=>widget.session;
  late final String _openingPost=widget.post['public_id'] as String;
  Route<dynamic>? _picker;
  bool _picking = false;
  void _closePicker(){final route=_picker;_picker=null;Future.microtask((){if(route!=null && route.isActive)route.navigator?.removeRoute(route);});}
  @override void sessionRetired(){_closePicker();}
  @override void dispose(){_closePicker();super.dispose();}
  @override bool get sessionActive=>super.sessionActive && id==_openingPost;
  late String? mine = widget.post['my_reaction'] as String? ?? (widget.post['liked'] == true ? 'like' : null);
  late int count = (widget.post['likes_count'] as num?)?.toInt() ?? 0;
  bool busy = false;

  @override
  void didUpdateWidget(ReactionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (sessionActive && !busy && !identical(oldWidget.post, widget.post)) {
      mine = widget.post['my_reaction'] as String? ?? (widget.post['liked'] == true ? 'like' : null);
      count = (widget.post['likes_count'] as num?)?.toInt() ?? 0;
    }
  }

  String get id => widget.post['public_id'] as String;

  Future<void> _set(String? type) async {
    if (!mounted || !sessionActive || busy) return;
    busy = true;
    HapticFeedback.lightImpact();
    final sourcePost = widget.post;
    final oldMine = mine;
    final oldCount = count;
    setState(() {
      if (oldMine == null && type != null) count += 1;
      if (oldMine != null && type == null) count -= 1;
      mine = type;
    });
    try {
      final j = await widget.session.call(type == null ? 'DELETE' : 'POST', '/posts/$id/reaction',
          body: type == null ? null : {'type': type}) as Map<String, dynamic>;
      final confirmedMine = j['my_reaction'];
      final confirmedCount = j['likes_count'];
      if (!j.containsKey('my_reaction') ||
          (confirmedMine != null && !reactionKinds.contains(confirmedMine)) ||
          confirmedCount is! int || confirmedCount < 0) {
        throw ApiError('Could not confirm this reaction. Refresh to check.', 502);
      }
      if (mounted && sessionActive) {
        setState(() {
          mine = confirmedMine as String?;
          count = confirmedCount;
        });
        widget.onCount?.call(count);
      }
    } catch (e) {
      if (mounted && sessionActive) {
        setState(() {
          final replaced = !identical(sourcePost, widget.post);
          mine = replaced ? widget.post['my_reaction'] as String? ?? (widget.post['liked'] == true ? 'like' : null) : oldMine;
          count = replaced ? (widget.post['likes_count'] as num?)?.toInt() ?? 0 : oldCount;
        });
        showError(context, e);
      }
    } finally {
      busy = false;
    }
  }

  Future<void> _pick() async {
    if(!mounted || !sessionActive || busy || _picking || ModalRoute.of(context)?.isCurrent != true)return;
    _picking = true;
    try {
    HapticFeedback.mediumImpact();
    final chosen = await showReviewedGlassSheet<String>(
      context: context,
      builder: (ctx) {
        _picker=ModalRoute.of(ctx);
        return SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
          child: SingleChildScrollView(child: Wrap(
            alignment: WrapAlignment.spaceAround,
            spacing: 4,
            runSpacing: 8,
            children: [
              for (final k in reactionKinds)
                InkWell(
                  borderRadius: BorderRadius.circular(32),
                  onTap: () => Navigator.pop(ctx, k),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(reactionEmoji[k]!, style: TextStyle(fontSize: mine == k ? 40 : 32)),
                  ),
                ),
            ],
          )),
        ),
      );},
    );
    _picker=null;
    if (chosen != null && mounted && sessionActive) _set(chosen);
    } finally { _picking = false; }
  }

  @override
  Widget build(BuildContext context) {
    if(!sessionActive)return const SizedBox.shrink();
    final color = widget.dark ? Colors.white : Theme.of(context).colorScheme.onSurface;
    final icon = mine == null
        ? PhIcon('heart', color: color, size: widget.dark ? 30 : 22)
        : Text(reactionEmoji[mine] ?? reactionEmoji['love']!, style: TextStyle(fontSize: widget.dark ? 28 : 21));
    final label = Text('$count', style: TextStyle(color: color, fontSize: widget.dark ? 12 : 14));
    return GestureDetector(
      onLongPress: _pick,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => _set(mine == null ? 'love' : null),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: widget.dark
              ? Column(mainAxisSize: MainAxisSize.min, children: [icon, const SizedBox(height: 2), label])
              : Row(mainAxisSize: MainAxisSize.min, children: [icon, if (widget.showCount) ...[const SizedBox(width: 6), label]]),
        ),
      ),
    );
  }
}
