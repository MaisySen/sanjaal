// Local combined-source integration. Real root/widgets with fake permission,
// an injected MediaLibrary boundary on a real temp file and synthetic HTTP.
// Only the photo_manager channel/AssetEntity seam is replaced, through the
// page's existing public `library:` constructor seam: NativeMediaLibrary.file
// itself never runs on Linux, so this is not native adapter, real library,
// real backend or deployed proof.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sanjaal/main.dart';
import 'package:sanjaal/feed_page.dart';
import 'package:sanjaal/media_library_page.dart';
import 'package:sanjaal/capture_page.dart' show CreatorMedia;

import 'connected_first_use_test.dart' as connected;

/// Stands in for NativeMediaLibrary after a successful native materialization:
/// a real on-disk source file, the same 25 MB guard and the same normalization
/// the native adapter applies before returning. The photo_manager channel and
/// AssetEntity.file lookup are the only replaced part.
class TempFileLibrary implements MediaLibrary {
  TempFileLibrary(this.source);
  final File source;
  int fileReads = 0;
  Uint8List? delivered;
  @override
  Future<LibraryAccess> request() async => LibraryAccess.full;
  @override
  Future<LibraryAccess> status() async => LibraryAccess.full;
  @override
  Future<List<LibraryAlbum>> albums({
    required bool videos,
    required bool images,
  }) async => const [LibraryAlbum('recent', 'Recents', recent: true)];
  @override
  Future<List<LibraryAsset>> page(String album, int index) async =>
      index == 0
          ? const [LibraryAsset('fixture-photo', video: false)]
          : const [];
  @override
  Future<Uint8List?> thumbnail(LibraryAsset asset) => source.readAsBytes();
  @override
  Future<XFile?> file(LibraryAsset asset) async {
    fileReads++;
    if (await source.length() > 25 * 1024 * 1024) {
      throw StateError('That file is over 25 MB. Choose a smaller one.');
    }
    final normalized = await normalizeLibraryPhoto(await source.readAsBytes());
    delivered = await normalized?.readAsBytes();
    return normalized;
  }
  @override
  Future<void> manage() async {}
  @override
  Future<void> settings() async {}
}

http.Response response(Object data, [int status = 200]) =>
    http.Response(jsonEncode(data), status);
// Bounded pump: the authorized grid keeps real-async work in flight, so a
// settling pump can spin. runAsync windows let file IO and codecs complete.
Future<void> flush(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await t.pump(const Duration(milliseconds: 200));
  }
}
Future<void> tapText(WidgetTester t, String text) async {
  final finder = find.text(text);
  await t.ensureVisible(finder);
  await t.tap(finder);
  await flush(t);
}
void main() {
  setUpAll(() async {
    for (final font in [
      (
        'Roboto',
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
      ),
      (
        'MaterialIcons',
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ),
      ('NotoDev', 'assets/fonts/NotoSansDevanagari.ttf'),
    ]) {
      await (FontLoader(font.$1)
            ..addFont(File(font.$2).readAsBytes().then(ByteData.sublistView)))
          .load();
    }
  });
  testWidgets(
    'gallery selected-file handoff through Compose reaches the intercepted upload once',
    (t) async {
      SharedPreferences.setMockInitialValues({
        'onboarded': true,
        'theme': 'light',
      });
      FlutterSecureStorage.setMockInitialValues({});
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final bytes = File('test/fixtures/ridge.png').readAsBytesSync();
      final dir = Directory.systemTemp.createTempSync('gallery-handoff');
      final source = File('${dir.path}/library-source.png')
        ..writeAsBytesSync(bytes);
      addTearDown(() => dir.deleteSync(recursive: true));
      final library = TempFileLibrary(source);
      var nativeFileReads = 0;
      const channel = MethodChannel('com.fluttercandies/photo_manager');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'requestPermissionExtend':
            return 3;
          case 'getAssetPathList':
            return {
              'data': [
                {
                  'id': 'recent',
                  'name': 'Recents',
                  'isAll': true,
                  'assetCount': 2,
                }
              ]
            };
          case 'getAssetListPaged':
            return {
              'data': [
                for (final id in ['native-a', 'native-b'])
                  {
                    'id': id,
                    'type': 1,
                    'width': 400,
                    'height': 600,
                    'duration': 0,
                    'title': '$id.png',
                  }
              ]
            };
          case 'getThumb':
            return bytes;
          case 'getFullFile':
            nativeFileReads++;
            return source.path;
          default:
            throw StateError('Unexpected fixture boundary ${call.method}');
        }
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null));
      feedImageProvider = (_) => MemoryImage(bytes);
      addTearDown(() => feedImageProvider = null);
      final key = GlobalKey();
      final requests = <String>[];
      final sent = <String>[];
      var writes = 0;
      final member = {
        'public_id': 'member',
        'username': 'member',
        'name': 'Community Member',
        'posts_count': 1,
        'followers_count': 0,
        'following_count': 0,
      };
      final post = {
        'public_id': 'original-photo',
        'kind': 'post',
        'body': 'A moment worth keeping',
        'media': [
          {
            'type': 'image',
            'url': 'https://fixture.invalid/selected.png',
            'mime': 'image/png',
          },
        ],
        'author': member,
        'created_at': '2026-11-21T15:00:00Z',
        'likes_count': 0,
        'comments_count': 0,
      };
      await http.runWithClient(
        () async {
          await t.pumpWidget(
            RepaintBoundary(
              key: key,
              child: const SanjaalApp(fontFamily: 'Roboto'),
            ),
          );
          await flush(t);
          await t.enterText(find.byType(TextFormField).first, 'member');
          await t.enterText(
            find.byType(TextFormField).last,
            'synthetic-password',
          );
          await tapText(t, 'Sign in');
await t.tap(find.byTooltip('Post').first);
          await flush(t);
          await tapText(t, 'Post');
          await tapText(t, 'Continue');
          await tapText(t, 'Photos');
          // The default selection path: Compose pushed its own grid page backed
          // by NativeMediaLibrary, and its chooseCreatorMedia future is pending.
          expect(find.byType(MediaLibraryPage), findsOneWidget);
          expect(find.byKey(const ValueKey('native-a')), findsOneWidget);
          expect(writes, 0);
          // Drive the identical page UI against the injected boundary, which
          // returns a real temp file exactly as a successful native
          // materialization would.
          final push =
              Navigator.of(t.element(find.byType(MediaLibraryPage)))
                  .push<List<CreatorMedia>>(
            MaterialPageRoute(
              builder: (_) => MediaLibraryPage(
                kind: CreatorKind.post,
                library: library,
              ),
            ),
          );
          for (var i = 0;
              i < 12 && find.byKey(const ValueKey('fixture-photo')).evaluate().isEmpty;
              i++) {
            await flush(t);
          }
          expect(find.byKey(const ValueKey('fixture-photo')), findsOneWidget);
          expect(library.fileReads, 0);
          expect(writes, 0);
          await t.tap(find.byKey(const ValueKey('fixture-photo')));
          var popped = false;
          push.then((_) => popped = true);
          for (var i = 0; i < 12 && !popped; i++) {
            await flush(t);
          }
          expect(
            popped,
            isTrue,
            reason: 'the injected-boundary page popped with its result',
          );
          final chosen = await push;
          expect(library.fileReads, 1);
          expect(library.delivered, isNotNull);
          expect(chosen, isNotNull);
          expect(chosen, hasLength(1));
          expect(chosen!.single.isVideo, isFalse);
          // Bridge the page result into Compose's pending default selection,
          // the same route-result handoff chooseCreatorMedia delivers on a
          // native device. chooseCreatorMedia constructs the page without
          // forwarding a library, so this pop is the one non-default step.
Navigator.of(t.element(find.byKey(const ValueKey('native-a')))).pop(chosen);
          await flush(t);
          await flush(t);
          expect(find.byType(ComposePage), findsOneWidget);
          expect(find.text('Change photos'), findsOneWidget);
          expect(
            nativeFileReads,
            0,
            reason: 'the native adapter never materializes a file on Linux',
          );
          expect(writes, 0);
          await t.enterText(find.byType(TextField), 'A moment worth keeping');
          await t.pump();
          await flush(t);
          await connected.capture(t, key, 'gallery-handoff-review');
          expect(writes, 0);
          await t.tap(find.widgetWithText(FilledButton, 'Post'));
          await flush(t);
          await flush(t);
          expect(find.byType(ComposePage), findsNothing);
          expect(writes, 1);
          expect(sent, hasLength(1));
          expect(
            requests.where((r) => r == 'POST /posts'),
            hasLength(1),
            reason: 'selection handoff published exactly one upload',
          );
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 5));
        },
        () => MockClient((r) async {
          final path = r.url.path.replaceFirst('/api/v1', '');
          requests.add('${r.method} $path');
          if (path.endsWith('/oauth/token')) {
            return response({
              'access_token': 'fixture',
              'refresh_token': 'fixture-refresh',
              'expires_in': 3600,
            });
          }
          if (path == '/auth/me') {
            return response({
              'user': member,
              'features': {'upload_intents': false},
            });
          }
          if (path == '/posts' && r.method == 'POST') {
            writes++;
            final body = latin1.decode(r.bodyBytes);
            sent.add(
              body.replaceAll(
                RegExp(r'--dart-http-boundary-[^\r\n]+'),
                '--BOUNDARY',
              ),
            );
            expect(body, contains('A moment worth keeping'));
            expect(body, contains('filename="selected-photo.png"'));
            expect(body, contains('image/png'));
            expect(body, contains(latin1.decode(library.delivered!)));
            return response({'post': post});
          }
          expect(r.method, 'GET');
          if (path == '/posts') {
            return response({'data': [post], 'next_cursor': null});
          }
          if (path == '/users/member') return response({'user': member});
          if (path == '/wallet/withdrawals') return response({'data': []});
          if (path == '/wallet') {
            return response({
              'balance': 0,
              'entries': [],
              'topup': {},
              'transfer_available': false,
              'cash_out_available': false,
            });
          }
          expect([
            '/notifications/summary',
            '/stories',
            '/calls/incoming',
          ], contains(path));
          return response({'data': [], 'unread_messages': 0});
        }),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
