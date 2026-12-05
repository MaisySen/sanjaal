import 'dart:async';

import 'glass/glass_app_bar.dart';
import 'notifications_snapshot.dart';
import 'ph.dart';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'session_bound_state.dart';
import 'profile_pages.dart';
import 'post_page.dart';
import 'ui.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, required this.session});
  final Session session;
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> with SessionBoundState<NotificationsPage> {
  @override
  Session get viewSession => widget.session;
  @override
  void sessionRetired() {
    items = null;
    error = null;
    loading = false;
    _refreshQueued = false;
  }
  List<Map<String, dynamic>>? items;
  String? error;
  bool loading = false;
  bool _opening = false;
  bool _refreshQueued = false;

  Future<void> _open(Map<String, dynamic> item) async {
    if (!mounted || !sessionActive || _opening ||
        !(items?.any((current) => identical(current, item)) ?? false)) {
      return;
    }
    _opening = true;
    try {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
          item['post_id'] is String
              ? PostPage(session: widget.session, postId: item['post_id'] as String)
              : UserProfilePage(session: widget.session, username: item['actor'] as String)));
    } finally {
      _opening = false;
    }
  }

  @override
  void initState() {
    super.initState();
    final cached = widget.session.notificationsCache['${widget.session.user?['public_id']}'];
    if (cached != null) items = cached.map((v) => Map<String, dynamic>.from(v)).toList();
    items ??= NotificationsSnapshot.peek('${widget.session.user?['public_id']}')?.map((v) => Map<String, dynamic>.from(v)).toList();
    _load();
  }

  Future<void> _load() async {
    if (!mounted || !sessionActive) return;
    if (loading) { _refreshQueued = true; return; }
    setState(() { loading = true; error = null; });
    try {
      final j = await widget.session.call('GET', '/notifications') as Map<String, dynamic>;
      final rows=(j['data'] as List).map((v)=>(v as Map).cast<String,dynamic>()).toList();
      if(rows.any((v)=>!['like','comment','follow'].contains(v['type']) || v['actor'] is! String || (v['actor'] as String).trim().isEmpty)) throw const FormatException('Invalid notification');
      widget.session.notificationsCache['${widget.session.user?['public_id']}'] = rows.map((v) => Map<String, dynamic>.from(v)).toList();
      unawaited(NotificationsSnapshot.save('${widget.session.user?['public_id']}', rows));
      unawaited(widget.session.markNotificationsRead());
      if (mounted && sessionActive) setState(() { items = rows; error = null; });
    } catch (e) {
      if (mounted && sessionActive) setState(() => error = e is ApiError ? t_(e.message) : t_('Notifications could not be loaded.'));
    } finally {
      if (mounted && sessionActive) {
        setState(() => loading = false);
        if (_refreshQueued) {
          _refreshQueued = false;
          await _load();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!sessionActive) return retiredSessionView();
    Widget refreshError() => Material(color: Theme.of(context).colorScheme.surfaceContainerHigh, child: Padding(
      padding: const EdgeInsets.symmetric(horizontal:16,vertical:8),
      child: Row(children:[Expanded(child:Text(t_('Could not refresh.'),style:TextStyle(color:Theme.of(context).colorScheme.onSurface))),TextButton(onPressed:loading?null:_load,child:Text(t_('Try again'),style:TextStyle(color:Theme.of(context).colorScheme.onSurface)))]),
    ));
    Widget body;
    if (items == null && error == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (items == null) {
      body = SafeArea(top:false,child:LayoutBuilder(builder:(_,bounds)=>SingleChildScrollView(child:ConstrainedBox(constraints:BoxConstraints(minHeight:bounds.maxHeight),child:EmptyState(icon: widget.session.offline ? Ph.cloud_off : Ph.error_outline, title: error!, action: OutlinedButton(onPressed: _load, child: Text(t_('Try again'))))))));
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: items!.isEmpty ? CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [SliverFillRemaining(hasScrollBody: false, child: EmptyState(icon: Ph.notifications_none, title: t_('Nothing yet'), hint: t_('Likes, comments and new followers show up here.')))],
        ) : ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          scrollCacheExtent: const ScrollCacheExtent.pixels(800),
          itemCount: items!.length + (error == null ? 0 : 1),
          separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
          itemBuilder: (context, i) {
            if(error != null && i == 0) return refreshError();
            final n = items![i - (error == null ? 0 : 1)];
            final type = n['type'];
            final who = '@${n['actor']}';
            final (icon, color, text) = switch (type) {
              'like' => (Ph.favorite, brandRed, '$who ${t_('liked your post')}'),
              'comment' => (Ph.mode_comment, Theme.of(context).colorScheme.onSurface, '$who ${t_('commented:')} ${n['text'] ?? ''}'),
              _ => (Ph.person_add, Theme.of(context).colorScheme.onSurface, '$who ${t_('started following you')}'),
            };
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: CircleAvatar(radius: 22, backgroundColor: color.withValues(alpha: 0.12), child: PhIcon(icon, color: color, size: 22)),
              title: Text(text, maxLines: MediaQuery.textScalerOf(context).scale(14)>19 ? 4 : 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(type == 'like' && (n['text'] ?? '').toString().isNotEmpty ? '${n['text']}  ·  ${t_(ago(n['created_at'].toString()))}' : t_(ago(n['created_at'].toString()))),
              onTap: () => _open(n),
            );
          },
        ),
      );
    }
    if (items != null && items!.isEmpty && error != null) {
      body = RefreshIndicator(onRefresh:_load,child:ListView(physics:const AlwaysScrollableScrollPhysics(),children:[refreshError(),EmptyState(icon:Ph.notifications_none,title:t_('Nothing yet'),hint:t_('Likes, comments and new followers show up here.'))]));
    }
    return Scaffold(appBar: ReviewedAppBar(toolbarHeight: MediaQuery.textScalerOf(context).scale(40).clamp(56,96), title: Text(t_('Notifications'),maxLines:2,style:const TextStyle(fontSize:18)), actions:[IconButton(tooltip:t_('Refresh'),onPressed:loading?null:_load,icon:const PhIcon('arrow-clockwise'))]), body: body);
  }
}
