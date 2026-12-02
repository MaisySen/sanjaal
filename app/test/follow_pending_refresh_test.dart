// Single read-only followers refresh journey. No follow/unfollow mutations.
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/follow_list_page.dart';
import 'tab_journey_test.dart' as f;
Object rows(String name)=>{'owner':{'public_id':'me','username':'fixture'},'direction':'followers','data':[{'public_id':name,'username':'member','name':name}],'next_cursor':null};
void main(){
 testWidgets('followers toolbar pending refresh then pull preserves one newer followup and retained list',(t)async{
  final pending=Completer<http.Response>(),followup=Completer<http.Response>();final order=<String>[];
  await f.fixture(t,(s,reads)async{
   s.followListsEnabled=true;
   await t.pumpWidget(MaterialApp(home:FollowListPage(session:s,username:'fixture',ownerId:'me',kind:FollowListKind.followers)));await f.flush(t);await t.pumpAndSettle();
   expect(find.text('Initial follower'),findsOneWidget);final page=t.state(find.byType(FollowListPage));final list=t.state(find.byType(Scrollable).last);
   t.widget<IconButton>(find.byWidgetPredicate((w)=>w is IconButton && w.tooltip=='Refresh')).onPressed!();await f.flush(t);expect(order.length,2);
   await t.drag(find.byType(Scrollable).last,const Offset(0,450));await t.pump(const Duration(seconds:1));await f.flush(t);expect(order.length,2,reason:'new intent must not overlap pending HTTP');
   expect(find.text('Initial follower'),findsOneWidget);expect(identical(list,t.state(find.byType(Scrollable).last)),isTrue);
   // Follow-up response is made ready first. It cannot overtake the pending
   // HTTP because the queued design must serialize the two requests.
   followup.complete(f.json(rows('Newest follower')));await f.flush(t);expect(order.length,2);
   pending.complete(f.json(rows('Earlier follower')));await f.flush(t);await t.pumpAndSettle();
   expect(order.length,3,reason:'newer pull must survive busy guard');expect(order,['GET /api/v1/users/fixture/followers','GET /api/v1/users/fixture/followers','GET /api/v1/users/fixture/followers']);
   expect(find.text('Newest follower'),findsOneWidget);expect(find.text('Earlier follower'),findsNothing);expect(identical(page,t.state(find.byType(FollowListPage))),isTrue);expect(identical(list,t.state(find.byType(Scrollable).last)),isTrue);expect(t.takeException(),isNull);
   print('FOLLOWERS_REFRESH order=$order GETs=3 earlyReadyFollowupSerialized=true newestRowsWin=true page/listRetained=true');
  },onRequest:(r)async{
   if(!r.url.path.contains('/followers'))return null;expect(r.method,'GET');expect(r.url.path,'/api/v1/users/fixture/followers');expect(r.url.queryParameters,isEmpty);order.add('${r.method} ${r.url.path}');return order.length==1?f.json(rows('Initial follower')):order.length==2?pending.future:followup.future;
  });
 });
 testWidgets('followers pending cursor page then actual pull queues at most one fresh first page',(t)async{
  final pagination=Completer<http.Response>(),fresh=Completer<http.Response>();final order=<String>[];
  Map<String,dynamic> page(String name,String? cursor)=>(rows(name) as Map).cast<String,dynamic>()..['next_cursor']=cursor;
  await f.fixture(t,(session,reads)async{
   session.followListsEnabled=true;
   await t.pumpWidget(MaterialApp(home:FollowListPage(session:session,username:'fixture',ownerId:'me',kind:FollowListKind.followers)));await f.flush(t);await t.pumpAndSettle();
   final state=t.state(find.byType(FollowListPage));final list=t.state(find.byType(Scrollable).last);
   expect(find.text('Initial follower'),findsOneWidget);await t.tap(find.text('Load more'));await f.flush(t);
   expect(order,['GET /api/v1/users/fixture/followers','GET /api/v1/users/fixture/followers?cursor=page-two']);
   await t.drag(find.byType(Scrollable).last,const Offset(0,450));await t.pump(const Duration(seconds:1));await f.flush(t);
   expect(order.length,2,reason:'pull during cursor read queues, does not overlap HTTP');expect(find.text('Initial follower'),findsOneWidget);
   pagination.complete(f.json(page('Paginated follower',null)));await f.flush(t);
   expect(order,['GET /api/v1/users/fixture/followers','GET /api/v1/users/fixture/followers?cursor=page-two','GET /api/v1/users/fixture/followers']);
   expect(find.text('Paginated follower'),findsOneWidget,reason:'cursor page may merge until fresh first-page reply arrives');
   fresh.complete(f.json(page('Fresh first-page follower',null)));await f.flush(t);await t.pumpAndSettle();
   expect(find.text('Fresh first-page follower'),findsOneWidget);expect(find.text('Initial follower'),findsNothing);expect(find.text('Paginated follower'),findsNothing);
   expect(order.length,3,reason:'at most one queued no-cursor refresh');expect(identical(state,t.state(find.byType(FollowListPage))),isTrue);expect(identical(list,t.state(find.byType(Scrollable).last)),isTrue);expect(t.takeException(),isNull);
   print('FOLLOWERS_PAGINATION_REFRESH order=$order GETs=3 cursorReadThenOneFreshRead=true freshFirstPageWins=true page/listRetained=true');
  },onRequest:(r)async{
   if(!r.url.path.contains('/followers'))return null;expect(r.method,'GET');expect(r.url.path,'/api/v1/users/fixture/followers');
   order.add('${r.method} ${r.url.path}${r.url.hasQuery?'?${r.url.query}':''}');
   expect(r.url.queryParameters,order.length==2?{'cursor':'page-two'}:<String,String>{});return order.length==1?f.json(page('Initial follower','page-two')):order.length==2?pagination.future:fresh.future;
  });
 });

}
