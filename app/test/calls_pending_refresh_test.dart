// Synthetic call-history reads only. No call start or native audio/video.
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/calls_page.dart';
import 'tab_journey_test.dart' as f;
Object rows(String title)=>{'data':[{'conversation_id':'fixture-conversation','title':title,'direction':'outgoing','kind':'voice','status':'ended','created_at':'2026-11-23T07:00:00Z','duration_s':24}]};
void main(){
 for(final initial in [true,false]) {
  testWidgets('Calls pull intent during ${initial?'initial':'toolbar'} pending GET queues one followup',(t)async{
   final pending=Completer<http.Response>(),followup=Completer<http.Response>();final order=<String>[];
   await f.fixture(t,(s,reads)async{
    await t.pumpWidget(MaterialApp(home:CallsPage(session:s)));await f.flush(t);
    final page=t.state(find.byType(CallsPage));
    if(!initial){await t.pumpAndSettle();t.widget<IconButton>(find.byWidgetPredicate((w)=>w is IconButton && w.tooltip=='Refresh')).onPressed!();await f.flush(t);}
    final list=t.state(find.byType(Scrollable).last);
    final pendingCount=initial?1:2;expect(order.length,pendingCount);
    await t.drag(find.byType(Scrollable).last,const Offset(0,450));await t.pump(const Duration(seconds:1));await f.flush(t);
    expect(order.length,pendingCount,reason:'pull does not overlap pending HTTP');
    pending.complete(f.json(rows('Earlier history')));await f.flush(t);
    expect(order.length,pendingCount+1,reason:'newer pull intent must trigger exactly one subsequent history GET');
    if(!initial)expect(identical(list,t.state(find.byType(Scrollable).last)),isTrue);
    followup.complete(f.json(rows('Newest history')));await f.flush(t);await t.pumpAndSettle();
    expect(find.text('Newest history'),findsOneWidget);expect(find.text('Earlier history'),findsNothing);expect(identical(page,t.state(find.byType(CallsPage))),isTrue);
    expect(order,initial?['pending','followup']:['initial','pending','followup']);
    expect(reads.where((u)=>u.path.endsWith('/calls')).length,pendingCount+1);
    expect(t.takeException(),isNull);print('CALLS_REFRESH initial=$initial order=$order GETs=${order.length} newestWins=true pageRetained=true');
   },onRequest:(r)async{
    if(!r.url.path.endsWith('/calls'))return null;expect(r.method,'GET');expect(r.url.path,'/api/v1/calls');expect(r.url.queryParameters,isEmpty);
    final n=order.length;order.add(!initial && n==0?'initial':(initial?n==0:n==1)?'pending':'followup');
    return !initial && n==0?f.json(rows('Initial history')):(initial?n==0:n==1)?pending.future:followup.future;
   });
  });
 }
 testWidgets('Calls history without newer pull performs only initial GET',(t)async{
  await f.fixture(t,(s,reads)async{
   await t.pumpWidget(MaterialApp(home:CallsPage(session:s)));await f.flush(t);await t.pumpAndSettle();expect(find.text('Initial history'),findsOneWidget);expect(reads.where((u)=>u.path.endsWith('/calls')).length,1);expect(t.takeException(),isNull);print('CALLS_NO_NEW_INTENT /api/v1/calls GETs=1');
  },onRequest:(r)async=>r.url.path.endsWith('/calls')?f.json(rows('Initial history')):null);
 });
}
