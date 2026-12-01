import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'reference_journey_test.dart' as j;
import 'package:sanjaal/ph.dart';

void main(){
 testWidgets('probe: notifications open twice',(t)async{
  await j.fixture(t,(s,reads)async{
   String counts(){final m=<String,int>{};for(final u in reads){final k=u.path;m[k]=(m[k]??0)+1;}final e=m.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));return e.map((x)=>'${x.key}:${x.value}').join(' | ');}
   await t.tap(find.byTooltip('Notifications')); await j.flush(t);
   // ignore: avoid_print
   print('NOTIF1 ${counts()}');
   await t.pageBack(); await j.flush(t);
   await t.tap(find.byTooltip('Notifications')); await j.flush(t);
   // ignore: avoid_print
   print('NOTIF2 ${counts()}');
   await t.pageBack(); await j.flush(t);
   expect(t.takeException(),isNull);
  });
 });
}
