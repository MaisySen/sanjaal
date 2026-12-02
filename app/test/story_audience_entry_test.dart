// Offline route ownership, destinations not rendered and no audience writes.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/story_audience_page.dart';
import 'upload_center_test.dart' as h;
import 'call_room_entry_ownership_test.dart' show Routes;
void main(){
 for(final scenario in ['duplicate','replaced','disposed']){
  testWidgets('audience person route rejects $scenario callback',(t)async{
   var writes=0;
   await h.fixture(t,(s,c)async{
    final routes=Routes();await t.pumpWidget(MaterialApp(navigatorObservers:[routes],home:StoryAudiencePage(session:s)));await h.flush(t);
    final old=t.widget<ListTile>(find.widgetWithText(ListTile,'@fixture_friend')).onTap!;
    if(scenario=='replaced'){
     // A fresh list response replaces row identity without changing username.
     final state=t.state(find.byType(StoryAudiencePage)) as dynamic;
     await state.load();await h.flush(t);
    }
    if(scenario=='disposed')await t.pumpWidget(const SizedBox());
    old();if(scenario=='duplicate')old();
    expect(routes.pushes,scenario=='duplicate'?2:1);
    await t.pumpWidget(const SizedBox());await h.flush(t);expect(writes,0);expect(t.takeException(),isNull);
   },respond:(r)async{if(r.method!='GET')writes++;return h.json({'data':[{'user':{'public_id':'friend','username':'fixture_friend'},'revision':0,'close_friend':true,'hide_story':false}],'next_cursor':null});});
  });
 }
}
