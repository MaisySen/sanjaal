import 'glass/glass_app_bar.dart';
import 'session_bound_state.dart';
import 'dart:async';
import 'room_microphone.dart';
import 'room_lifecycle.dart';
import 'room_publish.dart';
import 'ph.dart';
import 'dart:convert';
import 'package:livekit_client/livekit_client.dart' hide Session;
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'api.dart';
import 'gifts.dart';
import 'ui.dart';

/// Live audio rooms: a list of rooms that are on now, and a button to start your own.
class RoomsPage extends StatefulWidget {
  const RoomsPage({super.key, required this.session});
  final Session session;

  @override
  State<RoomsPage> createState() => _RoomsPageState();
}

class _RoomsPageState extends State<RoomsPage> with SessionBoundState<RoomsPage> {
  @override Session get viewSession => widget.session;

  BuildContext? _titleDialog;
  @override void sessionRetired(){
    rooms=[];error=null;_creationUncertain=false;_creationReviewed=false;_draftTitle='';
    final dialog=_titleDialog;
    if(dialog!=null && dialog.mounted && ModalRoute.of(dialog)?.isCurrent==true)Navigator.of(dialog).pop();
  }
  List<Map<String, dynamic>> rooms = [];
  bool loading = true;
  bool reading = false;
  String? error;
  bool starting = false;
  bool opening = false;
  bool _creationUncertain = false, _creationReviewed = false;
  String _draftTitle = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if(!sessionActive || reading || !mounted) return;
    final reviewingCreation = _creationUncertain;
    setState(()=>reading=true);
    try {
      final j = await widget.session.call('GET', '/rooms') as Map<String, dynamic>;
      final rows=(j['data'] as List).map((v)=>(v as Map).cast<String,dynamic>()).toList();
      if(rows.any((v)=>v['public_id'] is! String || (v['public_id'] as String).trim().isEmpty || v['title'] is! String)) throw const FormatException('Invalid rooms');
      if (mounted && sessionActive) setState(() { rooms=rows; error=null; if(_creationUncertain && reviewingCreation)_creationReviewed=true; });
    } catch (e) {
      if (mounted && sessionActive) setState(() => error=e is ApiError?t_(e.message):t_('Rooms could not be loaded.'));
    } finally {
      if(mounted && sessionActive) setState((){loading=false;reading=false;});
    }
  }

  Future<void> _open(String id, {Map<String, dynamic>? created, Map<String, dynamic>? source}) async {
    if (!mounted || !sessionActive || opening || (starting && created == null) || (source != null && !rooms.any((r) => identical(r, source)))) return;
    opening = true;
    try {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => RoomPage(session: widget.session, roomId: id, joined: created)));
    } finally {
      opening = false;
    }
    if(mounted && sessionActive) _load();
  }

  Future<void> _prepareAnother() async {
    if (!mounted || !sessionActive || starting || opening || !_creationUncertain || !_creationReviewed) return;
    final confirmed = await showDialog<bool>(context: context, builder: (c) {
      _titleDialog=c;
      return AlertDialog(scrollable:true,title:Text(t_('Start another room?')),
        content:Text(t_('The earlier room may still be live. Continuing prepares a new room, not a retry.')),
        actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(t_('Cancel'))),
          FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(t_('Continue')))]);
    });
    _titleDialog=null;
    if (!mounted || !sessionActive || confirmed != true) return;
    setState((){_creationUncertain=false;_creationReviewed=false;});
    await _start();
  }

  Future<void> _start() async {
    if (!mounted || !sessionActive || starting || opening || _creationUncertain) return;
    setState(() => starting = true);
    try {
      final title = await showDialog<String>(context: context, builder: (c) { _titleDialog=c;return _RoomTitleDialog(initialTitle:_draftTitle); });
      _titleDialog=null;
      if (!mounted || !sessionActive || title == null) return;
      _draftTitle=title;
      final j = await widget.session.call('POST', '/rooms', body: {'title': title}) as Map<String, dynamic>;
      if (!mounted || !sessionActive) return;
      if (j['room_id'] is! String || (j['room_id'] as String).trim().isEmpty ||
          j['url'] is! String || (j['url'] as String).trim().isEmpty ||
          j['token'] is! String || (j['token'] as String).trim().isEmpty) {
        throw const FormatException('Incomplete room creation receipt');
      }
      _draftTitle='';
      await _open(j['room_id'] as String, created: {...j, 'title': title, 'is_host': true});
    } catch (e) {
      if (mounted && sessionActive) {
        final rejected=e is ApiError && e.status != null && e.status! >= 400 && e.status! < 500;
        if(rejected) { showError(context,e); }
        else { setState((){_creationUncertain=true;_creationReviewed=false;}); }
      }
    } finally {
      if (mounted && sessionActive) setState(() => starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if(!sessionActive)return retiredSessionView();
    return Scaffold(
      appBar: ReviewedAppBar(title: Text(t_('Live rooms')), actions: [
        IconButton(tooltip:t_('Refresh'),onPressed:reading?null:_load,icon:const PhIcon('arrow-clockwise')),
      ]),
      body: RefreshIndicator(onRefresh: _load, child: ListView(physics:const AlwaysScrollableScrollPhysics(),children:[
        if(_creationUncertain) Padding(padding:const EdgeInsets.fromLTRB(16,8,16,8),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Semantics(liveRegion:true,child:Text(t_('This room may already be live. Check rooms before starting another.'))),
          Wrap(spacing:8,children:[
            OutlinedButton(onPressed:reading?null:_load,child:Text(t_('Check rooms'))),
            if(_creationReviewed) TextButton(onPressed:starting?null:_prepareAnother,child:Text(t_('Start another room'))),
          ]),
        ])),
        if(!_creationUncertain) Padding(padding:const EdgeInsets.fromLTRB(16,4,16,12),child:SizedBox(width:double.infinity,child:FilledButton.icon(
          style:FilledButton.styleFrom(minimumSize:const Size.fromHeight(52)),
          onPressed:starting || _creationUncertain?null:_start,icon:const PhIcon('microphone',size:18),label:Text(t_('Go live')),
        ))),
        if(error!=null && rooms.isNotEmpty) RefreshReadNotice(onRetry:reading?null:_load),
        if(loading) const SizedBox(height:300,child:Center(child:CircularProgressIndicator()))
        else if(rooms.isEmpty) EmptyState(icon: Ph.podcasts, title: error ?? t_('No rooms live right now'), hint: error == null ? t_('Start one and others can listen in.') : null, action: error != null ? OutlinedButton(onPressed: reading?null:_load, child: Text(t_('Try again'))) : _creationUncertain ? null : FilledButton.icon(onPressed: starting || _creationUncertain ? null : _start, icon: const PhIcon('microphone', size: 18), label: Text(t_('Go live'))))
        else for(final room in rooms) ...[
          Padding(padding:const EdgeInsets.fromLTRB(16,0,16,10),child:Material(color:Theme.of(context).colorScheme.surfaceContainerLow,borderRadius:BorderRadius.circular(18),clipBehavior:Clip.antiAlias,child:ListTile(
            contentPadding:const EdgeInsets.symmetric(horizontal:16,vertical:4),
            leading:CircleAvatar(radius:24,backgroundColor:Theme.of(context).colorScheme.primary.withValues(alpha:.12),child:PhIcon('waveform',color:Theme.of(context).colorScheme.primary)),
            title:Text('${room['title']}',style:const TextStyle(fontWeight:FontWeight.w600)),
            subtitle:Text('${t_('Hosted by')} ${room['host_name'] ?? room['host_username'] ?? t_('Member')}'),
            trailing:const PhIcon('caret-right',size:18),
            onTap:()=>_open(room['public_id'] as String,source:room),
          ))),
        ],
      ])),
    );
  }
}

class _RoomTitleDialog extends StatefulWidget {
  const _RoomTitleDialog({this.initialTitle=''});
  final String initialTitle;
  @override
  State<_RoomTitleDialog> createState() => _RoomTitleDialogState();
}

class _RoomTitleDialogState extends State<_RoomTitleDialog> {
  late final title = TextEditingController(text:widget.initialTitle);
  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t_('Go live'), style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),
        TextField(
          controller: title, autofocus: true, maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: t_('Room title'), hintText: t_('What is your room about?')),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) { if (title.text.trim().length >= 2) Navigator.pop(context, title.text.trim()); },
        ),
        const SizedBox(height: 16),
        Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t_('Cancel'))),
          FilledButton(onPressed: title.text.trim().length < 2 ? null : () => Navigator.pop(context, title.text.trim()), child: Text(t_('Start'))),
        ]),
      ]),
    ),
  );
}

/// One live room. The host speaks. Listeners chat, raise a hand and send gifts. The host can let a listener speak.
typedef StageMember = ({String id, String name, bool host, bool you, bool muted, bool speaking});

/// Who is on stage. The host label comes only from the stable identity the API returned at join,
/// never from a display name, so two members with the same name cannot be mixed up.
List<StageMember> buildStage({
  required String? meId,
  required String meName,
  required bool meOnStage,
  required bool meMuted,
  required bool meSpeaking,
  required bool iAmHost,
  required String? hostIdentity,
  required List<({String id, String name, bool muted, bool speaking})> remote,
}) {
  return [
    if (meOnStage) (id: meId ?? 'me', name: meName, host: iAmHost, you: true, muted: meMuted, speaking: !meMuted && meSpeaking),
    for (final p in remote)
      (id: p.id, name: p.name.isEmpty ? 'Member' : p.name, host: hostIdentity != null && p.id == hostIdentity, you: false, muted: p.muted, speaking: p.speaking),
  ];
}

class RoomPage extends StatefulWidget {
  const RoomPage({super.key, required this.session, required this.roomId, this.joined});
  final Session session;
  final String roomId;
  final Map<String, dynamic>? joined;

  @override
  State<RoomPage> createState() => _RoomPageState();
}

class _RoomPageState extends State<RoomPage> with SessionBoundState<RoomPage> {
  @override Session get viewSession => widget.session;

  late final String _sourceRoom = widget.roomId;
  bool _identityRetired = false;
  bool get _roomActive => sessionActive && !_identityRetired && widget.roomId == _sourceRoom;
  @override
  void didUpdateWidget(covariant RoomPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_identityRetired && widget.roomId != _sourceRoom) {
      _identityRetired = true;
      sessionRetired();
    }
  }

  final Room room = Room();
  late final EventsListener<RoomEvent> _events = room.createListener();
  final _chat = TextEditingController();
  final List<Map<String, String>> messages = [];
  final Map<String, String> hands = {};
  String title = 'Live room';
  String status = 'Connecting...';
  String? myId;
  String hostName = 'the host';
  String? hostIdentity;
  bool isHost = false;
  late final RoomMicrophone microphone = RoomMicrophone((on) async {
    final participant = room.localParticipant;
    if (participant == null && on) throw StateError('Not connected');
    await participant?.setMicrophoneEnabled(on);
  }, onFailure: () => _micStopFailed(StateError('Native microphone result is uncertain')));
  bool get speaker => microphone.speaker;
  bool get muted => microphone.muted;
  bool leaving = false;
  bool handUp = false;
  bool failed = false;
  bool ended = false;
  late final Future<void> _joining;

  @override
  void initState() {
    super.initState();
    room.addListener(_changed);
    microphone.addListener(_changed);
    _events.on<DataReceivedEvent>(_onData);
    _events.on<RoomDisconnectedEvent>((_) {
      if (_roomActive && mounted && !ended && !failed) {
        unawaited(microphone.revoke().catchError(_micStopFailed));
        setState(() => status = 'Disconnected');
      }
    });
    _joining = _join();
  }

  @override void sessionRetired(){
    leaving=true;ended=true;
    messages.clear();hands.clear();_chat.clear();
    // Close is a permanent local latch, so a late grant cannot reopen capture.
    unawaited(_releaseRoom());
  }
  void _changed() {
    if (_roomActive && mounted) setState(() {});
  }

  void _micStopFailed(Object error) {
    if (_roomActive && mounted && !leaving) {
      setState(() {
        failed = true;
        status = 'Microphone state could not be confirmed. Leave this room.';
      });
    }
    unawaited(room.disconnect().catchError((_) {}));
  }

  void _onData(DataReceivedEvent e) {
    if (!_roomActive || !mounted) return;
    try {
      final m = jsonDecode(utf8.decode(e.data)) as Map<String, dynamic>;
      final from = e.participant?.name ?? '';
      final fromId = e.participant?.identity ?? '';
      switch (m['t']) {
        case 'gift':
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tf_('{from} sent a {name}', {'from': m['from'], 'name': m['name']}))));
        case 'chat':
          setState(() {
            final text = '${m['text']}';
            messages.add({'from': from, 'text': text.length > 300 ? text.substring(0, 300) : text});
            if (messages.length > 100) messages.removeAt(0);
          });
        case 'hand':
          if (isHost) setState(() => hands[fromId] = from);
        case 'mic':
          unawaited(_hostMicPacket(fromId, m));
      }
    } catch (_) {}
  }

  Future<void> _hostMicPacket(String sender, Map<String, dynamic> packet) async {
    try {
      final wasSpeaker = speaker;
      final accepted = await microphone.hostPacket(sender: sender, host: hostIdentity,
        me: myId, target: packet['to'], allow: packet['allow']);
      if (!_roomActive || !mounted || leaving || !accepted) return;
      setState(() => handUp = false);
      if (packet['allow'] == true && !wasSpeaker) {
        showInfo(context, 'You can speak. Tap Unmute when ready.');
      }
    } catch (e) {
      if (microphone.stopUnconfirmed) _micStopFailed(e);
      if (_roomActive && mounted && !leaving) showError(context, e);
    }
  }

  bool get _actionCurrent => mounted && _roomActive && !leaving &&
      ModalRoute.of(context)?.isCurrent == true &&
      (WidgetsBinding.instance.lifecycleState == null || WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);

  bool get _interactionReady => _actionCurrent && !failed &&
      status == 'Live' && room.connectionState == ConnectionState.connected &&
      room.localParticipant != null;

  Future<void> _send(Map<String, dynamic> m) async {
    if (!_interactionReady)throw StateError('Room is not connected');
    await room.localParticipant!.publishData(utf8.encode(jsonEncode(m)), reliable: true);
  }

  Future<void> _join() async {
    try {
      late Map<String, dynamic> j;
      final connected = await connectRoomWhileActive(
        isActive: () => _roomActive && mounted && !leaving,
        requestToken: () async {
          j = widget.joined ?? await widget.session.call('POST', '/rooms/${widget.roomId}/join') as Map<String, dynamic>;
          if (!_roomActive || !mounted || leaving) return;
          title = (j['title'] ?? title).toString();
          isHost = j['is_host'] == true;
          myId = j['identity']?.toString();
          hostName = (j['host_name'] ?? hostName).toString();
          hostIdentity = j['host_identity']?.toString();
        },
        connect: () => room.connect(j['url'] as String, j['token'] as String),
        prepareMicrophone: () async { if (isHost) await microphone.startHost(); },
      );
      if(!connected){await _stopFailedJoin();return;}
      if (_roomActive && mounted && !leaving) setState(() => status = 'Live');
    } on ApiError catch (e) {
      await _stopFailedJoin();
      if (_roomActive && mounted && !leaving) {
        setState(() {
          failed = true;
          status = e.status == 410 ? 'This room has ended.' : t_(e.message);
        });
      }
    } catch (_) {
      await _stopFailedJoin();
      if (_roomActive && mounted && !leaving) {
        setState(() {
          failed = true;
          status = 'Could not join. Check your connection${isHost ? ' and microphone permission' : ''}.';
        });
      }
    }
  }

  Future<void> _stopFailedJoin() => stopRoomAfterJoinFailure(
    stopMicrophone: microphone.revoke,
    disconnect: room.disconnect,
  );

  Future<void> _toggleMic() async {
    if (!_actionCurrent || room.connectionState != ConnectionState.connected) return;
    try { await microphone.toggle(); } catch (e) {
      if (microphone.stopUnconfirmed) _micStopFailed(e);
      if (_roomActive && mounted && !leaving) showError(context, e);
    }
  }

  Future<void> _end() async {
    if (!_actionCurrent || !isHost || ended) return;
    final sourceRoute = ModalRoute.of(context);
    ended = true;
    leaving = true;
    setState(() => status = 'Ending room...');
    try {
      await confirmRoomEnd(
        stopMicrophone: microphone.revoke,
        isActive: () => _roomActive && mounted,
        endRoom: () => widget.session.call('POST', '/rooms/${widget.roomId}/end'),
      );
      if (_roomActive && mounted) {
        if (sourceRoute?.isCurrent == true) {
          Navigator.of(context).removeRoute(sourceRoute!);
        } else {
          setState(() {failed = true; status = 'This room has ended.';});
          unawaited(room.disconnect().catchError((_) {}));
        }
      }
    } catch (_) {
      if(_roomActive && mounted) {setState(() {
        failed = true;
        status = microphone.stopUnconfirmed
            ? 'Microphone state could not be confirmed. Leave this room.'
            : 'Could not confirm that this room ended. It may still be live. Return to rooms to check. No automatic retry was made.';
      });}
      unawaited(room.disconnect().catchError((_) {}));
    }
  }

  final _publishing = RoomPublish();
  String? publishNotice;
  bool get _publishOwnerActive => _roomActive && mounted && !leaving;
  void _publishUnconfirmed() {
    setState(() => publishNotice = 'Could not confirm this room action. It may have reached others. No automatic retry was made.');
  }
  Future<void> _sendChat() async {
    if(!_interactionReady || _publishing.busy)return;
    final draft = _chat.text;
    final text = draft.trim();
    if (text.isEmpty) return;
    final me = widget.session.user?['name'] ?? widget.session.user?['username'] ?? 'Me';
    await _publishing.attempt(
      isActive: () => _publishOwnerActive,
      publish: () => _send({'t': 'chat', 'text': text}),
      accepted: () {
        if (_chat.text == draft) _chat.clear();
        setState(() {
          publishNotice = null;
          messages.add({'from': '$me', 'text': text});
          if (messages.length > 100) messages.removeAt(0);
        });
      },
      unconfirmed: _publishUnconfirmed,
      changed: _changed,
    );
  }

  Future<void> _raise() async {
    if(!_interactionReady || _publishing.busy)return;
    await _publishing.attempt(
      isActive: () => _publishOwnerActive,
      publish: () => _send({'t': 'hand'}),
      accepted: () => setState(() {handUp = true;publishNotice = null;}),
      unconfirmed: _publishUnconfirmed,
      changed: _changed,
    );
  }

  Future<void> _allow(String id, bool allow) async {
    if(!_interactionReady || !isHost || _publishing.busy || id.isEmpty)return;
    await _publishing.attempt(
      isActive: () => _publishOwnerActive,
      publish: () => publishRoomSpeakerChange(
        isActive: () => _interactionReady && isHost,
        permission: () => widget.session.call('POST', '/rooms/${widget.roomId}/speaker', body: {'identity': id, 'allow': allow}),
        packet: () => _send({'t': 'mic', 'to': id, 'allow': allow}),
      ),
      accepted: () => setState(() {hands.remove(id);publishNotice = null;}),
      unconfirmed: _publishUnconfirmed,
      changed: _changed,
    );
  }

  void _gift() {
    if(!_interactionReady)return;
    showGiftSheet(
      context,
      widget.session,
      widget.roomId,
      hostName,
      path: '/rooms/${widget.roomId}/gifts',
      onSent: (g) {
        final me = widget.session.user?['name'] ?? widget.session.user?['username'] ?? 'Someone';
        unawaited(_send({'t': 'gift', 'from': '$me', 'name': g['name']}).catchError((_) {}));
      },
    );
  }

  @override
  void dispose() {
    _events.dispose();
    _chat.dispose();
    leaving = true;
    microphone.removeListener(_changed);
    room.removeListener(_changed);
    unawaited(_releaseRoom());
    super.dispose();
  }
  Future<void>? _release;
  Future<void> _releaseRoom() => _release ??= releaseRoomAfterJoin(
      joining: _joining,
      closeMicrophone: microphone.close,
      disconnect: room.disconnect,
      disposeMicrophone: microphone.dispose,
      disposeRoom: room.dispose,
    );

  @override
  Widget build(BuildContext context) {
    if(_identityRetired)return Scaffold(appBar:ReviewedAppBar(),body:SingleChildScrollView(padding:const EdgeInsets.all(20),child:Text(t_('This room has changed. Close it and reopen the room.'))));
    if(!_roomActive)return retiredSessionView();
    return RoomView(
      title: title,
      status: microphone.stopUnconfirmed ? 'Microphone state could not be confirmed. Leave this room.' : status,
      failed: failed || microphone.stopUnconfirmed,
      isHost: isHost,
      speaker: speaker,
      muted: muted,
      handUp: handUp,
      inRoom: room.remoteParticipants.length + (failed ? 0 : 1),
      hands: hands,
      stage: buildStage(
        meId: myId,
        meName: (widget.session.user?['name'] ?? widget.session.user?['username'] ?? 'You').toString(),
        meOnStage: !failed && speaker,
        meMuted: muted,
        meSpeaking: room.localParticipant?.isSpeaking ?? false,
        iAmHost: isHost,
        hostIdentity: hostIdentity,
        remote: [for (final p in room.remoteParticipants.values.where((p) => p.permissions.canPublish)) (id: p.identity, name: p.name, muted: p.isMuted, speaking: p.isSpeaking)],
      ),
      messages: messages,
      chat: _chat,
      onEnd: _end,
      onToggleMic: _toggleMic,
      micBusy: microphone.busy || leaving || room.connectionState != ConnectionState.connected,
      interactionReady: _interactionReady && !_publishing.busy,
      publishNotice: publishNotice,
      onRaise: _raise,
      onGift: _gift,
      onAllow: _allow,
      onDismissHand: (id) => setState(() => hands.remove(id)),
      onSend: _sendChat,
    );
  }
}

/// The room screen as plain data and callbacks, so it can be rendered in tests without LiveKit.
class RoomView extends StatelessWidget {
  const RoomView({
    super.key,
    required this.title,
    required this.status,
    required this.failed,
    required this.isHost,
    required this.speaker,
    required this.muted,
    required this.handUp,
    required this.inRoom,
    required this.hands,
    required this.stage,
    required this.messages,
    required this.chat,
    required this.onEnd,
    required this.onToggleMic,
    this.micBusy = false,
    this.interactionReady = true,
    this.publishNotice,
    required this.onRaise,
    required this.onGift,
    required this.onAllow,
    required this.onDismissHand,
    required this.onSend,
  });
  final String title;
  final String status;
  final bool failed;
  final bool isHost;
  final bool speaker;
  final bool muted;
  final bool handUp;
  final bool micBusy;
  final bool interactionReady;
  final String? publishNotice;
  final int inRoom;
  final Map<String, String> hands;
  final List<StageMember> stage;
  final List<Map<String, String>> messages;
  final TextEditingController chat;
  final VoidCallback onEnd;
  final VoidCallback onToggleMic;
  final VoidCallback onRaise;
  final VoidCallback onGift;
  final void Function(String id, bool allow) onAllow;
  final void Function(String id) onDismissHand;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: ReviewedAppBar(title: Text(title), actions: [
        if (!isHost && !failed) IconButton(tooltip: t_('Send a gift'), onPressed: interactionReady ? onGift : null, icon: const PhIcon('gift')),
        if (isHost && !failed) TextButton(onPressed: onEnd, child: Text(t_('End'))),
      ]),
      body: failed
          ? Column(children: [
              Expanded(child: SingleChildScrollView(
                key: const ValueKey('room-failure-scroll'),
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  PhIcon('warning-circle', size: 64, color: scheme.error),
                  const SizedBox(height: 12),
                  Semantics(liveRegion: true, child: Text(t_(status), textAlign: TextAlign.center)),
                ]),
              )),
              SafeArea(top: false, child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: SizedBox(width: double.infinity, child: FilledButton(
                  onPressed: () => Navigator.pop(context), child: Text(t_('Back')))),
              )),
            ])
          : _roomBody(context, <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: _large(context) ? Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Text('${t_(status).toUpperCase()} · ${tf_('{n} in the room', {'n': inRoom})}',style:Theme.of(context).textTheme.bodyMedium),
                  if (!isHost && !speaker) Padding(padding:const EdgeInsets.only(top:8),child:OutlinedButton.icon(onPressed: !interactionReady || handUp ? null : onRaise, icon: const PhIcon('hand-waving', size: 18), label: Text(handUp ? 'Hand raised' : 'Raise hand'))),
                ]) : Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(4)),
                    child: Text(t_(status).toUpperCase(), style: TextStyle(color: scheme.onPrimary, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tf_('{n} in the room', {'n': inRoom}), style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant))),
                  if (!isHost && !speaker) OutlinedButton.icon(onPressed: !interactionReady || handUp ? null : onRaise, icon: const PhIcon('hand-waving', size: 18), label: Text(handUp ? 'Hand raised' : 'Raise hand'), style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36))),
                ]),
              ),
              _fx(context, 3, _scr(context, Column(children: [
              if (isHost && hands.isNotEmpty)
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 0), child: Text(tf_('Raised hands ({n})', {'n': hands.length}), style: Theme.of(context).textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant, letterSpacing: 0.4))),
                    for (final h in hands.entries)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                        child: MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3
                            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  const PhIcon('hand-waving', size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(h.value.isEmpty ? 'Member' : h.value, maxLines: 2, overflow: TextOverflow.ellipsis)),
                                ]),
                                const SizedBox(height: 6),
                                Wrap(spacing: 8, runSpacing: 4, children: [
                                  TextButton(onPressed: () => onDismissHand(h.key), child: Text(t_('Dismiss'))),
                                  FilledButton(onPressed: interactionReady ? () => onAllow(h.key, true) : null, child: Text(t_('Let speak'))),
                                ]),
                              ])
                            : Row(children: [
                                const PhIcon('hand-waving', size: 20),
                                const SizedBox(width: 10),
                                Expanded(child: Text(h.value.isEmpty ? 'Member' : h.value, maxLines: 1, overflow: TextOverflow.ellipsis)),
                                TextButton(onPressed: () => onDismissHand(h.key), child: Text(t_('Dismiss'))),
                                const SizedBox(width: 4),
                                FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 16)), onPressed: interactionReady ? () => onAllow(h.key, true) : null, child: Text(t_('Let speak'))),
                              ]),
                      ),
                    const SizedBox(height: 4),
                  ]),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Align(alignment: Alignment.centerLeft, child: Text(t_('On stage'), style: Theme.of(context).textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant, letterSpacing: 0.6))),
              ),
              if (stage.isEmpty)
                Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), child: Align(alignment: Alignment.centerLeft, child: Text(t_('Nobody is speaking yet.'))))
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(),
                    child: SingleChildScrollView(child: Wrap(spacing: 12, runSpacing: 16, children: [
                    for (final m in stage)
                      SizedBox(
                        width: 96 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5),
                        child: Column(children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: m.speaking ? scheme.primary : Colors.transparent, width: 2)),
                            child: CircleAvatar(
                              radius: 30,
                              backgroundColor: scheme.surfaceContainerHighest,
                              child: Text(m.name.isEmpty ? '?' : m.name.characters.first.toUpperCase(), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text([m.name, if (m.host) '(host)', if (m.you) '(you)'].join(' '), maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.2)),
                          const SizedBox(height: 2),
                          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            PhIcon(m.muted ? Ph.mic_off : Ph.mic, size: 12, color: scheme.onSurfaceVariant),
                            const SizedBox(width: 3),
                            Flexible(child: Text(m.muted ? 'Muted' : (m.speaking ? 'Speaking' : 'Mic on'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant))),
                          ]),
                          if (isHost && !m.you && !m.host)
                            TextButton(onPressed: interactionReady ? () => onAllow(m.id, false) : null, style: TextButton.styleFrom(minimumSize: const Size(0, 32), padding: const EdgeInsets.symmetric(horizontal: 8)), child: Text(t_('Move to listeners'), style: const TextStyle(fontSize: 12))),
                        ]),
                      ),
                  ])),
                  ),
                ),
              ]))),
              if (speaker && muted && !isHost) Padding(
                padding: const EdgeInsets.symmetric(horizontal:16, vertical:8),
                child: Text(t_('You can speak. Tap Unmute when ready.')),
              ),
              if(publishNotice != null) Padding(padding: const EdgeInsets.all(16), child: Semantics(liveRegion:true,child:Text(t_(publishNotice!),key:const ValueKey('room-publish-notice')))),
              Divider(height: 1, color: scheme.outlineVariant),
              _fx(context, 1, messages.isEmpty
                    ? (_large(context) ? Padding(padding: const EdgeInsets.fromLTRB(16,12,16,24), child: Text(t_('No messages yet. Say hello to the room.'), style: Theme.of(context).textTheme.bodyMedium)) : const SingleChildScrollView(child: EmptyState(icon: Ph.chat_bubble_outline, title: 'No messages yet', hint: 'Say hello to the room.')))
                    : ListView.builder(
                        reverse: !_large(context),
                        shrinkWrap: _large(context),
                        physics: _large(context) ? const NeverScrollableScrollPhysics() : null,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: messages.length,
                        itemBuilder: (_, i) {
                          final m = _large(context) ? messages[i] : messages[messages.length - 1 - i];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Text.rich(TextSpan(children: [
                              TextSpan(text: '${m['from']}  ', style: const TextStyle(fontWeight: FontWeight.w700)),
                              TextSpan(text: m['text']),
                            ])),
                          );
                        },
                      )),
            ],
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  child: Row(children: [
                    if (speaker) IconButton.filledTonal(tooltip: t_(muted ? 'Unmute' : 'Mute'), onPressed: micBusy ? null : onToggleMic, icon: PhIcon(muted ? Ph.mic_off : Ph.mic)),
                    if (speaker) const SizedBox(width: 8),
                    Expanded(child: TextField(controller: chat, enabled: interactionReady, maxLength: 300, buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null, decoration: InputDecoration(hintText: t_('Say something')), onSubmitted: interactionReady ? (_) => onSend() : null)),
                    const SizedBox(width: 8),
                    IconButton.filled(tooltip: t_('Send'), onPressed: interactionReady ? onSend : null, icon: PhIcon('paper-plane-tilt-fill', color: Theme.of(context).colorScheme.onPrimary)),
                  ]),
                ),
              ),
            ),
    );
  }
}


bool _large(BuildContext c) => MediaQuery.textScalerOf(c).scale(14) / 14 > 1.3;

/// Normal sizes: the top block and the messages share the room. Large text: one scroll area.
Widget _fx(BuildContext c, int flex, Widget w) => _large(c) ? w : Flexible(flex: flex, child: w);
Widget _scr(BuildContext c, Widget w) => _large(c) ? w : SingleChildScrollView(child: w);

Widget _roomBody(BuildContext c, List<Widget> pre, Widget composer) => _large(c)
    ? Column(children: [Expanded(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: pre))), composer])
    : Column(children: [...pre, composer]);
