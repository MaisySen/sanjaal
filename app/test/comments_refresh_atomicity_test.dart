// Offline response atomicity, not live commenting permission or publication.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/feed_page.dart';
import 'upload_center_test.dart' as h;
import 'comments_journey_test.dart' show comment;
void main(){
 for(final kind in ['author','body','id','parent','avatar']){
  testWidgets('malformed comment $kind keeps loaded thread and offers retry',(t)async{
   var bad=false;
   final malformed={...comment('a'),
    if(kind=='author') 'author':null,
    if(kind=='body') 'body':null,
    if(kind=='id') 'public_id':null,
    if(kind=='parent') 'parent_id':42,
    if(kind=='avatar') 'author':{'public_id':'writer','username':'writer','avatar_url':42},
   };
   await h.fixture(t,(s,c)async{
    await t.pumpWidget(MaterialApp(home:Scaffold(body:CommentsSheet(session:s,postId:'post',postAuthorId:'writer'))));await h.flush(t);
    expect(find.text('Comment a'),findsOneWidget);
    bad=true;await t.tap(find.byTooltip('Refresh comments'));await h.flush(t);
    expect(t.takeException(),isNull);
    expect(find.text('Comments could not be loaded.'),findsOneWidget);
    expect(find.text('Comment a'),findsOneWidget);
    bad=false;await t.ensureVisible(find.text('Try again'));await t.tap(find.text('Try again'));await h.flush(t);
    expect(find.text('Comments could not be loaded.'),findsNothing);expect(find.text('Comment a'),findsOneWidget);expect(t.takeException(),isNull);
   },respond:(r)async=>h.json({'data':[bad?malformed:comment('a')],'next_cursor':null}));
  });
 }
 for(final initial in [true,false]){
  testWidgets('malformed comments refresh preserves composer permission $initial',(t)async{
   var malformed=false,recovered=false;
   await h.fixture(t,(s,c)async{
    await t.pumpWidget(MaterialApp(home:Scaffold(body:CommentsSheet(session:s,postId:'post',postAuthorId:'writer'))));await h.flush(t);
    expect(t.widget<TextField>(find.byType(TextField)).enabled,initial);
    malformed=true;await t.tap(find.byTooltip('Refresh comments'));await h.flush(t);
    expect(find.text('Comments could not be loaded.'),findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField)).enabled,initial,reason:'Rejected response must not commit a partial permission change');
    malformed=false;recovered=true;
    await t.ensureVisible(find.text('Try again'));await t.tap(find.text('Try again'));await h.flush(t);
    expect(find.text('Comments could not be loaded.'),findsNothing);expect(t.widget<TextField>(find.byType(TextField)).enabled,!initial);expect(t.takeException(),isNull);
   },respond:(r)async=>h.json({'data':[],'next_cursor':malformed?42:null,'can_comment':malformed||recovered?!initial:initial}));
  });
 }
}
