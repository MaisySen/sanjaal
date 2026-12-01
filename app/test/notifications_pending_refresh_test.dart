// Actual Notifications and profile routes, synthetic delayed HTTP only.
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/notifications_page.dart';
import 'package:sanjaal/profile_pages.dart';
import 'tab_journey_test.dart' as f;
Object rows(String actor)=>{'data':[{'type':'follow','actor':actor,'created_at':'2026-11-23T07:00:00Z'}]};
void main(){
 testWidgets('initial pending notification read exposes neither pull-to-refresh nor detail',(t)async{
  final first=Completer<http.Response>();var gets=0;
  await f.fixture(t,(s,reads)async{
   await t.pumpWidget(MaterialApp(home:NotificationsPage(session:s)));await f.flush(t);
   expect(gets,1);expect(find.byType(RefreshIndicator),findsNothing);expect(find.byType(ListTile),findsNothing);
   expect(t.widget<IconButton>(find.byWidgetPredicate((w)=>w is IconButton && w.tooltip=='Refresh')).onPressed,isNull);
   await t.drag(find.byType(CircularProgressIndicator),const Offset(0,400));await f.flush(t);expect(gets,1);
   first.complete(f.json(rows('initial')));await f.flush(t);await t.pumpAndSettle();expect(find.textContaining('@initial'),findsOneWidget);expect(gets,1);
   print('NOTIFICATIONS_INITIAL GETs=1 no pull target or notification detail exists until first reply');
  },onRequest:(r)async=>r.url.path.endsWith('/notifications')?(gets++,first.future).$2:null);
 });
 for(final detail in [false,true]){
  testWidgets('new refresh during pending notification refresh is preserved detail=$detail',(t)async{
   final pending=Completer<http.Response>(),latest=Completer<http.Response>();var gets=0;final order=<String>[];
   await f.fixture(t,(s,reads)async{
    await t.pumpWidget(MaterialApp(home:NotificationsPage(session:s)));await f.flush(t);await t.pumpAndSettle();
    final page=t.state(find.byType(NotificationsPage));final list=t.state(find.byType(Scrollable).last);
    final refresh=t.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh;
    t.widget<IconButton>(find.byWidgetPredicate((w)=>w is IconButton && w.tooltip=='Refresh')).onPressed!();await f.flush(t);expect(gets,2);
    await t.drag(find.byType(Scrollable).last,const Offset(0,450));await t.pump(const Duration(seconds:1));await f.flush(t);expect(gets,2,reason:'coalesce while current HTTP is pending');
    if(detail){await t.tap(find.textContaining('@initial'));await f.flush(t);await t.pumpAndSettle();expect(find.byType(UserProfilePage),findsOneWidget);await t.pageBack();await f.flush(t);await t.pumpAndSettle();expect(identical(page,t.state(find.byType(NotificationsPage))),isTrue);expect(identical(list,t.state(find.byType(Scrollable).last)),isTrue);expect(gets,2);}
    pending.complete(f.json(rows('older')));await f.flush(t);expect(gets,3,reason:'newer refresh intent requires one queued followup');
    expect(identical(list,t.state(find.byType(Scrollable).last)),isTrue);
    latest.complete(f.json(rows('newest')));await f.flush(t);await t.pumpAndSettle();
    expect(find.textContaining('@newest'),findsOneWidget);expect(find.textContaining('@older'),findsNothing);expect(gets,3);expect(order,['initial','pending','followup']);expect(identical(page,t.state(find.byType(NotificationsPage))),isTrue);expect(identical(list,t.state(find.byType(Scrollable).last)),isTrue);expect(t.takeException(),isNull);
    print('NOTIFICATIONS_QUEUED detail=$detail order=$order GETs=3 page/listStateRetained=true newestWins=true');
   },onRequest:(r)async{
    if(r.url.path.endsWith('/users/initial'))return f.json({'user':{'public_id':'initial','username':'initial','name':'Initial fixture'}});
    if(!r.url.path.endsWith('/notifications'))return null;
    gets++;order.add(gets==1?'initial':gets==2?'pending':'followup');return gets==1?f.json(rows('initial')):gets==2?pending.future:latest.future;
   });
  });
 }
 testWidgets('detail return alone retains page and pending snapshot without an implicit refresh',(t)async{
  final pending=Completer<http.Response>();var gets=0;
  await f.fixture(t,(s,reads)async{
   await t.pumpWidget(MaterialApp(home:NotificationsPage(session:s)));await f.flush(t);await t.pumpAndSettle();
   final page=t.state(find.byType(NotificationsPage));final list=t.state(find.byType(Scrollable).last);
   final request=t.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();await f.flush(t);
   await t.tap(find.textContaining('@initial'));await f.flush(t);await t.pumpAndSettle();await t.pageBack();await f.flush(t);await t.pumpAndSettle();expect(gets,2);expect(identical(list,t.state(find.byType(Scrollable).last)),isTrue);
   pending.complete(f.json(rows('returned')));await f.flush(t);await request;expect(gets,2);expect(find.textContaining('@returned'),findsOneWidget);expect(identical(page,t.state(find.byType(NotificationsPage))),isTrue);expect(identical(list,t.state(find.byType(Scrollable).last)),isTrue);expect(t.takeException(),isNull);
   print('NOTIFICATIONS_DETAIL_ONLY initial=1 refresh=2 return=2 pendingReplyAccepted=true listStateRetained=true');
  },onRequest:(r)async{
   if(r.url.path.endsWith('/users/initial'))return f.json({'user':{'public_id':'initial','username':'initial','name':'Initial fixture'}});
   if(!r.url.path.endsWith('/notifications'))return null;return ++gets==1?f.json(rows('initial')):pending.future;
  });
 });
}
