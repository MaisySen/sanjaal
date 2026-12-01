// Actual HomeShell and FeedList with synthetic HTTP and confirmed receipts.
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:sanjaal/main.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/upload_center.dart';
import 'tab_journey_test.dart' as f;
Map<String,dynamic> post(String id)=>{'public_id':id,'kind':'post','body':id,'media':[],'hashtags':[],'author':{'public_id':'me','username':'fixture'},'likes_count':0,'comments_count':0};
void main(){
 testWidgets('Home refresh arriving after fallback starts still gets one followup',(t)async{
  final home=Completer<http.Response>(),fallback=Completer<http.Response>();var posts=0;
  await f.fixture(t,(s,reads)async{
   s.homeBundleEnabled=true;await t.pumpWidget(MaterialApp(home:HomeShell(session:s)));await f.flush(t);
   final feed=t.stateList<FeedListState>(find.byType(FeedList,skipOffstage:false)).first;
   home.complete(http.Response('{}',503));await f.flush(t);
   expect(posts,1);
   expect(reads.where((u)=>u.path=='/api/v1/home' || u.path=='/api/v1/posts').map((u)=>u.path).toList(),['/api/v1/home','/api/v1/posts']);
   await feed.load(refresh:true);await feed.load(refresh:true);
   fallback.complete(f.json({'data':[post('fallback-old')],'next_cursor':null}));await f.flush(t);await t.pumpAndSettle();
   expect(posts,2);expect(feed.posts.map((p)=>p['public_id']),['followup-new']);
   expect(reads.where((u)=>u.path=='/api/v1/home' || u.path=='/api/v1/posts').map((u)=>u.path).toList(),['/api/v1/home','/api/v1/posts','/api/v1/posts']);
   expect({for(final path in ['/api/v1/home','/api/v1/posts','/api/v1/stories','/api/v1/notifications/summary'])path:reads.where((u)=>u.path==path).length},{'/api/v1/home':1,'/api/v1/posts':2,'/api/v1/stories':1,'/api/v1/notifications/summary':1});
   print('HOME_LATE_REFRESH_TRACE /api/v1/home=1 /api/v1/posts=2 /api/v1/stories=1 /api/v1/notifications/summary=1');
   expect(t.takeException(),isNull);
  },onRequest:(r)async{
   if(r.url.path.endsWith('/home'))return home.future;
   if(r.url.path.endsWith('/posts'))return ++posts==1?fallback.future:f.json({'data':[post('followup-new')],'next_cursor':null});
   return null;
  });
 });
 for(final fail in [false,true]){
  for(final queued in [false,true]){
   testWidgets('Home bundle failure=$fail publish during first read queuedRefresh=$queued endpoint counts',(t)async{
    final reply=Completer<http.Response>();
    await f.fixture(t,(s,reads)async{
     s.homeBundleEnabled=true;
     await t.pumpWidget(MaterialApp(home:HomeShell(session:s)));await f.flush(t);
     expect(reads.map((u)=>u.path).toList(),['/api/v1/home']);
     final feed=t.stateList<FeedListState>(find.byType(FeedList,skipOffstage:false)).first;
     final center=UploadCenter.of(s);
     center.confirmedPosts.insert(0,post('confirmed-local'));center.revision++;center.notifyListeners();
     await t.pump();
     expect(feed.posts.where((p)=>p['public_id']=='confirmed-local').length,1);
     if(queued){await feed.load(refresh:true);await feed.load(refresh:true);}
     reply.complete(fail?http.Response('{}',503):f.json({'feed':{'data':[post('bundled-post')],'next_cursor':null},'stories':{'data':[]},'unread_messages':0}));
     await f.flush(t);await t.pumpAndSettle();
     int count(String p)=>reads.where((u)=>u.path==p).length;
     final actual={for(final p in ['/api/v1/home','/api/v1/posts','/api/v1/stories','/api/v1/notifications/summary'])p:count(p)};
     final expected={'/api/v1/home':1,'/api/v1/posts':fail?1:(queued?1:0),'/api/v1/stories':fail?1:0,'/api/v1/notifications/summary':fail?1:0};
     expect(actual,expected);
     expect(reads.where((u)=>u.path=='/api/v1/home' || u.path=='/api/v1/posts').map((u)=>u.path).toList(),['/api/v1/home',for(var i=0;i<expected['/api/v1/posts']!;i++)'/api/v1/posts']);
     expect(feed.posts.where((p)=>p['public_id']=='confirmed-local').length,1);
     for(final u in reads.where((u)=>u.path=='/api/v1/posts')){expect(u.queryParameters,{'kind':'post'});}
     print('HOME_REQUEST_TRACE failure=$fail queued=$queued counts=$actual');
     expect(t.takeException(),isNull);
    },onRequest:(r)async=>r.url.path.endsWith('/home')?reply.future:null);
   });
  }
 }
}
