import 'dart:io';

import 'package:path/path.dart' as p;

import '../model/file_entry.dart';
import '../scan/duplicates.dart';
import '../scan/junk.dart';
import '../scan/walker.dart';
import 'trash.dart';

class SkippedItem {
  const SkippedItem(this.path, this.reason);

  final String path;
  final String reason;
}

class DeleteReport {
  /// Everything no longer in its place, in the trash or gone for good.
  final deleted = <String>[];
  final skipped = <SkippedItem>[];

  /// The part of [deleted] that waits in the trash and can be put back.
  final trashed = <TrashedFile>[];

  /// Empty folders that were removed, inner folders last, to make again.
  final emptyFolders = <String>[];

  /// Space freed now, by what was deleted for good.
  var freedBytes = 0;

  /// Space that is freed once the trash is emptied.
  var trashedBytes = 0;

  bool get canUndo => trashed.isNotEmpty || emptyFolders.isNotEmpty;

  void _skip(String path, String reason) =>
      skipped.add(SkippedItem(path, reason));
}

class UndoReport {
  final restored = <String>[];
  final failed = <SkippedItem>[];
}

/// Deletes what the scans found, re-checking every item first.
///
/// With a [trash], files are moved there, so [undo] can put them back. A file
/// that cannot be moved is skipped, never deleted instead. Only thumbnail
/// caches, which apps rebuild, and files already in the trash are deleted for
/// good. Without a trash (Android 10 and older) everything is.
///
/// Rules, in order of importance:
/// * a duplicate group always keeps at least one copy, and only when that
///   copy is still on disk unchanged;
/// * nothing outside [root], or inside other apps' private folders, is
///   ever touched;
/// * a file that changed (size or modified time) or turned into a link
///   since the scan is skipped, not deleted.
class Cleaner {
  Cleaner(String root, {this.trash}) : root = p.normalize(root);

  final String root;
  final Trash? trash;

  Future<DeleteReport> deleteDuplicates(
    Iterable<DuplicateGroup> groups,
    Set<String> selected,
  ) async {
    final report = DeleteReport();
    for (final group in groups) {
      final victims = group.files
          .where((f) => selected.contains(f.path))
          .toList();
      if (victims.isEmpty) continue;
      final keepers = group.files.where((f) => !selected.contains(f.path));
      if (keepers.isEmpty) {
        for (final v in victims) {
          report._skip(v.path, 'Every copy was selected; one must stay');
        }
        continue;
      }
      var keeperIntact = false;
      for (final k in keepers) {
        if (await _unchanged(k)) {
          keeperIntact = true;
          break;
        }
      }
      if (!keeperIntact) {
        for (final v in victims) {
          report._skip(v.path, 'The copy being kept changed or is missing');
        }
        continue;
      }
      for (final v in victims) {
        await _deleteFile(v, report);
      }
    }
    return report;
  }

  Future<DeleteReport> deleteFiles(Iterable<FileEntry> files) async {
    final report = DeleteReport();
    for (final f in files) {
      await _deleteFile(f, report);
    }
    return report;
  }

  Future<DeleteReport> deleteJunk(Iterable<JunkItem> items) async {
    final report = DeleteReport();
    for (final item in items) {
      if (!item.isDirectory) {
        await _deleteFile(
          FileEntry(item.path, item.size, item.modifiedMs),
          report,
          forGood: item.kind == JunkKind.trashed,
        );
        continue;
      }
      if (!_allowed(item.path)) {
        report._skip(item.path, 'Outside the scanned storage');
        continue;
      }
      if (await FileSystemEntity.isLink(item.path) ||
          !await Directory(item.path).exists()) {
        report._skip(item.path, 'No longer there');
        continue;
      }
      switch (item.kind) {
        case JunkKind.thumbnails:
          if (p.basename(item.path).toLowerCase() != '.thumbnails') {
            report._skip(item.path, 'Not a thumbnail folder');
            continue;
          }
        case JunkKind.emptyFolder:
          if (treeHasContent(item.path)) {
            report._skip(item.path, 'No longer empty');
            continue;
          }
        default:
          report._skip(item.path, 'Unexpected folder');
          continue;
      }
      try {
        if (item.kind == JunkKind.emptyFolder) {
          report.emptyFolders.addAll(await _deleteEmpty(item.path));
        } else {
          await Directory(item.path).delete(recursive: true);
          report.freedBytes += item.size;
        }
        report.deleted.add(item.path);
      } on FileSystemException catch (e) {
        report._skip(item.path, e.osError?.message ?? e.message);
      }
    }
    return report;
  }

  /// Puts back what [report] can undo.
  Future<UndoReport> undo(DeleteReport report) async {
    final result = UndoReport();
    for (final folder in report.emptyFolders) {
      try {
        await Directory(folder).create(recursive: true);
        if (report.deleted.contains(folder)) result.restored.add(folder);
      } on FileSystemException catch (e) {
        result.failed.add(SkippedItem(folder, e.osError?.message ?? e.message));
      }
    }
    for (final file in report.trashed) {
      try {
        await trash!.restore(file);
        result.restored.add(file.original);
      } on FileSystemException catch (e) {
        result.failed.add(
          SkippedItem(file.original, e.osError?.message ?? e.message),
        );
      }
    }
    return result;
  }

  /// Deletes [dir], which holds nothing but folders, and returns every folder
  /// removed. Innermost first and never recursive, so a file that appears in
  /// this moment stops the delete instead of going with it.
  Future<List<String>> _deleteEmpty(String dir) async {
    final folders = _foldersIn(dir);
    for (final (i, folder) in folders.reversed.indexed) {
      try {
        await Directory(folder).delete();
      } on FileSystemException {
        for (final gone in folders.reversed.take(i)) {
          await Directory(gone).create(recursive: true);
        }
        rethrow;
      }
    }
    return folders;
  }

  /// [dir] and the folders below it, each before the ones inside it.
  List<String> _foldersIn(String dir) => [
    dir,
    for (final e in Directory(dir).listSync(followLinks: false))
      if (e is Directory) ..._foldersIn(e.path),
  ];

  bool _allowed(String path) {
    final normal = p.normalize(path);
    return p.isWithin(root, normal) && !isPrivatePath(root, normal);
  }

  Future<bool> _unchanged(FileEntry f) async {
    if (await FileSystemEntity.isLink(f.path)) return false;
    final stat = await FileStat.stat(f.path);
    return stat.type == FileSystemEntityType.file &&
        stat.size == f.size &&
        stat.modified.millisecondsSinceEpoch == f.modifiedMs;
  }

  Future<void> _deleteFile(
    FileEntry f,
    DeleteReport report, {
    bool forGood = false,
  }) async {
    if (!_allowed(f.path)) {
      report._skip(f.path, 'Outside the scanned storage');
      return;
    }
    if (!await _unchanged(f)) {
      report._skip(f.path, 'Changed or removed since the scan');
      return;
    }
    try {
      if (trash case final trash? when !forGood) {
        report.trashed.add(await trash.move(f.path));
        report.trashedBytes += f.size;
      } else {
        await File(f.path).delete();
        report.freedBytes += f.size;
      }
      report.deleted.add(f.path);
    } on FileSystemException catch (e) {
      report._skip(f.path, e.osError?.message ?? e.message);
    }
  }
}
