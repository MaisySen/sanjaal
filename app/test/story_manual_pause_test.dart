// Offline story-timer/decoder fixtures only.
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/main.dart' show buildTheme;
import 'package:sanjaal/stories_page.dart';
import 'package:sanjaal/ui.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'story_session_test.dart' as fixture;
import 'profile_journey_test.dart' as review;
class ProgressVideo extends fixture.StoryVideo {
  Duration position=Duration.zero;
  @override Future<Duration> getPosition(int id)async=>position;
}
void main() {
  setUp(()=>SharedPreferences.setMockInitialValues({}));
  setUpAll(() async {
    for(final p in [('Roboto','${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),('NotoDev','assets/fonts/NotoSansDevanagari.ttf')]) {
      await (FontLoader(p.$1)..addFont(Future.value(ByteData.sublistView(File(p.$2).readAsBytesSync())))).load();
    }
  });
  for(final lang in ['en','ne']) {
    testWidgets('manual story pause survives hold release and delete cancellation $lang',(t)async{
      prefs.lang=lang;addTearDown(()=>prefs.lang='en');t.view.physicalSize=const Size(320,640);t.view.devicePixelRatio=1;addTearDown(t.view.reset);
      final old=VideoPlayerPlatform.instance,video=ProgressVideo();VideoPlayerPlatform.instance=video;addTearDown(()=>VideoPlayerPlatform.instance=old);
      await fixture.fixture((s)async{
        await t.pumpWidget(RepaintBoundary(key:const ValueKey('review'),child:MaterialApp(debugShowCheckedModeBanner:false,theme:buildTheme(Brightness.dark,fontFamily:'Roboto',fontFamilyFallback:['NotoDev']),builder:(c,w)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:const TextScaler.linear(1.8)),child:w!),home:StoryViewer(session:s,group:fixture.group(video:true,protected:false)))));await fixture.flush(t);
        expect(video.playing[0],isTrue);
        await t.tap(find.byTooltip(t_('Pause story')));await fixture.flush(t);expect(video.playing[0],isFalse);
        final before=t.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value;
        final gesture=await t.startGesture(const Offset(150,300));await t.pump(const Duration(seconds:1));await gesture.up();await fixture.flush(t);
        expect(video.playing[0],isFalse);await t.pump(const Duration(seconds:8));
        expect(t.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value,before);
        await t.tap(find.byTooltip(t_('Delete story')));await fixture.flush(t);await t.tap(find.text(t_('Cancel')));await fixture.flush(t);
        expect(video.playing[0],isFalse);expect(find.byTooltip(t_('Resume story')),findsOneWidget);
        await review.shot(t,'story-manual-pause-$lang');
        await t.tap(find.byTooltip(t_('Resume story')));await fixture.flush(t);expect(video.playing[0],isTrue);
        video.position=const Duration(seconds:5);await t.pump(const Duration(seconds:1));await fixture.flush(t);expect(t.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value,greaterThan(before!));
        await t.pumpWidget(const SizedBox());await fixture.flush(t);expect(t.takeException(),isNull);
      });
    });
  }
  testWidgets('pause before held initialization prevents automatic play',(t)async{
    final old=VideoPlayerPlatform.instance,video=fixture.StoryVideo()..delayed=true;VideoPlayerPlatform.instance=video;addTearDown(()=>VideoPlayerPlatform.instance=old);
    await fixture.fixture((s)async{
      await t.pumpWidget(MaterialApp(home:StoryViewer(session:s,group:fixture.group(video:true,protected:false))));await fixture.flush(t);
      await t.tap(find.byTooltip('Pause story'));await fixture.flush(t);video.initialize(0);await fixture.flush(t);
      expect(video.calls,isNot(contains('play:0')));await t.tap(find.byTooltip('Resume story'));await fixture.flush(t);expect(video.playing[0],isTrue);
      await t.pumpWidget(const SizedBox());await fixture.flush(t);expect(t.takeException(),isNull);
    });
  });
}
