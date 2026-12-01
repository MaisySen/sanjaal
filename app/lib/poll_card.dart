import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'session_bound_state.dart';
import 'ui.dart';

/// Single-choice poll. Counts and the current member's choice only. The API
/// never returns other voters. A failed vote keeps the last confirmed result.
class PollCard extends StatefulWidget {
  const PollCard({super.key, required this.session, required this.post});
  final Session session;
  final Map<String, dynamic> post;
  @override
  State<PollCard> createState() => _PollCardState();
}
class _PollCardState extends State<PollCard> with SessionBoundState<PollCard> {
  @override Session get viewSession => widget.session;
  int _revision = 0;
  @override void sessionRetired() { _revision++; busy = false; error = null; }
  late Map<String, dynamic> poll = Map<String, dynamic>.from(widget.post['poll'] as Map);
  bool busy = false;
  String? error;

  @override
  void didUpdateWidget(covariant PollCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Feed refreshes can replace the same post object after another member votes.
    if (oldWidget.post['public_id'] != widget.post['public_id']) {
      _revision++;
      busy = false;
      poll = Map<String, dynamic>.from(widget.post['poll'] as Map);
      error = null;
    } else if (!busy && !identical(oldWidget.post, widget.post)) {
      poll = Map<String, dynamic>.from(widget.post['poll'] as Map);
      error = null;
    }
  }

  Map<String, dynamic> _confirmedPoll(dynamic value, int? choice) {
    if (value is! Map || value['options'] is! List ||
        value['total_votes'] is! int || (value['total_votes'] as int) < 0 ||
        !value.containsKey('my_choice') || value['my_choice'] != choice) {
      throw const FormatException('Invalid vote receipt');
    }
    final options = value['options'] as List;
    final expected = poll['options'] as List;
    if (options.length != expected.length || options.length < 2 || options.length > 4) {
      throw const FormatException('Invalid vote options');
    }
    var total = 0;
    for (var i = 0; i < options.length; i++) {
      final option = options[i], previous = expected[i] as Map;
      if (option is! Map || option['choice'] is! int || option['choice'] != i ||
          option['choice'] != previous['choice'] || option['text'] != previous['text'] ||
          option['votes'] is! int || (option['votes'] as int) < 0) {
        throw const FormatException('Invalid vote option');
      }
      total += option['votes'] as int;
    }
    if (total != value['total_votes'] || (choice != null &&
        (choice < 0 || choice >= options.length || options[choice]['votes'] == 0))) {
      throw const FormatException('Invalid vote totals');
    }
    // Own the receipt snapshot only after every field has passed validation.
    return {
      'options': [for (final raw in options) Map<String, dynamic>.from(raw as Map)],
      'total_votes': total,
      'my_choice': choice,
    };
  }

  Future<void> _vote(int? choice, int revision) async {
    if (!mounted || !sessionActive || busy || revision != _revision) return;
    final post = widget.post;
    final postId = post['public_id'];
    bool current() => mounted && sessionActive && revision == _revision && widget.post['public_id'] == postId;
    setState(() { busy = true; error = null; });
    try {
      final result = await widget.session.call(choice == null ? 'DELETE' : 'POST', '/posts/$postId/poll/vote', body: choice == null ? null : {'choice': choice}) as Map<String, dynamic>;
      if (!current()) return;
      final confirmed = _confirmedPoll(result['poll'], choice);
      setState(() {
        poll = confirmed;
        widget.post['poll'] = poll;
      });
    } catch (e) {
      if (current()) setState(() => error = e is ApiError ? t_(e.message) : t_('Could not save your vote. Try again.'));
    } finally {
      if (current()) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!sessionActive) return const SizedBox.shrink();
    final revision = _revision;
    final total = (poll['total_votes'] as num?)?.toInt() ?? 0;
    final mine = poll['my_choice'];
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final raw in poll['options'] as List) Builder(builder: (_) {
        final option = raw as Map;
        final count = (option['votes'] as num).toInt();
        final chosen = option['choice'] == mine;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(backgroundColor: chosen ? scheme.primaryContainer : null, padding: const EdgeInsets.all(12)),
            onPressed: busy ? null : () => _vote((option['choice'] as num).toInt(), revision),
            child: Row(children: [
              Icon(chosen ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text('${option['text']}', textAlign: TextAlign.start)),
              const SizedBox(width: 10),
              Text(total == 0 ? '0' : '${(count * 100 / total).round()}%'),
            ]),
          ),
        );
      }),
      Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('$total ${t_(total == 1 ? 'vote' : 'votes')}'),
        if (mine != null) TextButton(onPressed: busy ? null : () => _vote(null, revision), child: Text(t_('Remove vote'))),
        if (busy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
      ]),
      if (error != null) Semantics(liveRegion: true, child: Text(error!, style: TextStyle(color: scheme.error))),
    ]);
  }
}
