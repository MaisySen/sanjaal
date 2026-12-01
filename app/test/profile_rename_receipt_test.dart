import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/profile_pages.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/upload_center.dart';
import 'tab_journey_test.dart' show flush;
http.Response json(Object v)=>http.Response(jsonEncode(v),200);
void main(){testWidgets('own published receipt survives username rename until server catches up exactly once',(t)async{
 SharedPreferences.setMockInitialValues({});final order=<String>[];var caughtUp=false;
 var user=<String,dynamic>{'public_id':'me','username':'old_fixture','name':'Fixture','bio':''};
 Map<String,dynamic> receipt(String username)=>{'public_id':'confirmed-local','kind':'post','body':'Confirmed receipt row','media':[],'hashtags':[],'author':{'public_id':'me','username':username},'likes_count':0,'comments_count':0,'created_at':'2026-11-23T00:00:00Z'};
 await http.runWithClient(()async{
  final s=Session();await s.login('fixture','fixture-only');
  await t.pumpWidget(MaterialApp(home:MePage(session:s)));await flush(t);await t.pumpAndSettle();
  final center=UploadCenter.of(s);center.confirmedPosts.insert(0,receipt('old_fixture'));center.revision++;center.notifyListeners();await flush(t);await t.pumpAndSettle();
  final before=t.state<FeedListState>(find.byType(FeedList));expect(before.posts.map((p)=>p['public_id']),['confirmed-local']);expect(find.text('Confirmed receipt row'),findsOneWidget);
  await t.tap(find.text('Edit profile').last);await t.pumpAndSettle();await t.enterText(find.byKey(const ValueKey('profile-username')),'renamed_fixture');await t.tap(find.text('Save'));await flush(t);await t.pumpAndSettle();
  expect(s.user?['username'],'renamed_fixture');final after=t.state<FeedListState>(find.byType(FeedList));
  final beforeCatchup=after.posts.map((p)=>p['public_id']).toList();final visibleBefore=find.text('Confirmed receipt row').evaluate().length;
  caughtUp=true;await after.load(refresh:true);await flush(t);await t.pumpAndSettle();
  final afterCatchup=after.posts.map((p)=>p['public_id']).toList();final visibleAfter=find.text('Confirmed receipt row').evaluate().length;final error=t.takeException();
  print('PROFILE_RENAME_RECEIPT order=$order beforeCatchup=$beforeCatchup visibleBefore=$visibleBefore afterCatchup=$afterCatchup visibleAfter=$visibleAfter');
  await t.pumpWidget(const SizedBox());await t.pump(const Duration(seconds:1));
  expect(order,['GET profile old_fixture','GET posts old_fixture post','GET profile old_fixture','PATCH profile renamed_fixture','GET profile renamed_fixture','GET posts renamed_fixture post','GET posts renamed_fixture post']);
  expect(beforeCatchup,['confirmed-local'],reason:'confirmed receipt must remain while renamed server list is empty');expect(visibleBefore,1);
  expect(afterCatchup,['confirmed-local']);expect(visibleAfter,1);expect(error,isNull);
 },()=>MockClient((r)async{
  if(r.url.path.endsWith('/oauth/token'))return json({'access_token':'fixture','expires_in':3600});
  if(r.url.path.endsWith('/auth/me')&&r.method=='GET')return json({'user':user});
  if(r.method=='PATCH'){user={...user,...jsonDecode(r.body) as Map<String,dynamic>};order.add('PATCH profile ${user['username']}');return json({'user':user});}
  if(r.url.path.contains('/users/')){order.add('GET profile ${r.url.path.split('/').last}');return json({'user':user});}
  if(r.url.path.endsWith('/posts')){order.add('GET posts ${r.url.queryParameters['username']} ${r.url.queryParameters['kind']}');return json({'data':caughtUp?[receipt('renamed_fixture')]:[],'next_cursor':null});}
  throw StateError('Unexpected fixture endpoint ${r.method} ${r.url.path}');
 }));
});}
