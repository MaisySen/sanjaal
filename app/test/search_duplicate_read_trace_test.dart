// Synthetic HTTP, actual Home search route. No live searches or writes.
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/search_page.dart';
import 'tab_journey_test.dart' as f;
void main(){
 testWidgets('submitting already in-flight debounced query does not repeat search or reload Home',(t)async{
  final pending=Completer<http.Response>();
  await f.fixture(t,(s,reads)async{
   await t.pumpWidget(MaterialApp(home:FeedPage(session:s,onCompose:()async{})));await f.flush(t);await t.pumpAndSettle();
   final before=t.stateList<FeedListState>(find.byType(FeedList,skipOffstage:false)).toList();
   final homeReads=reads.where((u)=>u.path.endsWith('/posts')).length;
   await t.tap(find.byTooltip('Search'));await t.pumpAndSettle();
   expect(find.byType(SearchPage),findsOneWidget);
   await t.enterText(find.byType(TextField),'asha');await t.pump(const Duration(milliseconds:400));await f.flush(t);
   expect(reads.where((u)=>u.path.endsWith('/users/search')).length,1);
   await t.testTextInput.receiveAction(TextInputAction.search);await f.flush(t);
   expect(reads.where((u)=>u.path.endsWith('/users/search')).length,1,reason:'same submitted query is already pending');
   pending.complete(f.json({'users':[],'hashtags':[]}));await f.flush(t);await t.pumpAndSettle();
   expect(find.text('No matches'),findsOneWidget);
   await t.pageBack();await f.flush(t);await t.pumpAndSettle();
   expect(reads.where((u)=>u.path.endsWith('/posts')).length,homeReads);
   expect(identical(before.first,t.stateList<FeedListState>(find.byType(FeedList,skipOffstage:false)).first),isTrue);
   expect(t.takeException(),isNull);
  },onRequest:(r)async=>r.url.path.endsWith('/users/search')?pending.future:null);
 });
}
