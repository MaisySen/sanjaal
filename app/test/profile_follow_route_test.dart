// Synthetic profile requests; no real relationship or network.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/profile_pages.dart';

class FollowFixture extends Session {
  FollowFixture(){user={'public_id':'me','username':'me'};}
  int writes=0;
  @override Future<dynamic> call(String method,String path,{Map<String,dynamic>? body,Map<String,String>? query})async{
    if(method!='GET'){writes++;return {};}
    if(path=='/users/other')return {'user':{'public_id':'other','username':'other','name':'Other','following':false,'followers_count':0}};
    return {'data':[],'next_cursor':null};
  }
}
void main(){
  testWidgets('retained profile Follow cannot act behind another route',(t)async{
    final s=FollowFixture();final nav=GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(navigatorKey:nav,home:UserProfilePage(session:s,username:'other')));await t.pumpAndSettle();
    final follow=t.widget<FilledButton>(find.widgetWithText(FilledButton,'Follow')).onPressed!;
    nav.currentState!.push(MaterialPageRoute<void>(builder:(_)=>const Scaffold(body:Text('Cover'))));await t.pumpAndSettle();
    follow();await t.pumpAndSettle();expect(s.writes,0);expect(find.text('Cover'),findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
