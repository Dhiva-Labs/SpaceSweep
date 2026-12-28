import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:space_sweep/src/clean/cleaner.dart';
import 'package:space_sweep/src/clean/trash.dart';
import 'package:space_sweep/src/model/file_entry.dart';
import 'package:space_sweep/src/scan/duplicates.dart';
import 'package:space_sweep/src/scan/junk.dart';
import 'package:space_sweep/src/scan/walker.dart';

import 'helpers.dart';

void main() {
  late TempTree tree;
  setUp(() => tree = TempTree());
  tearDown(() => tree.dispose());

  FileEntry entry(File f) {
    final s = f.statSync();
    return FileEntry(f.path, s.size, s.modified.millisecondsSinceEpoch);
  }

  group('Android trash', () {
    final now = DateTime.utc(2026, 12, 28);
    final expiry =
        now.add(const Duration(days: 30)).millisecondsSinceEpoch ~/ 1000;
    late AndroidTrash trash;
    setUp(() => trash = AndroidTrash(now: () => now));

    test('renames in place the way Android does, and puts it back', () async {
      final f = tree.file('DCIM/a.jpg', bytesOf(100, 1));
      final moved = await trash.move(f.path);
      expect(moved.current, tree.path('DCIM/.trashed-$expiry-a.jpg'));
      expect(f.existsSync(), isFalse);
      expect(File(moved.current).readAsBytesSync(), bytesOf(100, 1));
      await trash.restore(moved);
      expect(f.readAsBytesSync(), bytesOf(100, 1));
      expect(File(moved.current).existsSync(), isFalse);
    });

    test('never replaces a file already in the trash', () async {
      final first = tree.file('a.jpg', bytesOf(100, 1));
      final one = await trash.move(first.path);
      tree.file('a.jpg', bytesOf(100, 2));
      final two = await trash.move(first.path);
      expect(two.current, isNot(one.current));
      expect(File(one.current).readAsBytesSync(), bytesOf(100, 1));
      expect(File(two.current).readAsBytesSync(), bytesOf(100, 2));
    });

    test('never replaces a file that took the old place', () async {
      final f = tree.file('a.jpg', bytesOf(100, 1));
      final moved = await trash.move(f.path);
      tree.file('a.jpg', bytesOf(100, 2));
      await expectLater(
        trash.restore(moved),
        throwsA(isA<FileSystemException>()),
      );
      expect(f.readAsBytesSync(), bytesOf(100, 2));
      expect(File(moved.current).existsSync(), isTrue);
    });

    test('a name too long for the trash is skipped, not deleted', () async {
      final f = tree.file('${'é' * 118}.jpg', bytesOf(100, 1)); // 240 bytes
      final report = await Cleaner(
        tree.root,
        trash: trash,
      ).deleteFiles([entry(f)]);
      expect(report.deleted, isEmpty);
      expect(report.skipped, hasLength(1));
      expect(f.existsSync(), isTrue);
    });
  });

  group('desktop trash', () {
    late DesktopTrash trash;
    setUp(() async {
      trash = DesktopTrash(tree.path('.local/share/Trash'));
      expect(await trash.usable(), isTrue);
    });

    test('follows the freedesktop.org layout', () async {
      final f = tree.file('Documents/a ä%.txt', bytesOf(10, 1));
      final moved = await trash.move(f.path);
      expect(moved.current, tree.path('.local/share/Trash/files/a ä%.txt'));
      final info = File(
        tree.path('.local/share/Trash/info/a ä%.txt.trashinfo'),
      );
      final lines = info.readAsLinesSync();
      expect(lines[0], '[Trash Info]');
      expect(lines[1], 'Path=${tree.root}/Documents/a%20%C3%A4%25.txt');
      expect(
        lines[2],
        matches(r'^DeletionDate=\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d$'),
      );
      await trash.restore(moved);
      expect(f.readAsBytesSync(), bytesOf(10, 1));
      expect(info.existsSync(), isFalse);
    });

    test('two files of the same name both survive', () async {
      final a = await trash.move(tree.file('x/a.txt', bytesOf(10, 1)).path);
      final b = await trash.move(tree.file('y/a.txt', bytesOf(10, 2)).path);
      expect(p.basename(b.current), 'a.2.txt');
      expect(File(a.current).readAsBytesSync(), bytesOf(10, 1));
      expect(File(b.current).readAsBytesSync(), bytesOf(10, 2));
    });

    test('is not used where it cannot be written', () async {
      tree.file('blocked', const []);
      expect(await DesktopTrash(tree.path('blocked/Trash')).usable(), isFalse);
    });
  });

  group('cleaning with a trash', () {
    late Cleaner cleaner;
    setUp(() => cleaner = Cleaner(tree.root, trash: AndroidTrash()));

    test('duplicates can be put back, and one copy never moves', () async {
      for (final d in ['a', 'b', 'c']) {
        tree.file('$d/x.jpg', bytesOf(4000, 1));
      }
      List<DuplicateGroup> scan({bool hidden = false}) => scanDuplicates(
        [tree.root],
        DuplicateScanOptions(minSize: 1, includeHidden: hidden),
        (_) {},
      );
      final groups = scan();
      final report = await cleaner.deleteDuplicates(
        groups,
        autoSelect(groups, KeepRule.shortestPath),
      );
      expect(report.trashed, hasLength(2));
      expect(report.trashedBytes, 8000);
      expect(report.freedBytes, 0);
      expect(File(tree.path('a/x.jpg')).existsSync(), isTrue);
      // What is in the trash must not count as a copy that is kept.
      expect(scan(hidden: true), isEmpty);

      final undone = await cleaner.undo(report);
      expect(undone.failed, isEmpty);
      expect(undone.restored, unorderedEquals(report.deleted));
      expect(scan().single.files, hasLength(3));
    });

    test('files waiting in the trash are never scanned as files', () {
      tree.file('.trashed-1900000000-x.jpg', bytesOf(4000, 1));
      tree.file('.pending-1900000000-y.jpg', bytesOf(4000, 1));
      final seen = walkFiles(tree.root, includeHidden: true);
      expect(seen, isEmpty);
    });

    test('junk: temp files are trashed, the trash itself is emptied', () async {
      final old = DateTime.now().subtract(const Duration(days: 5));
      final log = tree.file('a.log', bytesOf(50, 1), modified: old);
      final part = tree.file('b.part', bytesOf(60, 1), modified: old);
      final gone = tree.file('.trashed-1-c.jpg', bytesOf(70, 1));
      final report = await cleaner.deleteJunk(scanJunk(tree.root));
      expect(report.trashedBytes, 110);
      expect(report.freedBytes, 70);
      expect(gone.existsSync(), isFalse);
      await cleaner.undo(report);
      expect(log.existsSync() && part.existsSync(), isTrue);
      expect(gone.existsSync(), isFalse);
    });

    test('empty folders come back with the folders inside them', () async {
      tree.dir('Old/one/two');
      tree.dir('Old/three');
      final report = await cleaner.deleteJunk(scanJunk(tree.root));
      expect(Directory(tree.path('Old')).existsSync(), isFalse);
      expect(report.canUndo, isTrue);
      final undone = await cleaner.undo(report);
      expect(undone.restored, [tree.path('Old')]);
      expect(Directory(tree.path('Old/one/two')).existsSync(), isTrue);
      expect(Directory(tree.path('Old/three')).existsSync(), isTrue);
    });
  });
}
