// Synthetic Discovery paging only. No live inventory or network.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/discovery_page.dart';
import 'package:sanjaal/discovery_paging.dart';
import 'package:sanjaal/discovery_contract.dart';
import 'discovery_page_test.dart' show fixture;
void main(){
 testWidgets('failed Discovery pagination waits for explicit Retry rather than scroll requests',(t)async{
  var reads=0;var fail=false;
  final pager=DiscoveryPaging<DiscoveryTile>(maxItems:100,maxPageSize:15,read:(query,cursor)async{reads++;if(fail)throw StateError('Synthetic page failure');return fixture(null,cursor:cursor==null?'second':null,start:cursor==null?0:12);},keyOf:(v)=>v.id,ownerActive:()=>true);
  final image=MemoryImage(File('test/fixtures/ridge.png').readAsBytesSync());
  await t.pumpWidget(MaterialApp(home:DiscoveryPage(pager:pager,onOpen:(_){},onSearch:(){},imageProvider:(_)=>image)));await t.pumpAndSettle();expect(reads,1);fail=true;
  await t.drag(find.byType(CustomScrollView),const Offset(0,-3000));await t.pumpAndSettle();final failedReads=reads;expect(failedReads,greaterThan(1));expect(pager.error,isNotNull);
  await t.drag(find.byType(CustomScrollView),const Offset(0,70));await t.pumpAndSettle();await t.drag(find.byType(CustomScrollView),const Offset(0,-70));await t.pumpAndSettle();expect(reads,failedReads);
  fail=false;await t.ensureVisible(find.text('Try again'));await t.tap(find.text('Try again'));await t.pumpAndSettle();expect(reads,failedReads+1);expect(pager.items.length,24);expect(pager.error,isNull);expect(t.takeException(),isNull);
  await t.pumpWidget(const SizedBox());pager.dispose();
 });
}
