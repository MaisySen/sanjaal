// Offline reading/navigation fixtures, not physical-device acceptance.
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/full_caption.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/reels_page.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/ui.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'story_session_test.dart' show StoryVideo;
import 'profile_journey_test.dart' as review;

class CaptionSession extends Session {
  CaptionSession() { user = {'public_id':'reader', 'username':'reader'}; }
  void retire() { user = null; notifyListeners(); }
}
void main() {
  setUpAll(() async {
    for(final p in [('Roboto','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('NotoDev','assets/fonts/NotoSansDevanagari.ttf')]) {
      await (FontLoader(p.$1)..addFont(Future.value(ByteData.sublistView(File(p.$2).readAsBytesSync())))).load();
    }
  });
  testWidgets('caption sheet remains readable and closable in short large-text viewport',(t)async{
    t.view.physicalSize=const Size(320,160);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
    final s=CaptionSession();
    await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.light,fontFamily:'Roboto'),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:Scaffold(body:SingleChildScrollView(child:FullCaption(session:s,text:'A caption to read in a short viewport.',author:'a_long_member_name_here',style:const TextStyle(fontFamily:'Roboto')))))));
    await t.tap(find.text('Read full caption'));await t.pumpAndSettle();expect(t.takeException(),isNull);expect(find.byTooltip('Close').hitTestable(),findsOneWidget);
    final reader=find.ancestor(of:find.byType(SelectableText),matching:find.byType(SingleChildScrollView));expect(t.getSize(reader).height,greaterThan(24));
    await review.shot(t,'caption-short');
    await t.drag(reader,const Offset(0,-500));await t.pumpAndSettle();await review.shot(t,'caption-short-end');
    expect(find.byType(SelectableText),findsOneWidget);await t.tap(find.byTooltip('Close'));await t.pumpAndSettle();expect(find.byType(SelectableText),findsNothing);expect(t.takeException(),isNull);await t.pumpWidget(const SizedBox());
  });
  for(final lang in ['en','ne']) { for(final reel in [true,false]) {
    testWidgets('full caption readable and close returns to original surface lang=$lang reel=$reel', (t) async {
      prefs.lang=lang;addTearDown(()=>prefs.lang='en');
      t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
      final previous=VideoPlayerPlatform.instance;VideoPlayerPlatform.instance=StoryVideo();addTearDown(()=>VideoPlayerPlatform.instance=previous);
      final s=CaptionSession();final body=List.filled(18,lang=='en'?'A long caption keeps its original text and paragraph.':'लामो क्याप्सनको सबै पाठ यहाँ पढ्न सकिन्छ।').join('\n\n')+'\nEND OF CAPTION';
      final post=<String,dynamic>{'public_id':'caption-post','kind':'reel','body':body,'author':{'public_id':'writer','username':'writer'},'media':reel?<Map<String,dynamic>>[]:<Map<String,dynamic>>[{'type':'image','url':'https://fixture.invalid/photo.png'}],'created_at':'2026-11-25T00:00:00Z','comments_count':0,'likes_count':0};
      await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.dark,fontFamily:'Roboto',fontFamilyFallback:['NotoDev']),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:Scaffold(body:reel?ReelItem(session:s,reel:post,playing:false,muted:true,onToggleMute:(){}):PostCard(session:s,post:post,immersive:true,fill:true,onRemoved:(){})))));
      await t.pumpAndSettle();
      final open=find.byType(FullCaption);expect(open,findsOneWidget);
      await review.shot(t,'full-caption-$lang-$reel-preview');
      await t.tap(find.text(t_('Read full caption')));await t.pumpAndSettle();
      expect(find.byType(SelectableText),findsOneWidget);expect(t.widget<SelectableText>(find.byType(SelectableText)).data,body);
      await review.shot(t,'full-caption-$lang-$reel-top');
      final scroll=find.ancestor(of:find.byType(SelectableText),matching:find.byType(SingleChildScrollView));
      await t.drag(scroll,const Offset(0,-6000));await t.pumpAndSettle();
      final pos=t.state<ScrollableState>(find.descendant(of:scroll,matching:find.byType(Scrollable)).first).position;
      expect(pos.extentAfter,0);
      await review.shot(t,'full-caption-$lang-$reel-end');
      await t.tap(find.byTooltip(t_('Close')));await t.pumpAndSettle();
      expect(find.byType(SelectableText),findsNothing);expect(find.byType(FullCaption),findsOneWidget);expect(t.takeException(),isNull);
      await t.pumpWidget(const SizedBox());await t.pumpAndSettle();
    });
  }}
  for(final authorChanged in [false,true]) {
    testWidgets('open caption closes when its source changes author=$authorChanged',(t)async{
      final s=CaptionSession();
      Widget host(String text,String author)=>MaterialApp(home:Scaffold(body:FullCaption(session:s,text:text,author:author,style:const TextStyle())));
      await t.pumpWidget(host('Original caption','original'));await t.tap(find.text('Read full caption'));await t.pumpAndSettle();
      expect(t.widget<SelectableText>(find.byType(SelectableText)).data,'Original caption');
      await t.pumpWidget(host(authorChanged?'Original caption':'Updated caption',authorChanged?'replacement':'original'));await t.pumpAndSettle();
      expect(find.byType(SelectableText),findsNothing);
      await t.tap(find.text('Read full caption'));await t.pumpAndSettle();
      expect(t.widget<SelectableText>(find.byType(SelectableText)).data,authorChanged?'Original caption':'Updated caption');
      expect(find.text(authorChanged?'@replacement':'@original'),findsOneWidget);
      await t.pumpWidget(const SizedBox());await t.pumpAndSettle();expect(t.takeException(),isNull);
    });
  }
  testWidgets('unchanged caption rebuild stays open and stale pre-edit callback cannot reopen it',(t)async{
    final s=CaptionSession();
    Widget host(String text)=>MaterialApp(home:Scaffold(body:FullCaption(session:s,text:text,author:'writer',style:const TextStyle())));
    await t.pumpWidget(host('Original caption'));
    final old=t.widget<InkWell>(find.descendant(of:find.byType(FullCaption),matching:find.byType(InkWell))).onTap!;
    old();await t.pumpAndSettle();await t.pumpWidget(host('Original caption'));await t.pumpAndSettle();
    expect(find.byType(SelectableText),findsOneWidget);
    await t.pumpWidget(host('Updated caption'));await t.pumpAndSettle();
    old();await t.pumpAndSettle();expect(find.byType(SelectableText),findsNothing);
    await t.pumpWidget(const SizedBox());await t.pumpAndSettle();expect(t.takeException(),isNull);
  });
  testWidgets('duplicate taps open once and retirement clears caption sheet',(t)async{
    final s=CaptionSession();
    await t.pumpWidget(MaterialApp(home:Scaffold(body:FullCaption(session:s,text:'Private full caption',author:'writer',style:const TextStyle()))));await t.pumpAndSettle();
    final action=t.widget<InkWell>(find.descendant(of:find.byType(FullCaption),matching:find.byType(InkWell))).onTap!;action();action();await t.pumpAndSettle();
    expect(find.byType(SelectableText),findsOneWidget);
    s.retire();await t.pumpAndSettle();expect(find.text('Private full caption'),findsNothing);expect(find.byType(SelectableText),findsNothing);
    expect(t.takeException(),isNull);await t.pumpWidget(const SizedBox());await t.pumpAndSettle();
  });
}
