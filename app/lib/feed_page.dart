import 'fade_in_image.dart';
import 'dart:async';
import 'full_caption.dart';
import 'glass/glass_sheet.dart';
import 'glass/glass_app_bar.dart';
import 'glass/glass_segment_bar.dart';
import 'glass/glass_action.dart';
import 'memory_video_preview.dart';
import 'dart:typed_data';
import 'video_poster.dart';
import 'dart:convert' show jsonEncode;
import 'creator_draft_store.dart';
import 'creator_media_draft_store.dart';
import 'media_library_page.dart';
import 'capture_page.dart' show CreatorMedia;
import 'upload_center.dart';
import 'ph.dart';
import 'photo_gallery.dart';
import 'draft_exit_guard.dart';
import 'upload_notice.dart';
import 'post_page.dart';
import 'poll_card.dart';
import 'media_visibility.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import 'actions.dart';
import 'gifts.dart';
import 'api.dart';
import 'feed_snapshot.dart';
import 'session_bound_state.dart';
import 'session_recovery.dart';
import 'notifications_page.dart';
import 'profile_pages.dart';
import 'search_page.dart';
import 'discovery_entry.dart';
import 'discovery_consent_page.dart';
import 'reactions.dart';
import 'share_post.dart';
import 'stories_page.dart';
import 'ui.dart';

/// Test seam: lets widget tests supply a local image instead of a network fetch.
ImageProvider Function(String url)? feedImageProvider;
/// Test hook: observes feed image precache requests instead of touching the
/// real image cache. Production leaves this null and uses [precacheImage].
void Function(BuildContext context, ImageProvider provider)? feedPrecacheHook;

/// Provider that matches the inline feed photo display decode (screen width),
/// so a precached image shares its cache entry with what the tile will draw.
ImageProvider<Object> feedInlineDisplayProvider(String url) => feedImageProvider?.call(url) ?? ResizeImage(NetworkImage(url), width: 1080, policy: ResizeImagePolicy.fit);

/// Home tab: For you and Following, with search and notifications on top.
class FeedPage extends StatefulWidget {
  const FeedPage({super.key, required this.session, required this.onCompose, this.forYouKey, this.storyRevision = 0});
  final Session session;
  final Future<void> Function() onCompose;
  final GlobalKey<FeedListState>? forYouKey;
  final int storyRevision;
  @override
  State<FeedPage> createState() => FeedPageState();
}

class FeedPageState extends State<FeedPage> with SessionBoundState<FeedPage> {
  @override
  Session get viewSession => widget.session;
  Session get session => widget.session;
  GlobalKey<FeedListState>? get forYouKey => widget.forYouKey;
  int get storyRevision => widget.storyRevision;
  final GlobalKey _forYouHost = GlobalKey();
  final GlobalKey _followingHost = GlobalKey();
  TabController? _subtab;
  int _activeSubtab = 0;
  bool _opening = false;

  void _trackSubtab(BuildContext context) {
    final c = DefaultTabController.of(context);
    if (identical(c, _subtab)) return;
    _subtab?.removeListener(_onSubtab);
    _subtab = c;
    c.addListener(_onSubtab);
    _activeSubtab = c.index;
  }

  void _onSubtab() {
    _activeSubtab = _subtab?.index ?? 0;
  }

  /// Home-tab retap: scroll the visible feed back to the top. The For
  /// you/Following subtab and the loaded posts stay; nothing is refetched.
  void scrollActiveToTop() {
    if (!mounted || !sessionActive) return;
    FeedListState? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is FeedListState) {
        found = e.state as FeedListState;
        return;
      }
      e.visitChildren(visit);
    }
    (_activeSubtab == 0 ? _forYouHost : _followingHost).currentContext?.visitChildElements(visit);
    found?.scrollToTop();
  }

  @override
  void dispose() {
    _subtab?.removeListener(_onSubtab);
    super.dispose();
  }
  Future<void> _open(Widget page) async {
    if (!mounted || !sessionActive || _opening || ModalRoute.of(context)?.isCurrent != true) return;
    _opening = true;
    try {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    } finally {
      _opening = false;
    }
  }
  Future<void> onCompose() async {
    if (!mounted || !sessionActive || _opening || ModalRoute.of(context)?.isCurrent != true) return;
    _opening = true;
    try { await widget.onCompose(); } finally { _opening = false; }
  }

  @override
  Widget build(BuildContext context) {
    if (!sessionActive) return SessionRecoveryView(session: session);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: ReviewedAppBar(
          centerTitle: false,
          automaticallyImplyLeading: false,
          // Wordmark row plus the segmented control, both inside the capsule.
          toolbarHeight: MediaQuery.textScalerOf(context).scale(14) > 20 ? 120 : 100,
          titleSpacing: 16,
          title: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(height: 48, child: Row(children: [
              const Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Wordmark(size: 28))),
              IconButton(tooltip: t_('Post'), icon: const PhIcon('plus-square'), onPressed: onCompose),
              IconButton(tooltip: t_('Search'), icon: const PhIcon('magnifying-glass'), onPressed: () => _open(discoveryEntry(session))),
              IconButton(tooltip: t_('Notifications'), icon: const PhIcon('bell'), onPressed: () => _open(NotificationsPage(session: session))),
              const SizedBox(width: 4),
            ])),
            // Segmented control inside the capsule. Same DefaultTabController and
            // the same two destinations; swipe and the controller still own the state.
            Builder(builder: (context) {
              final controller = DefaultTabController.of(context);
              return AnimatedBuilder(
                animation: controller,
                builder: (context, _) => GlassSegmentBar(
                  labels: [t_('For you'), t_('Following')],
                  index: controller.index,
                  onChanged: controller.animateTo,
                ),
              );
            }),
          ]),
        ),
        body: Builder(builder: (context) {
          _trackSubtab(context);
          return TabBarView(children: [
          KeyedSubtree(key: _forYouHost, child: FeedList(
            key: forYouKey ?? const PageStorageKey('forYou'),
            session: session,
            query: const {'kind': 'post'},
            header: StoriesBar(session: session, contentRevision: storyRevision),
            emptyIcon: Ph.dynamic_feed_outlined,
            emptyTitle: 'Nothing here yet',
            emptyHint: t_('Share something that matters to you.'),
            emptyAction: GlassAction(onPressed: onCompose, icon: const PhIcon('plus', size: 18), label: t_('Create a post')),
          )),
          KeyedSubtree(key: _followingHost, child: FeedList(
            key: const PageStorageKey('following'),
            session: session,
            query: const {'scope': 'following', 'kind': 'post'},
            emptyIcon: Ph.group_add_outlined,
            emptyTitle: 'Follow people to fill this tab',
            emptyHint: t_('Posts from the people you follow will appear here.'),
            emptyAction: FilledButton.icon(onPressed: () => _open(SearchPage(session: session)), icon: const PhIcon('magnifying-glass', size: 18), label: Text(t_('Find people'))),
          )),
        ]);
        }),
      ),
    );
  }
}

/// A paged list of posts. Reused for the feed, hashtags and profiles.
class FeedList extends StatefulWidget {
  const FeedList({
    super.key,
    required this.session,
    required this.query,
    this.header,
    this.emptyIcon = Ph.dynamic_feed_outlined,
    this.emptyTitle = 'No posts yet',
    this.emptyHint,
    this.emptyAction,
    this.immersive = false,
    this.grid = false,
    this.path = '/posts',
    this.extraRefresh,
  });
  final bool immersive;
  final bool grid;
  final String path;
  // Runs alongside the list's own reload on pull-to-refresh (e.g. profile
  // counts on the Me tab, which has no refresh icon since v4).
  final Future<void> Function()? extraRefresh;
  final Session session;
  final Map<String, String> query;
  final Widget? header;
  final PhData emptyIcon;
  final String emptyTitle;
  final String? emptyHint;
  final Widget? emptyAction;
  @override
  State<FeedList> createState() => FeedListState();
}

class FeedListState extends State<FeedList> with AutomaticKeepAliveClientMixin, SessionBoundState<FeedList> {
  /// Home-tab retap: back to the top without reloading anything.
  void scrollToTop() {
    if (!mounted || !sessionActive) return;
    if (pager.hasClients && (pager.page ?? 0) != 0) pager.jumpToPage(0);
    if (scroll.hasClients && scroll.position.pixels > 0) {
      scroll.animateTo(0, duration: kMotionMicro, curve: kCurveMicro);
    }
  }

  @override Session get viewSession=>widget.session;
  @override void sessionRetired(){posts.clear();cursor=null;error=null;_refreshQueued=false;}
  @override
  bool get wantKeepAlive => true;
  final posts = <Map<String, dynamic>>[];
  final scroll = ScrollController();
  String? cursor;
  bool loading = false;
  bool done = false;
  bool _refreshQueued = false;
  bool _retryRefresh = false;
  String? error;
  late final uploads = UploadCenter.of(widget.session);
  int _uploadRevision = -1;

  @override
  void initState() {
    super.initState();
    uploads.addListener(_published);
    scroll.addListener(() {
      if (error == null && scroll.position.pixels > scroll.position.maxScrollExtent - 500) load();
    });
    // Cold-start warm-up: render the last For-you page instantly, then
    // revalidate. load(refresh: true) below replaces it with the live page.
    if (_isForYouFirstPage) {
      final warm = FeedSnapshot.peek(widget.session.user?['public_id']?.toString());
      if (warm != null) posts.addAll(warm);
    }
    load(refresh: true);
  }

  @override
  void dispose() {
    uploads.removeListener(_published);
    scroll.dispose();
    pager.dispose();
    super.dispose();
  }

  void insertFirst(Map<String, dynamic> p) {
    if (!mounted || !sessionActive) return;
    setState(() { posts.removeWhere((x) => x['public_id'] == p['public_id']); posts.insert(0, p); });
  }


  /// Only the first page of the Home tab's For-you feed warms a cold start;
  /// profiles, hashtags, grids and immersive pagers keep their own policy.
  bool get _isForYouFirstPage =>
      widget.path == '/posts' && widget.query.length == 1 && widget.query['kind'] == 'post' && !widget.grid && !widget.immersive;

  Iterable<Map<String, dynamic>> get _localPosts => uploads.confirmedPosts.where((p) =>
      widget.path == '/posts' &&
      (widget.query['scope'] != 'following' || (p['author'] as Map?)?['public_id'] == widget.session.user?['public_id']) &&
      (widget.query['kind'] == null || widget.query['kind'] == p['kind']) &&
      (widget.query['hashtag'] == null || (p['hashtags'] is List && (p['hashtags'] as List).contains(widget.query['hashtag']!.replaceFirst(RegExp(r'^#+'), '').toLowerCase()))) &&
      (widget.query['username'] == null || _receiptMatchesProfile(p)));
  bool _receiptMatchesProfile(Map<String, dynamic> post) {
    final author = post['author'] as Map?;
    final user = widget.session.user;
    if (user != null && widget.query['username'] == user['username']) {
      return user['public_id'] != null && author?['public_id'] == user['public_id'];
    }
    return widget.query['username'] == author?['username'];
  }
  void _published() {
    if (!mounted || !sessionActive || _uploadRevision == uploads.revision) return;
    _uploadRevision = uploads.revision;
    setState(() {
      for (final p in _localPosts.toList().reversed) {
        posts.removeWhere((x) => x['public_id'] == p['public_id']);
        posts.insert(0, p);
      }
    });
  }

  bool _firstLoad = true;
  Future<void> load({bool refresh = false}) async {
    if(!mounted || !sessionActive)return;
    if (loading) {
      if (refresh) _refreshQueued = true;
      return;
    }
    if (done && !refresh) return;
    _retryRefresh = refresh;
    final firstLoad = _firstLoad;
    _firstLoad = false;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final q = {...widget.query, if (!refresh && cursor != null) 'cursor': cursor!};
      final forYou = firstLoad && widget.path == '/posts' && widget.query.length == 1 && widget.query['kind'] == 'post' && cursor == null;
      final bundled = forYou ? await widget.session.takeHome('feed') : null;
      // A fallback GET starts after queued refreshes that arrived while the
      // Home bundle was pending, so it can satisfy those requests itself.
      // Refreshes arriving after this point still queue a follow-up.
      if (forYou && bundled is! Map) _refreshQueued = false;
      // The bundle may finish after this view retires. Do not start a fallback
      // with a replacement login or from a disposed feed.
      if (!mounted || !sessionActive) return;
      final j = (bundled is Map ? bundled.cast<String, dynamic>() : null) ?? await widget.session.call('GET', widget.path, query: q) as Map<String, dynamic>;
      // Validate the full response before replacing a usable loaded page.
      final items = (j['data'] as List).cast<Map<String, dynamic>>().toList();
      final nextCursor = j['next_cursor'] as String?;
      if (items.any((post) => post['author'] is! Map ||
          ((post['author'] as Map)['avatar_url'] != null && (post['author'] as Map)['avatar_url'] is! String) ||
          post['media'] is! List ||
          (post['media'] as List).any((media) => media is! Map<String, dynamic> || media['url'] is! String))) {
        throw const FormatException('Invalid feed item structure');
      }
      if (!mounted || !sessionActive) return;
      setState(() {
        if (refresh) { posts.clear(); posts.addAll(_localPosts); }
        final ids = posts.map((p) => p['public_id']).toSet();
        posts.addAll(items.where((p) => ids.add(p['public_id'])));
        cursor = nextCursor;
        done = cursor == null;
      });
      _precacheUpcoming();
      if (_isForYouFirstPage && refresh) {
        unawaited(FeedSnapshot.save(widget.session.user?['public_id']?.toString(), items));
      }
      if (refresh) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !sessionActive) return;
          if (pager.hasClients) pager.jumpToPage(0);
          if (scroll.hasClients) scroll.jumpTo(0);
        });
      }
    } on ApiError catch (e) {
      if (mounted && sessionActive) setState(() => error = t_(e.message));
    } catch (_) {
      // A reply the app could not read must not look like an empty list.
      if (mounted && sessionActive) setState(() => error = 'Could not load posts. Try again.');
    } finally {
      if (mounted && sessionActive) {
        setState(() => loading = false);
        if (_refreshQueued) {
          _refreshQueued = false;
          load(refresh: true);
        }
      }
    }
  }

  /// Warm the image cache for the first few photos just past the visible
  /// window so the next scroll does not wait on network + decode. Grid and
  /// immersive pager layouts already build their media eagerly, so this only
  /// runs for the vertical list. Decode size matches the inline display
  /// provider, keeping memory bounded.
  void _precacheUpcoming() {
    if (widget.grid || widget.immersive || posts.isEmpty) return;
    final urls = <String>[];
    for (final p in posts.take(8)) {
      final media = (p['media'] as List?) ?? const [];
      final photo = media.where((m) => m is Map && m['type'] == 'image').firstOrNull;
      final url = photo?['url'];
      if (url is String) urls.add(url);
      if (urls.length >= 3) break;
    }
    if (urls.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !sessionActive) return;
      for (final url in urls) {
        final provider = feedInlineDisplayProvider(url);
        final hook = feedPrecacheHook;
        if (hook != null) {
          hook(context, provider);
        } else {
          // Best effort: a failed warm-up must never surface as an error;
          // the tile fetches the image itself when it scrolls into view.
          precacheImage(provider, context, onError: (_, __) {});
        }
      }
    });
  }

  final pager = PageController();
  bool _openingPost = false;
  Future<void> _openPost(Map<String, dynamic> post) async {
    if (!mounted || !sessionActive || _openingPost || ModalRoute.of(context)?.isCurrent != true || !posts.any((current) => identical(current, post))) return;
    _openingPost = true;
    try {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PostPage(
        session: widget.session,
        postId: post['public_id'].toString(),
        // The tapped card renders instantly; PostPage still revalidates.
        initial: post,
        onVisibilityChanged: () {
          if (mounted && sessionActive) setState(() => posts.removeWhere((current) => current['public_id'] == post['public_id']));
        },
      )));
    } finally {
      _openingPost = false;
    }
  }

  Widget _pager() {
    return Column(children: [
      if (widget.header != null) widget.header!,
      if (error != null) Material(color:Theme.of(context).colorScheme.surfaceContainerHigh,
        child:Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:8),child:SizedBox(width:double.infinity,child:Wrap(spacing:12,runSpacing:4,alignment:WrapAlignment.spaceBetween,crossAxisAlignment:WrapCrossAlignment.center,children:[
          Text(t_(_retryRefresh ? 'Could not refresh.' : 'Could not load more.')),
          TextButton(onPressed:loading?null:()=>load(refresh:_retryRefresh),child:Text(t_('Try again'))),
        ])))),
      if (loading) const LinearProgressIndicator(),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _pullRefresh,
          child: PageView.builder(
            controller: pager,
            scrollDirection: Axis.vertical,
            physics: const AlwaysScrollableScrollPhysics(parent: PageScrollPhysics()),
            itemCount: posts.length,
            onPageChanged: (i) {
              if (i >= posts.length - 3) load();
            },
            itemBuilder: (context, i) {
              final p = posts[i];
              final hasPhoto = (p['media'] as List).any((m) => (m as Map)['type'] == 'image') && !(p['media'] as List).any((m) => (m as Map)['type'] != 'image');
              final card = PostCard(
                key: ValueKey(p['public_id']),
                session: widget.session,
                post: p,
                immersive: true,
                fill: true,
                onRemoved: () => setState(() => posts.removeWhere((x) => x['public_id'] == p['public_id'])),
              );
              // Room under the page for the floating nav bar.
              return Padding(
                padding: const EdgeInsets.only(bottom: 84),
                child: hasPhoto ? card : _PageHandoff(pager: pager, child: SingleChildScrollView(physics: const ClampingScrollPhysics(), child: card)),
              );
            },
          ),
        ),
      ),
    ]);
  }

  Future<void> _pullRefresh() => Future.wait([
    load(refresh: true),
    if (widget.extraRefresh != null) widget.extraRefresh!(),
  ]);

  Widget build(BuildContext context) {
    super.build(context);
    if(!sessionActive)return SessionRecoveryView(session:widget.session,embedded:true);
    final hasHeader = widget.header != null;
    if (widget.grid && posts.isNotEmpty) return RefreshIndicator(
      onRefresh: _pullRefresh,
      child: CustomScrollView(controller: scroll, physics: const AlwaysScrollableScrollPhysics(), slivers: [
        if (hasHeader) SliverToBoxAdapter(child: widget.header),
        SliverGrid(delegate: SliverChildBuilderDelegate((context, i) {
          final p = posts[i];
          final media = (p['media'] as List?) ?? [];
          final photo = media.where((m) => m['type'] == 'image').firstOrNull;
          final url = photo?['url'] ?? (media.isNotEmpty ? media.first['thumbnail_url'] : null);
          final isVideo = media.any((m) => m['type'] == 'video');
          final caption = (p['body'] ?? '').toString();
          return Semantics(button: true, label: caption.isNotEmpty ? caption : t_(isVideo ? 'Video' : 'Post'), child: InkWell(
            onTap: () => _openPost(p),
            child: Stack(fit: StackFit.expand, children: [
              ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHigh, child: url == null
                ? Center(child: Padding(padding: const EdgeInsets.all(10), child: media.any((m) => m['type'] == 'video')
                  ? Semantics(label: t_('Video preview unavailable'), child: const PhIcon('play-circle', size: 36))
                  : Text((p['body'] ?? '').toString(), maxLines: 5, overflow: TextOverflow.ellipsis)))
                : Image(image: feedImageProvider?.call(url.toString()) ?? ResizeImage(NetworkImage(url.toString()), width: 400, policy: ResizeImagePolicy.fit), fit: BoxFit.cover, frameBuilder: mediaFadeInBuilder(const SizedBox.expand()), errorBuilder: (_,e,st) => const Center(child: PhIcon('image')))),
              if (p['kind'] == 'reel') const Positioned(top: 8, right: 8, child: DecoratedBox(decoration: BoxDecoration(color: Colors.black54, shape: BoxShape.circle), child: Padding(padding: EdgeInsets.all(4), child: PhIcon('play-circle', color: Colors.white, size: 22)))),
            ]),
          ));
        }, childCount: posts.length), gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 2, crossAxisSpacing: 2, childAspectRatio: 0.75)),
        SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.only(bottom: 104, top: 12), child: loading ? const LinearProgressIndicator() : error != null ? TextButton(onPressed: () => load(refresh: _retryRefresh), child: Text(error!)) : const SizedBox.shrink())),
      ]),
    );
    if (widget.immersive && posts.isNotEmpty) return _pager();
    return RefreshIndicator(
      onRefresh: _pullRefresh,
      child: ListView.builder(
        controller: scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        scrollCacheExtent: const ScrollCacheExtent.pixels(800),
        padding: const EdgeInsets.only(bottom: 96),
        itemCount: (hasHeader ? 1 : 0) + (posts.isEmpty ? 1 : posts.length + 1),
        itemBuilder: (context, i) {
          if (hasHeader && i == 0) return widget.header!;
          final k = hasHeader ? i - 1 : i;
          if (posts.isEmpty) {
            if (loading) return const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator()));
            if (error != null) {
              return EmptyState(
                icon: widget.session.offline ? Ph.cloud_off : Ph.error_outline,
                title: error!,
                action: OutlinedButton(onPressed: () => load(refresh: true), child: Text(t_('Try again'))),
              );
            }
            return Padding(padding: const EdgeInsets.only(top: 40), child: EmptyState(icon: widget.emptyIcon, title: t_(widget.emptyTitle), hint: widget.emptyHint == null ? null : t_(widget.emptyHint!), action: widget.emptyAction));
          }
          if (k == posts.length) {
            if (error != null) {
              return Padding(padding: const EdgeInsets.all(16), child: Center(child: TextButton(onPressed: () => load(refresh: _retryRefresh), child: Text('$error  ${t_('Tap to retry')}'))));
            }
            return loading ? const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())) : const SizedBox(height: 8);
          }
          final p = posts[k];
          return PostCard(
            key: ValueKey(p['public_id']),
            session: widget.session,
            post: p,
            immersive: widget.immersive,
            onRemoved: () => setState(() => posts.removeWhere((x) => x['public_id'] == p['public_id'])),
          );
        },
      ),
    );
  }
}

/// A page whose own content scrolls. The content scrolls first; once it reaches its end (or start) the same drag
/// carries on into the pager, and letting go snaps to a page. Without this a tall post would trap the swipe.
class _PageHandoff extends StatefulWidget {
  const _PageHandoff({required this.pager, required this.child});
  final PageController pager;
  final Widget child;
  @override
  State<_PageHandoff> createState() => _PageHandoffState();
}

class _PageHandoffState extends State<_PageHandoff> {
  bool carrying = false;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis != Axis.vertical || !widget.pager.hasClients) return false;
        final pos = widget.pager.position;
        if (n is OverscrollNotification && n.dragDetails != null) {
          carrying = true;
          pos.jumpTo((pos.pixels + n.overscroll).clamp(pos.minScrollExtent, pos.maxScrollExtent));
          return true;
        }
        if (n is ScrollEndNotification && carrying) {
          carrying = false;
          if (pos is ScrollPositionWithSingleContext) pos.goBallistic(-(n.dragDetails?.primaryVelocity ?? 0));
          return true;
        }
        return false;
      },
      child: widget.child,
    );
  }
}

class PostCard extends StatefulWidget {
  const PostCard({super.key, required this.session, required this.post, required this.onRemoved, this.immersive = false, this.fill = false});
  final bool immersive;
  /// In the pager the photo card fills the page instead of using its own shape.
  final bool fill;
  final Session session;
  final Map<String, dynamic> post;
  final VoidCallback onRemoved;
  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> with SessionBoundState<PostCard> {
  @override Session get viewSession=>widget.session;
  late final String _openingPost=widget.post['public_id'] as String;
  @override bool get sessionActive=>super.sessionActive && id==_openingPost;
  DialogRoute<bool>? _deleteDialog;
  bool _deleting=false,_saving=false;
  void _closeDelete(){
    final route=_deleteDialog;_deleteDialog=null;
    Future.microtask((){if(route!=null && route.isActive)route.navigator?.removeRoute(route);});
  }
  @override void sessionRetired(){_closeDelete();}
  @override void dispose(){_closeDelete();super.dispose();}
  late int comments = (widget.post['comments_count'] as num?)?.toInt() ?? 0;
  late int _likes = (widget.post['likes_count'] as num?)?.toInt() ?? 0;
  @override
  void didUpdateWidget(PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (sessionActive && !identical(oldWidget.post, widget.post)) {
      comments = (widget.post['comments_count'] as num?)?.toInt() ?? 0;
      _likes = (widget.post['likes_count'] as num?)?.toInt() ?? 0;
    }
  }

  String get id => widget.post['public_id'] as String;
  Map<String, dynamic> get author => (widget.post['author'] as Map).cast<String, dynamic>();

  Future<void> _delete() async {
    if(!mounted || !sessionActive || _deleting)return;
    _deleting=true;
    final route=DialogRoute<bool>(context:context,builder:(c)=>AlertDialog(
      title:Text(t_('Delete post?')),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(t_('Cancel'))),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(t_('Delete')))],
    ));
    _deleteDialog=route;
    try{
      final ok=await Navigator.of(context,rootNavigator:true).push<bool>(route);
      if(ok!=true || !mounted || !sessionActive)return;
      await widget.session.call('DELETE','/posts/$id');
      if (mounted && sessionActive) {
        UploadCenter.of(widget.session).forgetConfirmedPost(id);
        widget.onRemoved();
      }
    }catch(e){if(mounted && sessionActive)showError(context,e);}
    finally{if(identical(_deleteDialog,route))_deleteDialog=null;_deleting=false;}
  }

  PopupMenuItem<String> shareItem() => PopupMenuItem(value: 'share', enabled: widget.post['can_share_to_chat'] != false, child: Text(t_('Share to chat')));

  PopupMenuItem<String> saveItem() => PopupMenuItem(value: 'save', child: Text(widget.post['saved'] == true ? t_('Remove from saved') : t_('Save')));

  Future<void> _toggleSave() async {
    if(!mounted || !sessionActive || _saving)return;
    _saving=true;
    final sourcePost = widget.post;
    final was = widget.post['saved'] == true;
    setState(() => widget.post['saved'] = !was);
    try {
      await widget.session.call(was ? 'DELETE' : 'POST', '/posts/$id/save');
      if (mounted && sessionActive) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(was ? t_('Removed from saved') : t_('Saved'))));
    } catch (e) {
      if (!mounted || !sessionActive) return;
      if (identical(sourcePost, widget.post)) setState(() => widget.post['saved'] = was);
      showError(context, e);
    }finally{_saving=false;}
  }

  Future<void> _menu(String v) async {
    if(!mounted || !sessionActive)return;
    if(v=='discovery'){
      if(!widget.session.discoveryEnabled || author['public_id']!=widget.session.user?['public_id'])return;
      return Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>DiscoveryConsentPage(session:widget.session,postId:id,sourceAvailable:()=>widget.session.discoveryEnabled)));
    }
    if (v == 'save') return _toggleSave();
    if (v == 'share') return shareToChat(context, widget.session, id);
    if (v == 'delete') return _delete();
    if (v == 'report') return reportFlow(context, widget.session, 'post', id,isActive:()=>mounted && sessionActive);
    if (v == 'block') {
      if (await blockFlow(context, widget.session, author['username'].toString(),isActive:()=>mounted && sessionActive) && mounted && sessionActive) widget.onRemoved();
    }
  }

  bool _openingComments = false;
  int _commentRead = 0;
  void _comments() async {
    if (!mounted || !sessionActive || _openingComments || ModalRoute.of(context)?.isCurrent != true) return;
    _openingComments = true;
    final commentRead = ++_commentRead;
    int? resultDelta;
    try {
    resultDelta = await showReviewedGlassSheet<int>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => CommentsSheet(session: widget.session, postId: id, postAuthorId: author['public_id'].toString()),
    );
    } finally { _openingComments = false; }
    final added = resultDelta;
    if (!mounted || !sessionActive) return;
    if (added != null && added != 0) setState(() => comments = (comments + added).clamp(0, 1 << 31));
    try {
      final sourcePost = widget.post;
      final result = await widget.session.call('GET', '/posts/$id') as Map;
      if (!mounted || !sessionActive || !identical(sourcePost, widget.post) || commentRead != _commentRead) return;
      final count = (result['post'] as Map)['comments_count'] as int;
      if (mounted && sessionActive) setState(() => comments = count);
    } catch (_) { /* Keep the last known count until the next feed refresh. */ }
  }

  void _openAuthor() {if(mounted && sessionActive)Navigator.of(context).push(MaterialPageRoute(builder: (_) => UserProfilePage(session: widget.session, username: author['username'].toString())));}
  void _gift(){if(mounted && sessionActive)showGiftSheet(context,widget.session,id,author['username'].toString());}

  Widget _tag(String tag) => InkWell(
        onTap: () {if(mounted && sessionActive)Navigator.of(context).push(MaterialPageRoute(builder: (_) => HashtagPage(session: widget.session, tag: tag)));},
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text('#$tag', style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600))),
      );

  @override
  Widget build(BuildContext context) {
    if(!sessionActive)return const SizedBox.shrink();
    final p = widget.post;
    final mine = author['public_id'] == widget.session.user?['public_id'];
    final media = (p['media'] as List).cast<Map<String, dynamic>>();
    final images = media.where((m) => m['type'] == 'image').toList();
    final videos = media.where((m) => m['type'] != 'image').toList();
    final body = (p['body'] ?? '').toString();
    final bodyLower = body.toLowerCase();
    final tags = ((p['hashtags'] as List?)?.map((e) => e.toString()).toList() ?? <String>[]).where((tg) => !bodyLower.contains('#${tg.toLowerCase()}')).toList();
    final scheme = Theme.of(context).colorScheme;
    final name = (author['name'] ?? '').toString().isEmpty ? '@${author['username']}' : author['name'].toString();
    final location = (p['location'] ?? '').toString();
    final hasMedia = images.isNotEmpty || videos.isNotEmpty;
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    if (widget.immersive && images.isNotEmpty && videos.isEmpty) {
      return _immersive(images, name, body, mine, scheme);
    }
    return Container(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)))),
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
            child: Row(children: [
              GestureDetector(onTap: _openAuthor, child: Avatar(user: author, radius: 18)),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: _openAuthor,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, height: 1.2)),
                    Text(location.isNotEmpty ? location : (name != '@${author['username']}' ? '@${author['username']} \u00b7 ${ago((p['created_at'] ?? '').toString())}' : ago((p['created_at'] ?? '').toString())), maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                  ]),
                ),
              ),
              SizedBox(width: 40, height: 40, child: PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                iconSize: 20,
                icon: PhIcon('dots-three', color: scheme.onSurfaceVariant),
                onSelected: _menu,
                itemBuilder: (_) => mine
                    ? [saveItem(), shareItem(), if(widget.session.discoveryEnabled) PopupMenuItem(value:'discovery',child:Text(t_('Discovery settings'))), PopupMenuItem(value: 'delete', child: Text(t_('Delete')))]
                    : [saveItem(), shareItem(), PopupMenuItem(value: 'report', child: Text(t_('Report'))), PopupMenuItem(value: 'block', child: Text(t_('Block')))],
              )),
            ]),
          ),
          if (body.isNotEmpty && !hasMedia) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text(body, style: Theme.of(context).textTheme.bodyLarge)),
          if (p['poll'] is Map) Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 8), child: PollCard(key: ValueKey(p['public_id']), session: widget.session, post: p)),
          if (tags.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), child: Wrap(spacing: 10, children: [for (final tg in tags.take(4)) _tag(tg)])),
          if (images.isNotEmpty) Padding(
            padding: const EdgeInsets.only(top: 10),
            child: ClipRRect(borderRadius: BorderRadius.zero, child: SizedBox(
              height: 360,
              child: PhotoGallery(key: ValueKey('photos-$id'), urls: images.map((m) => m['url'] as String).toList(), provider: feedImageProvider),
            )),
          ),
          for (final v in videos) Padding(padding: const EdgeInsets.only(top: 10), child: VideoTile(url: v['url'] as String, posterUrl: v['thumbnail_url'] as String?)),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
            child: Row(
              children: [
                // Scale the labeled actions down on small phones with large text
                // instead of overflowing the share/save icons off the edge.
                Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Row(children: [
                  ReactionButton(session: widget.session, post: widget.post, showCount: false, onCount: (n) { if (mounted && sessionActive) setState(() => _likes = n); }),
                  TextButton.icon(onPressed: _comments, icon: const PhIcon('chat-teardrop', size: 24), label: Text('$comments')),
                  if (!mine)
                    TextButton.icon(
                      onPressed: _gift,
                      // Read-only until the server gift path is verified: lock badge, honest sheet copy.
                      icon: const _LockedGiftIcon(size: 20),
                      label: Text(t_('Gift')),
                    ),
                ]))),
                if (widget.post['can_share_to_chat'] != false)
                  IconButton(tooltip: t_('Share to chat'), icon: const PhIcon('paper-plane-tilt', size: 24), onPressed: () => _menu('share')),
                IconButton(tooltip: widget.post['saved'] == true ? t_('Remove from saved') : t_('Save'), icon: PhIcon('bookmark-simple', size: 24, color: widget.post['saved'] == true ? scheme.primary : null), onPressed: _toggleSave),
              ],
            ),
          ),
          if (_likes > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Text('$_likes ${t_('likes')}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            ),
          if (body.isNotEmpty && hasMedia)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${(p['author'] as Map)['username']} ', style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: body),
                ]),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.3),
              ),
            ),
        ],
      ),
    );
  }

  Widget _immersive(List<Map<String, dynamic>> images, String name, String body, bool mine, ColorScheme scheme) {
    final p = widget.post;
    const shadow = [Shadow(blurRadius: 6, color: Colors.black54)];
    Widget railItem(String icon, String label, VoidCallback onTap) => InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                PhIcon(icon, size: 28, color: Colors.white),
                const SizedBox(height: 3),
                Text(label, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: _shape(
          Stack(fit: StackFit.expand, children: [
            PhotoGallery(key: ValueKey('photos-$id'), urls: images.map((m) => m['url'] as String).toList(), provider: feedImageProvider),
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0.0, 0.4, 0.7, 1.0], colors: [Color(0x00000000), Color(0x00000000), Color(0x99000000), Color(0xE6000000)])),
              ),
            ),
            const Positioned(
              right: 0, top: 0, bottom: 0, width: 84,
              child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(
                gradient: LinearGradient(colors: [Colors.transparent, Color(0x77000000)]),
              ))),
            ),

            Positioned(
              right: 8,
              bottom: 16,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ReactionButton(session: widget.session, post: p, dark: true),
                const SizedBox(height: 8),
                railItem('chat-teardrop', '$comments', _comments),
                if (!mine) ...[
                  const SizedBox(height: 8),
                  railItem('gift', t_('Gift'), _gift),
                ],
              ]),
            ),
            Positioned(
              left: 14,
              right: 76,
              bottom: 14,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  GestureDetector(onTap: _openAuthor, child: Avatar(user: author, radius: 18)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: _openAuthor,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15, shadows: shadow)),
                        Text(ago((p['created_at'] ?? '').toString()), style: const TextStyle(color: Colors.white70, fontSize: 12, shadows: shadow)),
                      ]),
                    ),
                  ),
                  SizedBox(width: 36, height: 36, child: PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    iconSize: 20,
                    icon: const PhIcon('dots-three', color: Colors.white),
                    onSelected: _menu,
                    itemBuilder: (_) => mine
                        ? [saveItem(), shareItem(), if(widget.session.discoveryEnabled) PopupMenuItem(value:'discovery',child:Text(t_('Discovery settings'))), PopupMenuItem(value: 'delete', child: Text(t_('Delete')))]
                        : [saveItem(), shareItem(), PopupMenuItem(value: 'report', child: Text(t_('Report'))), PopupMenuItem(value: 'block', child: Text(t_('Block')))],
                  )),
                ]),
                if (body.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: FullCaption(session: widget.session, text: body, author: (p['author'] as Map)['username'].toString(), style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.3, shadows: shadow))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _shape(Widget child) {
    if (widget.fill) return SizedBox.expand(child: child);
    final k = MediaQuery.textScalerOf(context).scale(14) / 14;
    return AspectRatio(aspectRatio: 0.8 / (k > 1.15 ? k * 0.9 : 1.0), child: child);
  }


}

/// Gift affordance with a lock badge: visible but read-only while gift sending
/// stays unverified (money-off safeguard). The sheet explains the state.
class _LockedGiftIcon extends StatelessWidget {
  const _LockedGiftIcon({this.size = 20});
  final double size;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(width: size, height: size, child: Stack(children: [
      Positioned(left: 0, top: 0, child: PhIcon('gift', size: size * .9)),
      Positioned(right: 0, bottom: 0, child: Container(
        decoration: BoxDecoration(color: scheme.surface, shape: BoxShape.circle),
        child: PhIcon('lock-simple', size: size * .55, color: scheme.onSurfaceVariant),
      )),
    ]));
  }
}

class CommentsSheet extends StatefulWidget {
  const CommentsSheet({super.key, required this.session, required this.postId, required this.postAuthorId});
  final Session session;
  final String postId;
  final String postAuthorId;
  @override
  State<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<CommentsSheet> with SessionBoundState<CommentsSheet> {
  late final String _openingPost=widget.postId;
  @override
  Session get viewSession=>widget.session;
  @override
  bool get sessionActive=>super.sessionActive && widget.postId==_openingPost;
  @override
  void sessionRetired(){
    input.clear();items.clear();deleting.clear();local.clear();removed.clear();replyTo=null;
    error=null;nextCursor=null;delta=0;canComment=false;loading=false;sending=false;
    closing=false;uncertain=false;replyGone=false;retryRefresh=false;
  }

  final items = <Map<String, dynamic>>[];
  final input = TextEditingController();
  final scroll = ScrollController();
  final deleting = <String>{};
  final local = <String>{};
  final removed = <String>{};
  bool canComment = true;
  bool loading = false;
  bool sending = false;
  bool closing = false;
  bool uncertain = false;
  bool replyGone = false;
  String? error;
  String? nextCursor;
  bool retryRefresh = false;
  int delta = 0;
  Map<String, dynamic>? replyTo;

  String get _cacheKey => '${widget.session.user?['public_id']}:${widget.postId}';

  @override
  void initState() {
    super.initState();
    final snap = widget.session.commentsCache[_cacheKey];
    if (snap != null) {
      items.addAll((snap['items'] as List).map((c) => Map<String, dynamic>.from(c as Map)));
      nextCursor = snap['next_cursor'] as String?;
      canComment = snap['can_comment'] != false;
      _load(refresh: true);
    } else {
      _load();
    }
  }
  @override
  void dispose() { input.dispose(); scroll.dispose(); super.dispose(); }

  Future<void> _load({bool refresh = false}) async {
    if (loading || !sessionActive) return;
    setState(() { loading = true; error = null; retryRefresh = refresh; });
    try {
      final j = await widget.session.call('GET', '/posts/${widget.postId}/comments', query: {if (!refresh && nextCursor != null) 'cursor': nextCursor!}) as Map<String, dynamic>;
      if (!mounted || !sessionActive) return;
      if(j['can_comment'] != null && j['can_comment'] is! bool) { throw const FormatException('Invalid comment permission'); }
      final nextCanComment = j['can_comment'] != false;
      final parsed = (j['data'] as List).cast<Map<String, dynamic>>().toList();
      if(parsed.any((c) => c['public_id'] is! String || (c['public_id'] as String).trim().isEmpty ||
          c['body'] is! String || (c['parent_id'] != null && c['parent_id'] is! String) ||
          c['author'] is! Map || (c['author'] as Map)['public_id'] is! String ||
          (c['author'] as Map)['username'] is! String ||
          ((c['author'] as Map)['avatar_url'] != null && (c['author'] as Map)['avatar_url'] is! String))) {
        throw const FormatException('Invalid comment row');
      }
      final incoming = parsed.where((c) => !removed.contains(c['public_id']) && !removed.contains(c['parent_id'])).toList();
      final cursor = j['next_cursor'] as String?;
      canComment = nextCanComment;
      if (refresh) items.removeWhere((c) => !local.contains(c['public_id']));
      final known = items.map((c) => c['public_id']).toSet();
      final fresh = incoming.where((c) => known.add(c['public_id'])).toList();
      final firstLocal = items.indexWhere((c) => local.contains(c['public_id']));
      items.insertAll(firstLocal < 0 ? items.length : firstLocal, fresh);
      nextCursor = cursor;
      widget.session.commentsCache[_cacheKey] = {'items': items.map((c) => Map<String, dynamic>.from(c)).toList(), 'next_cursor': nextCursor, 'can_comment': canComment};
    } catch (e) {
      if (mounted && sessionActive) error = e is ApiError ? t_(e.message) : t_('Comments could not be loaded.');
    } finally { if (mounted && sessionActive) setState(() => loading = false); }
  }

  Future<void> _send() async {
    final tx = input.text.trim();
    if (!sessionActive || !canComment || tx.isEmpty || sending || deleting.isNotEmpty || uncertain || replyGone) return;
    final parent = replyTo;
    setState(() => sending = true);
    try {
      final j = await widget.session.call('POST', '/posts/${widget.postId}/comments', body: {'body': tx, if (parent != null) 'parent_id': parent['public_id']}) as Map<String, dynamic>;
      if (!mounted || !sessionActive) return;
      final c = (j['comment'] as Map).cast<String, dynamic>();
      if (c['public_id'] is! String || (c['public_id'] as String).isEmpty || c['body'] is! String || c['author'] is! Map) throw const FormatException('Incomplete comment response');
      final receiptAuthor = c['author'] as Map;
      if(receiptAuthor['username'] is! String || (receiptAuthor['username'] as String).trim().isEmpty ||
          (receiptAuthor['avatar_url'] != null && receiptAuthor['avatar_url'] is! String)) {
        throw const FormatException('Invalid confirmed comment author');
      }
      if(c['body'] != tx) { throw const FormatException('Comment confirmation has different text'); }
      if ((c['author'] as Map)['public_id'] != widget.session.user?['public_id']) throw const FormatException('Comment confirmation belongs to another author');
      if (c['parent_id'] != parent?['public_id']) {
        throw const FormatException('Comment confirmation belongs to another thread');
      }
      if (!items.any((item) => item['public_id'] == c['public_id'])) items.add(c);
      local.add(c['public_id'].toString());
      input.clear(); delta++; replyTo = null;
      showInfo(context, t_('Comment posted.'));
    } catch (e) {
      if (!mounted || !sessionActive) return;
      uncertain = e is! ApiError || e.status == null || e.status! >= 500;
      showError(context, e is ApiError ? e : ApiError(t_('The comment result is unknown.')));
      if (uncertain) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && sessionActive && scroll.hasClients) scroll.jumpTo(0); });
    } finally { if (mounted && sessionActive) setState(() => sending = false); }
  }

  Future<void> _delete(Map<String, dynamic> c) async {
    final id = c['public_id'].toString();
    if (!sessionActive || sending || deleting.isNotEmpty) return;
    setState(() => deleting.add(id));
    try {
      final result = await widget.session.call('DELETE', '/comments/$id');
      if (!mounted || !sessionActive) return;
      removed.add(id);
      final before = items.length;
      items.removeWhere((x) => x['public_id'] == id || x['parent_id'] == id);
      final count = result is Map && result['deleted_count'] is int ? result['deleted_count'] as int : before - items.length;
      delta -= count;
      if (replyTo?['public_id'] == id) replyGone = true;
    } catch (e) { if (mounted && sessionActive) showError(context, e); }
    finally { if (mounted && sessionActive) setState(() => deleting.remove(id)); }
  }

  Future<void> _close() async {
    if (!sessionActive) {if(mounted)Navigator.of(context).pop();return;}
    if (closing) return;
    if (sending || deleting.isNotEmpty) { showInfo(context, t_('Your comment is still updating.')); return; }
    if (input.text.trim().isNotEmpty) {
      closing = true;
      final discard = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(t_('Discard this draft?')),
        content: Text(t_('Leaving will remove this draft from this screen.')),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t_('Keep editing'))), TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t_('Discard')))],
      ));
      closing = false;
      if (discard != true) return;
    }
    if (mounted && sessionActive) Navigator.of(context).pop(delta);
  }

  @override
  Widget build(BuildContext context) {
    if(!sessionActive)return retiredSessionView();
    final me = widget.session.user?['public_id'];
    final children = <String, List<Map<String, dynamic>>>{};
    final roots = <Map<String, dynamic>>[];
    for (final c in items) {
      if (c['parent_id'] == null) { roots.add(c); }
      else { children.putIfAbsent(c['parent_id'].toString(), () => []).add(c); }
    }
    final rows = <(Map<String, dynamic>, bool)>[];
    for (final c in roots) { rows.add((c, false)); for (final r in children[c['public_id']] ?? <Map<String, dynamic>>[]) { rows.add((r, true)); } }
    Widget tile(Map<String, dynamic> c, {bool reply = false}) {
      final a = (c['author'] as Map).cast<String, dynamic>();
      final canDelete = a['public_id'] == me || widget.postAuthorId == me;
      return Padding(padding: EdgeInsets.fromLTRB(reply ? 36 : 16, 12, 12, 0), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 3, right: 10), child: Avatar(user: a, radius: reply ? 12 : 16)),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('@${a['username']}  ·  ${ago(c['created_at'].toString())}', style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(c['body'].toString(), style: Theme.of(context).textTheme.bodyMedium),
          Wrap(children: [
            if (!reply) TextButton(onPressed: !canComment || sending || deleting.isNotEmpty || uncertain ? null : () => setState(() { replyTo = c; replyGone = false; }), child: Text(t_('Reply'))),
            if (canDelete) IconButton(tooltip: t_('Delete'), icon: const PhIcon('trash', size: 18), onPressed: sending || deleting.isNotEmpty ? null : () => _delete(c)),
          ]),
        ])),
      ]));
    }

    final list = <Widget>[
      if (uncertain) Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t_('This comment may already be posted.')),
        Wrap(spacing: 8, children: [
          TextButton(onPressed: loading ? null : () => _load(refresh: true), child: Text(t_('Check comments'))),
          TextButton(onPressed: () async {
            final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(scrollable: true,
              title: Text(t_('Write another comment?')),
              content: Text(t_('The earlier attempt may already be posted. Check it first to avoid a duplicate. Your current draft will be kept.')),
              actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t_('Cancel'))), TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t_('New comment')))],
            ));
            if (yes == true && mounted && sessionActive) setState(() => uncertain = false);
          }, child: Text(t_('New comment'))),
        ]),
      ])),
      if (items.isEmpty && !loading && error == null) EmptyState(icon: Ph.mode_comment_outlined, title: t_('No comments yet'), hint: t_('Say something kind.')),
      for (final row in rows) tile(row.$1, reply: row.$2),
      if (loading && items.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
      if (loading && items.isNotEmpty) const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: LinearProgressIndicator()),
      if (!loading && (error != null || nextCursor != null)) Padding(padding: const EdgeInsets.all(12), child: Column(children: [
        if (error != null) Text(error!),
        TextButton(onPressed: () => _load(refresh: error != null && retryRefresh), child: Text(t_(error != null ? 'Try again' : 'Load more comments'))),
      ])),
    ];
    return PopScope(canPop: false, onPopInvokedWithResult: (didPop, _) { if (!didPop) _close(); }, child: SafeArea(top: false, child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(height: MediaQuery.sizeOf(context).height * 0.72, child: LayoutBuilder(builder: (context, bounds) => Column(children: [
        Row(children: [const SizedBox(width: 16), Expanded(child: Text(t_('Comments'), style: Theme.of(context).textTheme.titleMedium)), IconButton(tooltip: t_('Refresh comments'), onPressed: loading ? null : () => _load(refresh: true), icon: const PhIcon('arrow-clockwise')), IconButton(tooltip: t_('Close comments'), onPressed: _close, icon: const PhIcon('x'))]),
        Expanded(child: ListView.builder(controller: scroll, itemCount: list.length, itemBuilder: (_, i) => list[i])),
        ConstrainedBox(constraints: BoxConstraints(maxHeight: bounds.maxHeight * 0.6), child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (!canComment) Padding(padding: const EdgeInsets.all(12), child: Text(t_('Comments are limited by this member.'))),
          if (replyGone) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(t_('Original comment removed. Choose another reply or cancel.'))),
          if (replyTo != null) Padding(padding: const EdgeInsets.only(left: 16), child: Row(children: [Expanded(child: Text('${t_('Replying to')} @${(replyTo!['author'] as Map)['username']}', maxLines: 2, overflow: TextOverflow.ellipsis)), IconButton(tooltip: t_('Cancel reply'), icon: const PhIcon('x'), onPressed: sending || deleting.isNotEmpty || uncertain ? null : () => setState(() { replyTo = null; replyGone = false; }))])),
          Padding(key: const ValueKey('comment-composer'), padding: const EdgeInsets.all(8), child: Row(children: [
            Expanded(child: TextField(controller: input, enabled: canComment && !sending && deleting.isEmpty, maxLength: 1000, minLines: 1, maxLines: 3, decoration: InputDecoration(hintText: t_('Add a comment'), counterText: '', border: const OutlineInputBorder()), onSubmitted: (_) => _send())),
            IconButton(tooltip: t_('Send comment'), onPressed: !canComment || sending || deleting.isNotEmpty || uncertain || replyGone ? null : _send, icon: sending ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const PhIcon('paper-plane-tilt-fill')),
          ])),
        ]))),
      ]))),
    )));

  }
}

class HashtagPage extends StatelessWidget {
  const HashtagPage({super.key, required this.session, required this.tag});
  final Session session;
  final String tag;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: ReviewedAppBar(title: Text('#$tag')),
        body: FeedList(session: session, query: {'hashtag': tag}, emptyIcon: Ph.tag, emptyTitle: t_('No posts with {tag} yet').replaceFirst('{tag}', '#$tag')),
      );
}

class ComposePage extends StatefulWidget {
  const ComposePage({super.key, required this.session, this.startWithVideo = false, this.backgroundUpload = false, this.initialLocalDraft, this.initialMediaDraft, this.savedMediaFiles});
  final Session session;
  final bool startWithVideo;
  final bool backgroundUpload;
  final CreatorDraft? initialLocalDraft;
  final CreatorMediaDraft? initialMediaDraft;
  final List<XFile>? savedMediaFiles;
  @override
  State<ComposePage> createState() => _ComposePageState();
}

class _ComposePageState extends State<ComposePage> {
  final text = TextEditingController();
  List<XFile> images = [];
  int _mediaSelectionRevision = 0;
  XFile? video;
  bool busy = false;
  bool handedOff = false;
  String intent = newUploadIntent();
  UploadError? uploadError;
  final _posters = <String, Future<Uint8List?>>{};
  Future<Uint8List?> _poster(XFile file) => _posters.putIfAbsent(file.path, () => VideoPoster.fromPath(file.path));
  List<TextEditingController>? pollOptions;
  String? _draftOwner, _localDraftId, _localDraftRevision, _savedFingerprint;
  bool _savingDraft = false;
  CreatorMediaDraft? _mediaDraft;
  late final int _draftGeneration;
  bool get _draftAccountChanged => _draftOwner != null && (widget.session.user?['public_id'] != _draftOwner || widget.session.generation!=_draftGeneration);
  void _draftSessionChanged() { if (mounted) setState(() {}); }
  String get _fingerprint => jsonEncode([_mediaSelectionRevision,text.text, pollOptions?.map((c) => c.text).toList(),images.map((f)=>f.path+f.name).toList(),video?.path,video?.name]);
  bool get _unsaved => _savedFingerprint != _fingerprint && (images.isNotEmpty || video != null || text.text.trim().isNotEmpty || pollOptions != null);
  Future<void> _saveDraft() async {
    if (_savingDraft || busy || handedOff) return;
    final owner = _draftOwner;
    if (owner == null || _draftAccountChanged) { showError(context, t_('Sign in to save drafts on this device.')); return; }
    if (images.isNotEmpty || video != null) {
      final generation=widget.session.generation;
      final caption=text.text;final picked=List<XFile>.from(video==null?images:[video!]);final isVideo=video!=null;
      final snapshot=_fingerprint;
      setState(()=>_savingDraft=true);
      try{
        final saved=await const CreatorMediaDraftStore().save(owner,text:caption,video:isVideo,files:picked,id:_mediaDraft?.id,expectedRevision:_mediaDraft?.revision,expectedStamp:_mediaDraft?.stamp);
        if(!mounted || generation!=widget.session.generation || widget.session.user?['public_id']!=owner)return;
        setState((){_mediaDraft=saved;_savedFingerprint=snapshot;});
        showInfo(context,t_('Media draft saved on this device. Nothing was posted.'));
      }catch(e){if(mounted && generation==widget.session.generation)showError(context,e);}
      finally{if(mounted)setState(()=>_savingDraft=false);}
      return;
    }
    final snapshot = _fingerprint;
    setState(() => _savingDraft = true);
    try {
      final saved = await const CreatorDraftStore().save(owner, id: _localDraftId, expectedRevision: _localDraftRevision, text: text.text, options: pollOptions?.map((c) => c.text).toList());
      if (!mounted || _draftAccountChanged || widget.session.user?['public_id'] != owner) return;
      setState(() { _mediaDraft=null; _localDraftId = saved.id; _localDraftRevision = saved.revision; _savedFingerprint = snapshot; });
      showInfo(context, t_('Draft saved on this device. Find it in Settings > Saved drafts. Nothing was posted.'));
    } catch (error) { if (mounted && widget.session.user?['public_id'] == owner) showError(context, error); }
    finally { if (mounted) setState(() => _savingDraft = false); }
  }

  @override
  void dispose() {
    widget.session.removeListener(_draftSessionChanged);
    text.dispose();
    for (final option in pollOptions ?? <TextEditingController>[]) { option.dispose(); }
    super.dispose();
  }

  void _poll() {
    if (images.isNotEmpty || video != null) { showError(context, 'Remove media before adding a poll.'); return; }
    setState(() => pollOptions = [TextEditingController(), TextEditingController()]);
  }

  void _removePoll() {
    final old = pollOptions;
    FocusScope.of(context).unfocus();
    setState(() => pollOptions = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in old ?? <TextEditingController>[]) { c.dispose(); }
    });
  }

  @override
  void initState() {
    super.initState();
    _draftGeneration=widget.session.generation;
    _draftOwner = widget.session.user?['public_id'] as String?;
    widget.session.addListener(_draftSessionChanged);
    _mediaDraft=widget.initialMediaDraft;
    if(_mediaDraft!=null){
      if(_mediaDraft!.story)throw StateError('Open story drafts in the story editor');
      text.text=_mediaDraft!.text;
      final files=widget.savedMediaFiles??<XFile>[];
      if(_mediaDraft!.video){video=files.single;}else{images=List.from(files);}
      _savedFingerprint=_fingerprint;
    }
    final draft = widget.initialLocalDraft;
    if (draft != null) {
      text.text = draft.text; _localDraftId = draft.id; _localDraftRevision = draft.revision;
      pollOptions = draft.options?.map((v) => TextEditingController(text: v)).toList();
      _savedFingerprint = _fingerprint;
    }
    if (widget.backgroundUpload || _mediaDraft!=null) UploadCenter.of(widget.session);
    if (widget.startWithVideo && _mediaDraft==null) WidgetsBinding.instance.addPostFrameCallback((_) => _pickVideo());
  }

  // One small control on the first photo, not its own row.
  Widget _removeMediaPill() => Material(
    color: Colors.black.withValues(alpha: 0.62),
    shape: const StadiumBorder(),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: busy || _savingDraft ? null : () => setState(() { images = []; video = null; }),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const PhIcon('x', size: 14, color: Colors.white),
            const SizedBox(width: 6),
            Text(t_('Remove media'), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    ),
  );

  bool _choosingMedia = false;
  Future<List<CreatorMedia>?> _chooseMedia(CreatorKind kind) async {
    if (!mounted || _choosingMedia || busy || _savingDraft || handedOff || _draftAccountChanged || ModalRoute.of(context)?.isCurrent != true) return null;
    _choosingMedia = true;
    try { return await chooseCreatorMedia(context,kind); }
    finally { _choosingMedia = false; }
  }

  Future<void> _pick() async {
    final chosen = await _chooseMedia(CreatorKind.post);
    final fs = chosen?.map((m) => m.file).toList() ?? <XFile>[];
    if (fs.isEmpty || !mounted || _savingDraft || _draftAccountChanged) return;
    setState(() {
      ++_mediaSelectionRevision;
      images = fs.take(4).toList();
      video = null;
    });
  }

  Future<void> _pickVideo() async {
    final chosen = await _chooseMedia(CreatorKind.reel);
    final f = chosen == null || chosen.isEmpty ? null : chosen.first.file;
    if (f == null || !mounted || _savingDraft || _draftAccountChanged) return;
    if (await f.length() > 25 * 1024 * 1024) {
      if (mounted) showError(context, 'That video is over 25 MB. Pick a shorter one.');
      return;
    }
    if (!mounted || _savingDraft || _draftAccountChanged) return;
    setState(() {
      ++_mediaSelectionRevision;
      video = f;
      images = [];
    });
  }

  Future<void> _post() async {
    if (busy || _savingDraft || uploadError?.terminal == true) return;
    if (_draftAccountChanged) { showError(context, 'This draft belongs to another signed-in session. Close it and sign in again.'); return; }
    final body = text.text.trim();
    final options = pollOptions?.map((c) => c.text.trim()).toList();
    if (options != null && !widget.session.pollsEnabled) { showError(context, t_('Polls are not available for this session. Keep the draft or remove the poll to post text.')); return; }
    if (options != null && (body.isEmpty || options.any((v) => v.isEmpty) || options.map((v) => v.toLowerCase()).toSet().length != options.length)) {
      showError(context, t_('Add a question and different, non-empty options.')); return;
    }
    if (body.isEmpty && images.isEmpty && video == null) {
      showError(context, 'Write something or add a photo or video.');
      return;
    }
    final saved=_mediaDraft;
    if(saved!=null){
      if(_savedFingerprint!=_fingerprint){showError(context,t_('Save media changes before posting this draft.'));return;}
      if(saved.attempted){showError(context,t_('This saved draft may already be posted. Check your profile before preparing a separate upload.'));return;}
      final center=UploadCenter.of(widget.session);
      if(center.occupied){showInfo(context,t_('Check the current upload before starting another.'));return;}
      final generation=widget.session.generation;final owner=_draftOwner;
      if(owner==null)return;
      setState(()=>_savingDraft=true);
      try{
        final marked=await const CreatorMediaDraftStore().attempted(owner,saved,value:true);
        if(!mounted || generation!=widget.session.generation || widget.session.user?['public_id']!=owner)return;
        setState(()=>_mediaDraft=marked);
        final frozen=await const CreatorMediaDraftStore().open(owner,marked);
        if(!mounted || generation!=widget.session.generation || widget.session.user?['public_id']!=owner)return;
        setState((){_mediaDraft=marked;if(marked.video){video=frozen.single;images=[];}else{images=List.from(frozen);video=null;}_savedFingerprint=_fingerprint;});
      }catch(e){if(mounted)showError(context,e);return;}
      finally{if(mounted)setState(()=>_savingDraft=false);}
      // Mark BEFORE handing work off. A crash here pauses recovery even when
      // no request began, never assumes an unconfirmed upload is safe to resend.
    }
    if (widget.backgroundUpload) {
      final center = UploadCenter.of(widget.session);
      final picked = List<XFile>.unmodifiable(video == null ? images : [video!]);
      final isReel = video != null;
      final originalIntent = intent;
      final generation = center.generation;
      final owner = widget.session.user?['public_id'];
      final originalOptions = options == null ? null : List<String>.unmodifiable(options);
      // Files are read once; replay uses the same bytes, text, kind and intent.
      Future<List<UploadFile>>? snapshot;
      Future<List<UploadFile>> prepare() async {
        final result = <UploadFile>[];
        for (final file in picked) {
          final data = await file.readAsBytes();
          if (data.length > 25 * 1024 * 1024) throw ApiError('That file is over 25 MB. Choose a smaller one.');
          result.add(UploadFile(data, mimeFor(file.name, video: isReel), file.name, poster: isReel && widget.session.videoPostersEnabled ? await _poster(file) : null));
        }
        return List.unmodifiable(result);
      }
      final session = widget.session;
      final started = center.start(isReel ? 'reel' : 'post', () async {
        snapshot ??= prepare();
        final files = await snapshot!;
        if (center.generation != generation || session.user?['public_id'] != owner) throw ApiError('Please sign in again.', 401);
        center.sending();
        return session.createPost(body, files: files, reel: isReel, pollOptions: originalOptions, intent: originalIntent);
      });
      if (!started) { showInfo(context, 'Check the current upload before starting another.'); return; }
      setState(() => handedOff = true);
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.of(context).pop();
      return;
    }
    setState(() { busy = true; uploadError = null; });
    try {
      final files = <UploadFile>[];
      for (final f in images) {
        files.add(UploadFile(await f.readAsBytes(), mimeFor(f.name), f.name));
      }
      if (video != null) files.add(UploadFile(await video!.readAsBytes(), mimeFor(video!.name, video: true), video!.name, poster: widget.session.videoPostersEnabled ? await _poster(video!) : null));
      final post = await widget.session.createPost(body, files: files, reel: video != null, pollOptions: options, intent: intent);
      if (mounted) Navigator.of(context).pop(post);
    } catch (e) {
      if (mounted) {
        setState(() { busy = false; uploadError = e is UploadError ? e : null; });
        if (e is! UploadError) showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_draftAccountChanged) return Scaffold(appBar: ReviewedAppBar(title: Text(t_('Local draft'))), body: Padding(padding: const EdgeInsets.all(20), child: Text(t_('This editor belongs to another signed-in session. Close it and sign in again to continue.'))));
    return DraftExitGuard(
      hasChanges: !handedOff && _unsaved,
      busy: busy || _savingDraft,
      child: Scaffold(
      appBar: ReviewedAppBar(title: Text(t_('New post')), actions: [
        IconButton(tooltip: t_(images.isNotEmpty || video!=null?'Save media draft':'Save text draft'), onPressed: busy || _savingDraft || handedOff ? null : _saveDraft, icon: const PhIcon('bookmark-simple')),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Center(child: GlassAction(compact: true, busy: busy, onPressed: busy || _savingDraft || handedOff || _mediaDraft?.attempted==true || uploadError?.terminal == true || (text.text.trim().isEmpty && images.isEmpty && video == null) ? null : _post, label: t_('Post'))),
        ),
      ]),
      body: LayoutBuilder(builder: (context,bounds) {
        final short = bounds.maxHeight < 300;
        Widget layout(Widget child) => short ? child : Expanded(child:child);
        final content = Column(mainAxisSize:short?MainAxisSize.min:MainAxisSize.max,children: [
        if (uploadError != null) UploadNotice(
          message: uploadError!.message,
          openOriginal: uploadError!.resourceId == null ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PostPage(session: widget.session, postId: uploadError!.resourceId!))),
          prepareNew: uploadError!.terminal ? () async {
            if (await confirmNewUpload(context) && mounted) setState(() { intent = newUploadIntent(); uploadError = null; });
          } : null,
          retry: !busy && !uploadError!.terminal ? _post : null,
        ),
        layout(ListView(
        shrinkWrap:short,physics:short?const NeverScrollableScrollPhysics():null,
        padding: const EdgeInsets.all(16),
        children: [
        if(_mediaDraft?.attempted==true) UploadNotice(
          message:'This saved draft may already be posted. Check your profile before preparing a separate upload.',
          newLabel:'Prepare a separate upload',
          prepareNew:busy||_savingDraft?null:()async{
            final draft=_mediaDraft!;final generation=widget.session.generation;final owner=_draftOwner;
            if(!await confirmNewUpload(context) || !mounted || owner==null || generation!=widget.session.generation || _mediaDraft!=draft)return;
            setState(()=>_savingDraft=true);
            try{
              final reset=await const CreatorMediaDraftStore().attempted(owner,draft,value:false);
              if(mounted && generation==widget.session.generation)setState((){_mediaDraft=reset;intent=newUploadIntent();});
            }catch(e){if(mounted && !_draftAccountChanged)showError(context,e);}
            finally{if(mounted)setState(()=>_savingDraft=false);}
          },
        ),
        if (_mediaDraft?.attempted!=true && (widget.initialLocalDraft != null || _mediaDraft!=null)) Padding(padding: const EdgeInsets.all(12), child: Text(t_('Local draft. Posting is manual. The saved copy stays in Drafts until you delete it.'))),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Avatar(user: widget.session.user),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: text, enabled: !busy && !_savingDraft, onChanged: (_) => setState(() {}), autofocus: _mediaDraft==null && widget.initialLocalDraft==null, minLines: 4, maxLines: 10, maxLength: 2000, buildCounter: (_, {required currentLength, required isFocused, maxLength}) => currentLength > 1800 ? Text('$currentLength / $maxLength') : null, style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 18), decoration: const InputDecoration(hintText: 'What is happening? Use #hashtags', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false))),
          ]),
          if (pollOptions != null) ...[
            for (var i = 0; i < pollOptions!.length; i++) Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(controller: pollOptions![i], enabled: !busy && !_savingDraft, onChanged: (_) => setState(() {}), maxLength: 80, decoration: InputDecoration(labelText: '${t_('Option')} ${i + 1}')),
            ),
            Wrap(spacing: 8, children: [
              if (pollOptions!.length < 4) TextButton(onPressed: busy || _savingDraft ? null : () => setState(() => pollOptions!.add(TextEditingController())), child: Text(t_('Add option'))),

            ]),
            Text(t_('One choice per person. Results show counts, not names.')),
          ],
          if (video != null)
            Column(children:[Card(child: ListTile(leading: const PhIcon('video-camera'), title: Text(video!.name, overflow: TextOverflow.ellipsis), subtitle: Text(t_('Posts as a reel')))),if(video!.path.startsWith('draft-memory://'))SizedBox(height:280,child:MemoryVideoPreview(key:ValueKey(video!.path),session:widget.session,file:video!))]),
          if (images.isNotEmpty)
            SizedBox(
              height: 220,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (var i = 0; i < images.length; i++)
                  _ComposePhotoPreview(key: ObjectKey(images[i]), file: images[i], overlay: i == 0 ? _removeMediaPill() : null),
              ]),
            ),
        ],
      )),
        Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (pollOptions != null) TextButton(onPressed: busy || _savingDraft ? null : _removePoll, child: Text(t_('Remove poll'))),
              if (pollOptions == null) TextButton.icon(onPressed: busy || _savingDraft ? null : _pick, icon: const PhIcon('image', size: 20), label: Text(images.isEmpty ? 'Photos' : 'Change photos')),
              if (pollOptions == null) TextButton.icon(onPressed: busy || _savingDraft ? null : _pickVideo, icon: const PhIcon('video-camera', size: 20), label: Text(video == null ? 'Reel' : 'Change video')),
              if (widget.session.pollsEnabled && pollOptions == null) TextButton.icon(onPressed: busy || _savingDraft ? null : _poll, icon: const PhIcon('check', size: 20), label: Text(t_('Poll'))),
              if (video != null) TextButton(onPressed: busy || _savingDraft ? null : () => setState(() { images = []; video = null; }), child: Text(t_('Remove media'))),
            ]),
          ),
        ),
      ]);
        return short ? SingleChildScrollView(child:content) : content;
      }),
    ));
  }
}

// A preview read belongs to the selected file, not every editor rebuild.
// Upload preparation still reads its own authoritative snapshot.
class _ComposePhotoPreview extends StatefulWidget {
  const _ComposePhotoPreview({super.key, required this.file, this.overlay});
  final XFile file;
  final Widget? overlay;
  @override State<_ComposePhotoPreview> createState() => _ComposePhotoPreviewState();
}
class _ComposePhotoPreviewState extends State<_ComposePhotoPreview> {
  late Future<Uint8List> bytes = widget.file.readAsBytes();
  @override void didUpdateWidget(covariant _ComposePhotoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.file,widget.file)) bytes = widget.file.readAsBytes();
  }
  @override Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: bytes,
    builder: (c,s) {
      final unavailable = SizedBox(height:220,width:220,child:Center(child:Text(t_('Photo preview unavailable'),textAlign:TextAlign.center)));
      return Padding(
        padding: const EdgeInsets.only(right:8),
        child: ClipRRect(borderRadius:BorderRadius.circular(10),child:Stack(children:[
          s.hasError ? unavailable : s.hasData ? Image.memory(s.data!,height:220,width:220,fit:BoxFit.cover,errorBuilder:(_,_,_)=>unavailable) : const SizedBox(height:220,width:220),
          if (widget.overlay != null) Positioned(top:8,right:8,child:widget.overlay!),
        ])),
      );
    },
  );
}

/// Streams a video from the media endpoint. Tap to play or pause.
class VideoTile extends StatefulWidget {
  const VideoTile({super.key, required this.url, this.posterUrl});
  final String url;
  /// Server thumbnail shown in the loading slot instead of a bare spinner,
  /// so a scrolling feed never flashes empty grey boxes.
  final String? posterUrl;
  @override
  State<VideoTile> createState() => _VideoTileState();
}

class _VideoTileState extends State<VideoTile> with MediaVisibility<VideoTile> {
  VideoPlayerController? c;
  bool ready = false, failed = false;
  int _epoch = 0;
  Timer? _deadline;
  Future<void>? _playbackWork;
  @override void initState() { super.initState(); _loadVideo(); }
  void _changed() {
    if (!mounted || c == null) return;
    if (c!.value.hasError) { _deadline?.cancel(); ready = false; failed = true; }
    setState(() {});
  }
  void _retirePlayer() {
    ++_epoch;
    _deadline?.cancel();
    final old = c; c = null;
    final pending = _playbackWork; _playbackWork = null;
    old?.removeListener(_changed);
    if (old != null) unawaited(_disposePlayer(old, pending));
  }
  Future<void> _disposePlayer(VideoPlayerController old, Future<void>? pending) async {
    // A delayed play future can create its polling timer after dispose. Pause
    // immediately, then dispose only after that old operation has settled.
    if (pending != null) {
      try { await old.pause().timeout(const Duration(seconds: 5)); } catch (_) {}
      try { await pending; } catch (_) {}
    }
    try { await old.dispose(); } catch (_) {}
  }
  void _loadVideo() {
    _retirePlayer();
    final epoch = _epoch;
    ready = false; failed = false;
    final ctl = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    c = ctl; ctl.addListener(_changed);
    _deadline = Timer(const Duration(seconds: 20), () {
      if (!mounted || epoch != _epoch || ready) return;
      _retirePlayer();
      setState(() { ready = false; failed = true; });
    });
    ctl.initialize().then((_) {
      if (!mounted || epoch != _epoch) return;
      _deadline?.cancel();
      setState(() { ready = !ctl.value.hasError; failed = ctl.value.hasError; });
    }).catchError((_) {
      if (!mounted || epoch != _epoch) return;
      _deadline?.cancel();
      setState(() { ready = false; failed = true; });
    });
  }
  @override void didUpdateWidget(VideoTile old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _loadVideo();
  }
  Future<void> _playback({required bool play}) async {
    final ctl = c, epoch = _epoch;
    if (!mounted || !ready || failed || ctl == null) return;
    try {
      final work = play ? ctl.play() : ctl.pause();
      final pending = Future.wait<void>([
        ?_playbackWork, work,
      ]).then<void>((_) {}, onError: (Object _, StackTrace _) {});
      _playbackWork = pending;
      unawaited(pending.then((_) {
        if (identical(_playbackWork, pending)) _playbackWork = null;
      }));
      await work.timeout(const Duration(seconds: 5));
    } catch (_) {
      if (!mounted || epoch != _epoch || !identical(c, ctl)) return;
      _retirePlayer();
      setState(() { ready = false; failed = true; });
    }
  }
  @override void mediaVisibilityChanged(bool visible) {
    if (!visible && ready) unawaited(_playback(play: false));
  }
  @override void dispose() { _retirePlayer(); super.dispose(); }
  @override Widget build(BuildContext context) {
    if (failed) return Padding(padding: const EdgeInsets.all(16), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(t_('Video could not load'), textAlign: TextAlign.center),
      TextButton(onPressed: () { if (mediaVisible) setState(_loadVideo); }, child: Text(t_('Try again'))),
    ]));
    final ctl = c;
    if (!ready || ctl == null) {
      final poster = widget.posterUrl;
      if (poster != null) {
        return SizedBox(height: 200, child: Stack(fit: StackFit.expand, children: [
          Image(
            image: feedImageProvider?.call(poster) ?? ResizeImage(NetworkImage(poster), width: 720, policy: ResizeImagePolicy.fit),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF171A20)),
          ),
          const Center(child: CircularProgressIndicator(color: Colors.white70, strokeWidth: 2)),
        ]));
      }
      return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
    }
    return GestureDetector(
      onTap: () { if (mediaVisible) { unawaited(_playback(play: !ctl.value.isPlaying)); } },
      child: Stack(alignment: Alignment.center, children: [
        AspectRatio(aspectRatio: ctl.value.aspectRatio, child: VideoPlayer(ctl)),
        if (!ctl.value.isPlaying) const PhIcon('play-circle-fill', size: 64, color: Colors.white70),
      ]),
    );
  }
}


/// Create sheet: pick what to make, then Continue.
class CreateSheet extends StatelessWidget {
  const CreateSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // v4: each row is a direct action; no selection step, no Continue button.
    Widget option(String id, String icon, String title, String sub) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Semantics(
          button: true,
          child: Material(
            color: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.pop(context, id),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                child: Row(children: [
                  ExcludeSemantics(child: PhIcon(icon, size: 24, color: scheme.onSurface)),
                  const SizedBox(width: 16),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(sub, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  ])),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      child: SingleChildScrollView(child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 0, 22),
            child: Text(t_('Create'), style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.6)),
          ),
          option('post', 'image', t_('Post'), t_('Photos or video for your feed')),
          option('reel', 'video-camera', t_('Reel'), t_('Vertical video, up to 90 seconds')),
          option('story', 'camera', t_('Story'), t_('Gone after 24 hours')),
          option('room', 'waveform', t_('Room'), t_('Start a live voice room')),
          option('drafts', 'note-pencil', t_('Drafts'), t_('Your unfinished posts')),
        ]),
      )),
    );
  }
}

/// The caller's saved posts, newest save first. Private to the caller.
class SavedPage extends StatelessWidget {
  const SavedPage({super.key, required this.session});
  final Session session;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: ReviewedAppBar(title: Text(t_('Saved'))),
        body: FeedList(session: session, query: const {}, path: '/saved', emptyIcon: Ph.bookmark_outline, emptyTitle: 'Nothing saved yet', emptyHint: 'Open the menu on a post and choose Save. Only you can see this list.'),
      );
}
