// Offline report history entry ownership, no moderation request or live read.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/reports_page.dart';
import 'upload_center_test.dart' as h;
import 'report_journey_test.dart' show report;
import 'call_room_entry_ownership_test.dart' show Routes;
void main(){
 for(final scenario in ['replaced','removed','capability retired','loading','current after refresh','duplicate']){
  testWidgets('report history rejects $scenario retained row',(t)async{
   var empty=false;
   await h.fixture(t,(s,c)async{
    s.reportHistoryEnabled=true;final routes=Routes();
    await t.pumpWidget(MaterialApp(navigatorObservers:[routes],home:ReportsPage(session:s)));await h.flush(t);
    final old=t.widget<ListTile>(find.widgetWithText(ListTile,'Post · Received')).onTap!;
    if(scenario=='capability retired'){s.reportHistoryEnabled=false;}
    else if(scenario!='duplicate') {
     empty=scenario=='removed';
     final pending=t.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();
     if(scenario!='loading'){await pending;await h.flush(t);}
    }
    if(scenario=='current after refresh'){t.widget<ListTile>(find.widgetWithText(ListTile,'Post · Received')).onTap!();}
    else {old();if(scenario=='duplicate')old();}
    expect(routes.pushes,scenario=='current after refresh'||scenario=='duplicate'?2:1);
    await t.pumpWidget(const SizedBox());await h.flush(t);expect(t.takeException(),isNull);
   },respond:(r)async=>h.json({'data':empty?[]:[report()],'next_cursor':null}));
  });
 }
}
