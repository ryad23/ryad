// 날짜와 메모, 사진 여러 장, 사진 찍은 날, 백업과 되돌리기.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_color_map/app.dart';
import 'package:travel_color_map/core/storage/backup.dart';
import 'package:travel_color_map/core/storage/map_prefs.dart';
import 'package:travel_color_map/core/storage/photo_store.dart';
import 'package:travel_color_map/core/storage/visit_note.dart';
import 'package:travel_color_map/core/storage/visit_store.dart';
import 'package:travel_color_map/core/text/exif_date.dart';
import 'package:travel_color_map/features/map/region_shape.dart';

class FakeFiles extends BackupFiles {
  FakeFiles(this.dir);
  final Directory dir;
  String? saved;
  @override
  Future<Directory> temp() async => dir;
  @override
  Future<bool> save(String path, String name) async {
    File(path).copySync(saved = '${dir.path}/saved_$name');
    return true;
  }

  @override
  Future<String?> open() async => saved == null ? null : File(saved!).copySync('${dir.path}/open.zip').path;
}

/// 찍은 날만 든 가장 작은 JPEG 머리.
Uint8List jpeg(String taken) {
  final t = BytesBuilder();
  final d = ByteData(8 + 2 + 12 + 4 + 2 + 12 + 4);
  d
    ..setUint16(0, 0x4949)
    ..setUint16(2, 42, Endian.little)
    ..setUint32(4, 8, Endian.little)
    ..setUint16(8, 1, Endian.little)
    ..setUint16(10, 0x8769, Endian.little)
    ..setUint16(12, 4, Endian.little)
    ..setUint32(14, 1, Endian.little)
    ..setUint32(18, 26, Endian.little)
    ..setUint16(26, 1, Endian.little)
    ..setUint16(28, 0x9003, Endian.little)
    ..setUint16(30, 2, Endian.little)
    ..setUint32(32, 20, Endian.little)
    ..setUint32(36, 44, Endian.little);
  t.add(d.buffer.asUint8List());
  t.add(ascii.encode('$taken\u0000'));
  final body = [...ascii.encode('Exif'), 0, 0, ...t.takeBytes()];
  return Uint8List.fromList([
    0xFF, 0xD8, 0xFF, 0xE0, 0, 4, 1, 1, // 앞에 다른 조각이 있어도 찾는다
    0xFF, 0xE1, (body.length + 2) >> 8, (body.length + 2) & 255, ...body,
    0xFF, 0xDA, 0, 2,
  ]);
}

void main() {
  late Directory tmp;
  late FakeFiles files;
  setUp(() {
    rootBundle.clear();
    RegionMap.evict((_) => true);
    tmp = Directory.systemTemp.createTempSync('rec');
    files = FakeFiles(Directory('${tmp.path}/cache')..createSync());
    Backup.files = files;
    SharedPreferences.setMockInitialValues({'guide_seen_v1': true});
  });
  tearDown(() {
    Backup.files = const BackupFiles();
    PhotoStore.setInstanceForTest(null);
    tmp.deleteSync(recursive: true);
  });
  Future<PhotoStore> photosAt(String name) => PhotoStore.forTest(Directory('${tmp.path}/$name')..createSync());

  test('날짜는 아는 만큼만 적고, 이상한 값은 버린다', () {
    expect(const VisitNote(date: '2026-05-03').dateLabel, '2026년 5월 3일');
    expect(const VisitNote(date: '2026-05').dateLabel, '2026년 5월');
    expect(const VisitNote(date: '2026').shortDate, '2026');
    expect(VisitNote.format(2026, null, 3), '2026');
    expect(VisitNote.fromJson({'d': '2026-13', 'm': 'x'}).date, '');
    expect(VisitNote.fromJson({'d': '../..'}).isEmpty, isTrue);
  });

  test('사진에서 찍은 날을 읽고, 없거나 깨졌으면 넘어간다', () async {
    Future<String?> of(List<int> b) => photoTakenOn(File('${tmp.path}/x.jpg')..writeAsBytesSync(b));
    expect(await of(jpeg('2024:10:09 13:00:00')), '2024-10-09');
    expect(await of(jpeg('0000:00:00 00:00:00')), isNull);
    expect(await of(jpeg('2024:02:31 00:00:00')), isNull);
    expect(await of(jpeg('2024:10:09 13:00:00').sublist(0, 40)), isNull);
    expect(await of([1, 2, 3]), isNull);
    expect(await photoTakenOn(File('${tmp.path}/none.jpg')), isNull);
  });

  test('메모는 저장되고, 기록을 지우면 함께 지워진다', () async {
    final s = await VisitStore.load();
    await s.toggle('korea:11110');
    await s.setNote('korea:11110', const VisitNote(date: '2026-05', memo: '비 옴'));
    final again = await VisitStore.load();
    expect(again.noteOf('korea:11110').memo, '비 옴');
    await again.toggle('korea:11110');
    expect((await VisitStore.load()).notes, isEmpty);
  });

  test('백업을 빈 앱에 불러오면 모두 돌아오고, 다시 불러와도 겹치지 않는다', () async {
    final prefs = await MapPrefs.load();
    final store = await VisitStore.load(), photos = await photosAt('a');
    await prefs.setAccent(2);
    await prefs.toggleFavorite('korea:26110');
    await store.toggle('korea:11110');
    await store.setColor('world:JPN-1-5', 4);
    await store.setNote('korea:11110', const VisitNote(date: '2026-05-03', memo: '경복궁, "야간" 개장\n둘째 줄'));
    final a = File('${tmp.path}/a.jpg')..writeAsBytesSync(List.generate(300000, (i) => i * 7 & 255));
    final b = File('${tmp.path}/b.png')..writeAsBytesSync([9, 8, 7]);
    await photos.addPhotos('korea:11110', [a, b]);
    final zip = await Backup.write(store, photos, prefs, now: DateTime(2026, 1, 2));
    expect(zip.path, endsWith('travel-map-20260102.zip'));
    // 다른 압축 프로그램으로도 열리는 zip이다
    if (File('/usr/bin/python3').existsSync()) {
      final r = Process.runSync('python3', ['-m', 'zipfile', '-t', zip.path]);
      expect('${r.stdout}', contains('Done testing'));
    }

    SharedPreferences.setMockInitialValues({});
    final prefs2 = await MapPrefs.load();
    final store2 = await VisitStore.load(), photos2 = await photosAt('b');
    final r = await Backup.read(zip.path, store2, photos2, prefs2);
    expect(r, (records: 2, photos: 2));
    expect(store2.visitedKeys, {'korea:11110', 'world:JPN-1-5'});
    expect(store2.colorOf('world:JPN-1-5'), 4);
    expect(store2.noteOf('korea:11110').memo, '경복궁, "야간" 개장\n둘째 줄');
    expect(prefs2.accentIndex, 2);
    expect(prefs2.isFavorite('korea:26110'), isTrue);
    expect(photos2.filesOf('korea:11110').map((f) => f.lengthSync()), [300000, 3]);
    expect(photos2.filesOf('korea:11110').first.readAsBytesSync(), a.readAsBytesSync());
    expect(await Backup.read(zip.path, store2, photos2, prefs2), (records: 0, photos: 0));
    expect(photos2.count('korea:11110'), 2);
  });

  test('있던 기록은 바꾸지 않고 더하며, 기본 색이 다르면 옛 색을 지킨다', () async {
    final prefs = await MapPrefs.load();
    final store = await VisitStore.load();
    await store.toggle('korea:11110');
    await store.toggle('korea:26110');
    await store.setNote('korea:11110', const VisitNote(memo: '옛 메모'));
    final zip = await Backup.write(store, null, prefs);

    SharedPreferences.setMockInitialValues({});
    final prefs2 = await MapPrefs.load();
    await prefs2.setAccent(3);
    final store2 = await VisitStore.load();
    await store2.toggle('korea:11110');
    await store2.setNote('korea:11110', const VisitNote(memo: '새 메모'));
    expect((await Backup.read(zip.path, store2, null, prefs2)).records, 1);
    expect(store2.noteOf('korea:11110').memo, '새 메모');
    expect(store2.colorOf('korea:11110'), isNull);
    expect(store2.colorOf('korea:26110'), 0);
    expect(prefs2.accentIndex, 3);
  });

  test('남의 파일이나 깨진 파일은 받지 않고, 폴더를 벗어나는 사진 이름은 버린다', () async {
    final prefs = await MapPrefs.load();
    final store = await VisitStore.load(), photos = await photosAt('c');
    Future<File> zip(Map<String, String> m) async {
      final p = '${tmp.path}/z.zip';
      final z = ZipFileEncoder()..create(p);
      m.forEach((k, v) => z.addArchiveFile(ArchiveFile.string(k, v)));
      await z.close();
      return File(p);
    }

    final bad = File('${tmp.path}/bad.zip')..writeAsBytesSync(List.filled(5000, 65));
    await expectLater(Backup.read(bad.path, store, photos, prefs), throwsA(isA<BadBackup>()));
    final other = await zip({'a.txt': 'x'});
    await expectLater(Backup.read(other.path, store, photos, prefs), throwsA(isA<BadBackup>()));
    final wrong = await zip({'records.json': '{"app":"travel_color_map","visited":3}'});
    await expectLater(Backup.read(wrong.path, store, photos, prefs), throwsA(isA<BadBackup>()));
    expect(store.visitedKeys, isEmpty);

    final sly = await zip({
      'records.json': jsonEncode({
        'app': 'travel_color_map',
        'visited': ['korea:11110', 'evil key'],
        'photos': {
          'korea:11110': ['../out.jpg', 'ok.jpg'],
        },
      }),
      'photos/../out.jpg': 'x',
      'photos/ok.jpg': 'y',
    });
    expect(await Backup.read(sly.path, store, photos, prefs), (records: 1, photos: 1));
    expect(File('${tmp.path}/out.jpg').existsSync(), isFalse);
    expect(store.visitedKeys, {'korea:11110'});
  });

  testWidgets('날짜와 메모를 적고, 날짜순으로 보고, 백업 파일을 저장하고 불러온다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'guide_seen_v1': true,
      'visited_regions_v1': '["korea:11110","korea:26350","korea:51150"]',
      'visit_notes_v1': '{"korea:26350":{"d":"2024-08-02"},"korea:51150":{"d":"2026"}}',
    });
    await MapPrefs.load();
    PhotoStore.setInstanceForTest(await photosAt('w'));
    final store = await VisitStore.load();
    await tester.pumpWidget(TravelColorMapApp(store: store));
    Future<void> spin(bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    bool has(Finder f) => f.evaluate().isNotEmpty;
    await spin(() => has(find.byKey(const Key('visit-list'))));
    await tester.tap(find.byKey(const Key('visit-list')));
    await spin(() => has(find.byKey(const Key('visit-sort'))));
    expect(find.text('2024.8.2'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('visit-sort')));
    await tester.pumpAndSettle();
    double y(String t) => tester.getTopLeft(find.text(t).last).dy;
    expect(y('2026년'), lessThan(y('강릉시')));
    expect(y('강릉시'), lessThan(y('2024년')));
    expect(y('2024년'), lessThan(y('해운대구')));
    expect(y('해운대구'), lessThan(y('날짜 없음')));
    await tester.tap(find.text('종로구').last);
    await spin(() => has(find.byKey(const Key('visit-note'))));
    expect(find.text('날짜와 메모 추가'), findsOneWidget);
    await tester.tap(find.byKey(const Key('visit-note')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('note-date')));
    await tester.pumpAndSettle();
    final t = DateTime.now();
    expect(find.text('${t.year}년 ${t.month}월 ${t.day}일'), findsOneWidget);
    // 일은 모름으로
    await tester.drag(find.byType(ListWheelScrollView).at(2), const Offset(0, 42.0 * 40));
    await tester.pumpAndSettle();
    expect(find.text('${t.year}년 ${t.month}월'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('note-memo')), '  첫눈  ');
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(180, 20)); // 저장을 안 누르고 바깥을 눌러 닫아도 남는다
    await tester.pumpAndSettle();
    expect(store.noteOf('korea:11110').memo, '첫눈');
    expect(store.noteOf('korea:11110').date, VisitNote.format(t.year, t.month));
    expect(find.descendant(of: find.byKey(const Key('visit-note')), matching: find.text('첫눈')), findsOneWidget);

    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('backup-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('backup-save')));
    await spin(() => has(find.text('백업 파일을 저장했어요.')));
    expect(files.saved, isNotNull);
    expect(files.dir.listSync(), hasLength(1)); // 임시 파일은 지운다
    await tester.pump(const Duration(seconds: 5)); // 알림이 사라진 뒤
    await tester.runAsync(store.clear);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('backup-open')));
    await spin(() => has(find.text('기록 3건을 더했어요.')));
    expect(find.text('기록 3건을 더했어요.'), findsOneWidget);
    expect(store.noteOf('korea:26350').date, '2024-08-02');
  });
}
