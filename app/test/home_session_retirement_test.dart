import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/feed_page.dart';
import 'tab_journey_test.dart' show flush;
http.Response json(Object v)=>http.Response(jsonEncode(v),200);
Map<String,dynamic> post(String id)=>{'public_id':id,'kind':'post','body':id,'media':[],'hashtags':[],'author':{'public_id':'owner-$id','username':'fixture'},'likes_count':0,'comments_count':0,'created_at':'2026-11-23T00:00:00Z'};
Map<String,dynamic> bundle(String id)=>{'feed':{'data':[post(id)],'next_cursor':null},'stories':{'data':[]},'unread_messages':0};
void main(){
 testWidgets('retired Home cannot start fallback or drain refresh under replacement login',(t)async{
  SharedPreferences.setMockInitialValues({});
  final oldHome=Completer<http.Response>();
  final order=<String>[];var logins=0;var replacementReady=false;var oldResolved=false;var retiredFallbacks=0;
  await http.runWithClient(()async{
   final s=Session();await s.login('old-fixture','fixture-only');s.homeBundleEnabled=true;
   s.prefetchHome();
   Widget homes({bool replacement=false})=>MaterialApp(home:Column(children:[Expanded(child:FeedPage(key:const ValueKey('old-home'),session:s,onCompose:()async{})),if(replacement)Expanded(child:FeedPage(key:const ValueKey('replacement-home'),session:s,onCompose:()async{}))]));
   await t.pumpWidget(homes());await flush(t);
   final oldFeed=t.stateList<FeedListState>(find.byType(FeedList,skipOffstage:false)).first;
   expect(order,['POST token old','GET me old','GET home old']);
   await oldFeed.load(refresh:true);await oldFeed.load(refresh:true);
   expect(order.length,3,reason:'refresh intent queued behind old Home bundle');
   final oldGeneration=s.generation;
   await s.login('replacement-fixture','fixture-only');replacementReady=true;
   expect(s.generation,greaterThan(oldGeneration));expect(s.user?['public_id'],'replacement-owner');
   await t.pump();expect(oldFeed.sessionActive,isFalse);
   s.prefetchHome();
   await t.pumpWidget(homes(replacement:true));await flush(t);
   final replacementFeed=t.stateList<FeedListState>(find.byType(FeedList,skipOffstage:false)).first;
   expect(identical(oldFeed,replacementFeed),isFalse);
   expect(replacementFeed.posts.map((p)=>p['public_id']),['replacement-row']);
   expect(order,['POST token old','GET me old','GET home old','POST token replacement','GET me replacement','GET home replacement']);
   oldResolved=true;oldHome.complete(json(bundle('old-row')));await flush(t);await t.pumpAndSettle();
   final oldRows=oldFeed.posts.map((p)=>p['public_id']).toList();
   final newRows=replacementFeed.posts.map((p)=>p['public_id']).toList();
   print('HOME_RETIREMENT_TRACE order=$order retiredFallbacks=$retiredFallbacks oldRows=$oldRows replacementRows=$newRows oldMounted=${oldFeed.mounted} oldActive=${oldFeed.sessionActive}');
   expect(oldRows,isEmpty);expect(newRows,['replacement-row']);expect(find.text('old-row'),findsNothing);
   expect(retiredFallbacks,0,reason:'resolving old bundle must not issue fallback under replacement login');
   expect(order,['POST token old','GET me old','GET home old','POST token replacement','GET me replacement','GET home replacement']);
   expect(t.takeException(),isNull);
   await t.pumpWidget(const SizedBox());await t.pump(const Duration(seconds:1));
  },()=>MockClient((r)async{
   if(r.url.path.endsWith('/oauth/token')){logins++;order.add('POST token ${logins==1?'old':'replacement'}');return json({'access_token':logins==1?'fixture-old':'fixture-replacement','expires_in':3600});}
   final account=r.headers['Authorization']=='Bearer fixture-old'?'old':'replacement';
   if(r.url.path.endsWith('/auth/me')){order.add('GET me $account');return json({'user':{'public_id':account=='old'?'old-owner':'replacement-owner','username':account=='old'?'old_fixture':'replacement_fixture','name':'Fixture'}});}
   if(r.url.path.endsWith('/home')){order.add('GET home $account');return account=='old'?oldHome.future:json(bundle('replacement-row'));}
   if(r.url.path.endsWith('/posts')){
    expect(replacementReady,isTrue);expect(oldResolved,isTrue);expect(account,'replacement');expect(r.url.queryParameters,{'kind':'post'});
    retiredFallbacks++;order.add('GET posts $account after old resolve');return json({'data':[post('replacement-fallback-row')],'next_cursor':null});
   }
   throw StateError('Unexpected fixture endpoint ${r.method} ${r.url.path}');
  }));
 });
}
