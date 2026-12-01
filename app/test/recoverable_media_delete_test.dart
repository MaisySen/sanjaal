// Production store, encrypted temporary files, synthetic secure storage only.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
// ignore: depend_on_referenced_packages
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sanjaal/api.dart';
import 'package:sanjaal/creator_media_draft_store.dart';
import 'package:sanjaal/creator_drafts_page.dart';

class Storage extends TestFlutterSecureStoragePlatform {
  Storage() : super({});
  bool rejectIndex = false;
  bool rejectReady = false;
  Future<void> Function()? beforeIndex;
  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) async {
    if (rejectReady &&
        key.startsWith('media_delete_v1_') &&
        value.contains('"ready":true')) {
      throw StateError('synthetic ready-record failure');
    }
    if (key.startsWith('media_drafts_v1_')) {
      if (rejectIndex) throw StateError('synthetic index failure');
      await beforeIndex?.call();
    }
    await super.write(key: key, value: value, options: options);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Roboto')..addFont(
          Future.value(
            ByteData.sublistView(
              File(
                '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
              ).readAsBytesSync(),
            ),
          ),
        ))
        .load();
  });
  late Directory root;
  late Storage storage;
  final bytes = Uint8List.fromList([7, 9, 11, 23]);
  XFile media() => XFile.fromData(bytes, path: 'private.png');
  Future<void> mode(Directory d, String value) async {
    final result = await Process.run('chmod', [value, d.path]);
    expect(result.exitCode, 0);
  }

  Directory revision(CreatorMediaDraft d) => root
      .listSync(recursive: true)
      .whereType<Directory>()
      .firstWhere((e) => e.path.endsWith(d.revision));
  setUp(() {
    root = Directory.systemTemp.createTempSync('recover-delete-');
    storage = Storage();
    FlutterSecureStoragePlatform.instance = storage;
  });
  tearDown(() async {
    for (final d in root.listSync(recursive: true).whereType<Directory>()) {
      await mode(d, '700');
    }
    root.deleteSync(recursive: true);
  });
  test('permission failure retains owner-bound readable recovery across later save and explicit retry', () async {
    final store = CreatorMediaDraftStore(testRoot: root);
    final a = await store.save(
      'a',
      text: 'original',
      video: false,
      files: [media()],
    );
    final b = await store.save(
      'b',
      text: 'other',
      video: false,
      files: [media()],
    );
    final original = revision(a);
    await mode(original, '500');
    await expectLater(
      store.remove('a', a),
      throwsA(isA<FileSystemException>()),
    );
    final fresh = CreatorMediaDraftStore(testRoot: root);
    final pending = (await fresh.read('a')).single;
    expect(pending.pendingDelete, true);
    expect(await (await fresh.open('a', pending)).single.readAsBytes(), bytes);
    await expectLater(fresh.open('b', pending), throwsStateError);
    await fresh.remove('b', pending);
    expect(await (await fresh.open('b', b)).single.readAsBytes(), bytes);
    final next = await fresh.save(
      'a',
      text: 'later',
      video: false,
      files: [media()],
    );
    expect((await fresh.read('a')).length, 2);
    expect(await (await fresh.open('a', pending)).single.readAsBytes(), bytes);
    await expectLater(
      fresh.attempted('a', pending, value: true),
      throwsStateError,
    );
    await mode(original, '700');
    await fresh.remove('a', pending);
    expect((await fresh.read('a')).single.id, next.id);
    expect(await (await fresh.open('a', next)).single.readAsBytes(), bytes);
    expect(await (await fresh.open('b', b)).single.readAsBytes(), bytes);
  });
  test('index failure after original removal keeps verified recovery readable and retryable', () async {
    final store = CreatorMediaDraftStore(testRoot: root);
    final a = await store.save(
      'a',
      text: 'index failure',
      video: false,
      files: [media()],
    );
    storage.rejectIndex = true;
    await expectLater(store.remove('a', a), throwsStateError);
    final fresh = CreatorMediaDraftStore(testRoot: root);
    final pending = (await fresh.read('a')).single;
    expect(pending.pendingDelete, true);
    expect(await (await fresh.open('a', pending)).single.readAsBytes(), bytes);
    storage.rejectIndex = false;
    await fresh.remove('a', pending);
    expect(await fresh.read('a'), isEmpty);
    expect(root.listSync(recursive: true).whereType<File>(), isEmpty);
  });
  test('post-commit purge failure retains receipt through later save, then explicit retry purges only target', () async {
    final store = CreatorMediaDraftStore(testRoot: root);
    final a = await store.save(
      'a',
      text: 'purge failure',
      video: false,
      files: [media()],
    );
    final original = revision(a);
    Directory? recovery;
    storage.beforeIndex = () async {
      recovery = original.parent.listSync().whereType<Directory>().single;
      await mode(recovery!, '500');
    };
    await expectLater(
      store.remove('a', a),
      throwsA(isA<FileSystemException>()),
    );
    storage.beforeIndex = null;
    final fresh = CreatorMediaDraftStore(testRoot: root);
    final receipt = (await fresh.read('a')).single;
    expect(receipt.pendingDelete, true);
    expect(await (await fresh.open('a', receipt)).single.readAsBytes(), bytes);
    final next = await fresh.save(
      'a',
      text: 'new',
      video: false,
      files: [media()],
    );
    expect((await fresh.read('a')).length, 2);
    await mode(recovery!, '700');
    await fresh.remove('a', receipt);
    expect((await fresh.read('a')).single.id, next.id);
  });
  test('interrupted preparation remains readable and pending across later save and retry', () async {
    final store = CreatorMediaDraftStore(testRoot: root);
    final a = await store.save(
      'a',
      text: 'prepare',
      video: false,
      files: [media()],
    );
    storage.rejectReady = true;
    await expectLater(store.remove('a', a), throwsStateError);
    final fresh = CreatorMediaDraftStore(testRoot: root);
    expect((await fresh.read('a')).single.pendingDelete, true);
    expect(await (await fresh.open('a', a)).single.readAsBytes(), bytes);
    final next = await fresh.save(
      'a',
      text: 'later',
      video: false,
      files: [media()],
    );
    expect((await fresh.read('a')).length, 2);
    storage.rejectReady = false;
    await fresh.remove('a', a);
    expect((await fresh.read('a')).single.id, next.id);
  });
  test('foreign owner pending record fails closed without collecting or exposing media', () async {
    final store = CreatorMediaDraftStore(testRoot: root);
    final a = await store.save('a', text: 'A', video: false, files: [media()]);
    final b = await store.save('b', text: 'B', video: false, files: [media()]);
    final original = revision(a);
    await mode(original, '500');
    await expectLater(
      store.remove('a', a),
      throwsA(isA<FileSystemException>()),
    );
    final keyA = storage.data.keys.singleWhere(
      (k) => k.startsWith('media_delete_v1_'),
    );
    final keyB = keyA.replaceFirst(
      keyA.split('_').last,
      storage.data.keys
          .firstWhere(
            (k) =>
                k.startsWith('media_drafts_v1_') &&
                k.split('_').last != keyA.split('_').last,
          )
          .split('_')
          .last,
    );
    storage.data[keyB] = storage.data[keyA]!;
    await expectLater(store.read('b'), throwsFormatException);
    await expectLater(
      store.save('b', text: 'no', video: false, files: [media()]),
      throwsFormatException,
    );
    storage.data.remove(keyB);
    expect(await (await store.open('b', b)).single.readAsBytes(), bytes);
    expect(await (await store.open('a', a)).single.readAsBytes(), bytes);
    await mode(original, '700');
  });
  testWidgets(
    'reopened list keeps pending Delete visible and account switch cannot reuse old callback',
    (t) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => root.path,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        ),
      );
      const store = CreatorMediaDraftStore();
      final a = (await t.runAsync(
        () =>
            store.save('a', text: 'private-a', video: false, files: [media()]),
      ))!;
      final original = root
          .listSync(recursive: true)
          .whereType<Directory>()
          .firstWhere((d) => d.path.endsWith(a.revision));
      await t.runAsync(() => mode(original, '500'));
      await t.runAsync(() async {
        try {
          await store.remove('a', a);
        } on FileSystemException {
          /* expected */
        }
      });
      final s = Session()..user = {'public_id': 'a'};
      Future<void> pump() async {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await t.pumpAndSettle();
      }

      await t.pumpWidget(MaterialApp(home: CreatorDraftsPage(session: s)));
      await pump();
      expect(find.text('private-a'), findsOneWidget);
      expect(
        find.text('Deletion pending. Retry Delete to finish cleanup.'),
        findsOneWidget,
      );
      await t.runAsync(() async {
        final boundary = t.renderObject<RenderRepaintBoundary>(
          find.byType(RepaintBoundary).first,
        );
        final image = await boundary.toImage(pixelRatio: 1);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('test/renders/sanjaal-pending-delete-list.png')
            .writeAsBytes(data!.buffer.asUint8List());
      });
      final callback = t
          .widget<IconButton>(
            find.byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'Delete draft',
            ),
          )
          .onPressed!;
      s.user = {'public_id': 'b'};
      s.setOffline(true);
      await t.pumpAndSettle();
      expect(find.text('private-a'), findsNothing);
      callback();
      await t.pumpAndSettle();
      expect(find.text('Delete this local draft?'), findsNothing);
      expect(
        (await t.runAsync(() => store.read('a')))!.single.pendingDelete,
        true,
      );
      expect(await t.runAsync(() => store.read('b')), isEmpty);
      await t.pumpWidget(const SizedBox());
      final next = Session()..user = {'public_id': 'a'};
      await t.pumpWidget(MaterialApp(home: CreatorDraftsPage(session: next)));
      await pump();
      expect(find.text('private-a'), findsOneWidget);
      await t.runAsync(() => mode(original, '700'));
      await t.runAsync(() => t.tap(find.byTooltip('Delete draft')));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        await t.tap(find.widgetWithText(TextButton, 'Delete'));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await pump();
      expect(find.text('private-a'), findsNothing);
      expect(await t.runAsync(() => store.read('a')), isEmpty);
      await t.pumpWidget(const SizedBox());
    },
  );
}
