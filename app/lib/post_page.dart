import 'glass/glass_app_bar.dart';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'session_bound_state.dart';
import 'feed_page.dart' show PostCard;
import 'ph.dart';
import 'ui.dart';

/// A notification or shared post resolves against current visibility, never a stale preview.
class PostPage extends StatefulWidget {
  const PostPage({
    super.key,
    required this.session,
    required this.postId,
    this.initial,
    this.onVisibilityChanged,
  });
  final Session session;
  final String postId;
  /// The copy the person just tapped, when the caller already holds it (feed,
  /// grid, pager). It renders instantly and is still revalidated against the
  /// server, so visibility changes and removals win. Notification and share
  /// entry points pass no snapshot and keep resolving from the server alone.
  final Map<String, dynamic>? initial;
  final VoidCallback? onVisibilityChanged;
  @override
  State<PostPage> createState() => _PostPageState();
}

class _PostPageState extends State<PostPage> with SessionBoundState<PostPage> {
  late final String _openingPost = widget.postId;
  @override
  Session get viewSession => widget.session;
  @override
  bool get sessionActive =>
      super.sessionActive && widget.postId == _openingPost;
  @override
  void sessionRetired() {
    post = null;
    error = null;
    unavailable = false;
    loading = false;
  }

  Map<String, dynamic>? post;
  String? error;
  bool unavailable = false;
  bool loading = false;

  static bool validDetailShape(Map<String, dynamic> next, String openingId) =>
      next['public_id'] == openingId &&
      next['author'] is Map &&
      ((next['author'] as Map)['avatar_url'] == null || (next['author'] as Map)['avatar_url'] is String) &&
      next['media'] is List &&
      !(next['media'] as List).any((m) => m is! Map<String, dynamic> || m['url'] is! String) &&
      (next['hashtags'] == null || next['hashtags'] is List) &&
      (next['comments_count'] == null || next['comments_count'] is num) &&
      (next['likes_count'] == null || next['likes_count'] is num) &&
      (next['my_reaction'] == null || next['my_reaction'] is String);

  @override
  void initState() {
    super.initState();
    final snapshot = widget.initial;
    // Same contract as cached comments: the snapshot covers the in-flight
    // window only; the refresh below still decides the final state.
    if (snapshot != null && validDetailShape(snapshot, _openingPost)) {
      post = snapshot;
    }
    _load();
  }

  Future<void> _load() async {
    if (loading || !sessionActive) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final j = await widget.session.call(
        'GET',
        '/posts/${widget.postId}',
      ) as Map<String, dynamic>;
      final next = (j['post'] as Map).cast<String, dynamic>();
      if (!validDetailShape(next, _openingPost)) {
        throw const FormatException('Invalid post detail');
      }
      if (mounted && sessionActive) setState(() => post = next);
    } on ApiError catch (e) {
      if (!mounted || !sessionActive) return;
      setState(() {
        unavailable = e.status == 404 || e.status == 410;
        error = unavailable ? null : t_(e.message);
      });
    } catch (_) {
      if (mounted && sessionActive) {
        setState(() => error = t_('Post could not be loaded.'));
      }
    } finally {
      if (mounted && sessionActive) setState(() => loading = false);
    }
  }

  Widget _notice(Widget child) => SafeArea(
    top: false,
    child: LayoutBuilder(builder: (_, bounds) => SingleChildScrollView(
      child: ConstrainedBox(constraints: BoxConstraints(minHeight: bounds.maxHeight), child: child),
    )),
  );

  @override
  Widget build(BuildContext context) => !sessionActive
      ? retiredSessionView()
      : Scaffold(
          appBar: ReviewedAppBar(title: Text(t_('Post'))),
          body: unavailable
              ? _notice(EmptyState(
                  icon: Ph.info_outline,
                  title: t_('Post unavailable'),
                  hint: t_('This post was removed or is no longer available to you.'),
                ))
              : error != null
              ? _notice(EmptyState(
                  icon: widget.session.offline
                      ? Ph.cloud_off
                      : Ph.error_outline,
                  title: error!,
                  action: OutlinedButton(
                    onPressed: _load,
                    child: Text(t_('Try again')),
                  ),
                ))
              : post == null
              ? const Center(child: CircularProgressIndicator())
              : SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    child: PostCard(
                      session: widget.session,
                      post: post!,
                      onRemoved: () {
                        if (mounted && sessionActive) {
                          setState(() {
                            post = null;
                            unavailable = true;
                          });
                          widget.onVisibilityChanged?.call();
                        }
                      },
                    ),
                  ),
                ),
        );
}
