// Actual Session client with synthetic HTTP. No coin service or live balance.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sanjaal/api.dart';
void main(){
 TestWidgetsFlutterBinding.ensureInitialized();
 setUp((){SharedPreferences.setMockInitialValues({});FlutterSecureStorage.setMockInitialValues({});});
 for(final path in ['/posts/post/gifts','/rooms/room/gifts','/posts/post/gifts?retry=1','/posts/post/%67ifts']){
  test('direct and repeated gift mutation denied before auth or HTTP $path',()async{
   var requests=0;final s=Session();
   await http.runWithClient(()async{
    for(var i=0;i<3;i++)await expectLater(s.call('POST',path,body:{'gift':'rose'}),throwsA(isA<ApiError>().having((e)=>e.message,'reason',contains('Gift sending is unavailable'))));
   },()=>MockClient((_)async{requests++;return http.Response('{}',401);}));
   expect(requests,0);
  });
 }
 test('signed-in direct mutation cannot reach401refresh/retry; reads still work',()async{
  var writes=0,grants=0,reads=0;final s=Session();
  await http.runWithClient(()async{
   await s.login('fixture','not-a-password');final initialGrants=grants;
   for(final path in ['/posts/p/gifts','/rooms/r/gifts'])await expectLater(s.call('POST',path,body:{'gift':'rose'}),throwsA(isA<ApiError>()));
   expect(await s.call('GET','/gifts'),{'data':[]});expect(await s.call('GET','/wallet'),{'balance':20});
   expect(grants,initialGrants);
  },()=>MockClient((r)async{
   if(r.url.path.endsWith('/oauth/token')){grants++;return http.Response(jsonEncode({'access_token':'fixture','expires_in':3600}),200);}
   if(r.url.path.endsWith('/auth/me'))return http.Response(jsonEncode({'user':{'public_id':'me','username':'me'}}),200);
   if(r.method!='GET'){writes++;return http.Response('{}',401);}
   reads++;return http.Response(jsonEncode(r.url.path.endsWith('/gifts')?{'data':[]}:{'balance':20}),200);
  }));expect(writes,0);expect(reads,2);
 });
}
