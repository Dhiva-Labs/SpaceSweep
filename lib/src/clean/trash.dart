import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// A file that was moved to the trash, and where it is now.
class TrashedFile {
  const TrashedFile(this.original, this.current);

  final String original;
  final String current;
}

/// Somewhere deleted files wait before they are gone for good.
abstract class Trash {
  /// What happens to the files, for the dialog that asks before deleting.
  String get note;

  /// Moves [path] to the trash. Throws [FileSystemException] when it can't;
  /// the file is then still where it was.
  Future<TrashedFile> move(String path);

  /// Puts [file] back. Throws [FileSystemException] when it can't, also when
  /// something else has taken its place.
  Future<void> restore(TrashedFile file);
}

/// Matches names Android gives files it is about to remove or still writing:
/// `.trashed-<expiry>-<name>` and `.pending-<expiry>-<name>`.
final androidHoldingName = RegExp(
  r'^\.(trashed|pending)-\d+-',
  caseSensitive: false,
);

/// The trash of Android 11 and newer.
///
/// Android keeps a trashed file in its folder under the name
/// `.trashed-<expiry in seconds>-<name>`. The media store reads that name,
/// hides the file from apps and deletes it once the time has passed. It treats
/// a file renamed this way exactly like one trashed through its own API, and
/// this also works for files that are not media.
class AndroidTrash implements Trash {
  AndroidTrash({DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// The first Android version with a trash (Android 11).
  static const minSdk = 30;

  static const keepFor = Duration(days: 30);

  /// Longest file name, in bytes, that Linux file systems take.
  static const _maxNameBytes = 255;

  final DateTime Function() _now;

  @override
  String get note =>
      'Android keeps them in the trash for ${keepFor.inDays} days and then '
      'deletes them. To free the space sooner, delete them under Junk files, '
      '"Files in the trash".';

  @override
  Future<TrashedFile> move(String path) async {
    var expires = _now().add(keepFor).millisecondsSinceEpoch ~/ 1000;
    final name = p.basename(path);
    String target() => p.join(p.dirname(path), '.trashed-$expires-$name');
    if (utf8.encode(p.basename(target())).length > _maxNameBytes) {
      throw FileSystemException('Name too long for the trash', path);
    }
    // rename() replaces what is already there, so find a free name first.
    while (await _exists(target())) {
      expires++;
    }
    final to = target();
    await File(path).rename(to);
    return TrashedFile(path, to);
  }

  @override
  Future<void> restore(TrashedFile file) async {
    if (await _exists(file.original)) {
      throw FileSystemException('Another file is there now', file.original);
    }
    await File(file.current).rename(file.original);
  }
}

/// The freedesktop.org trash in the user's home, shared with file managers.
class DesktopTrash implements Trash {
  DesktopTrash(this.dir);

  final String dir;

  String get _files => p.join(dir, 'files');
  String get _info => p.join(dir, 'info');

  @override
  String get note =>
      'You can restore them from the trash in your file manager. The space is '
      'freed when you empty the trash.';

  /// Whether files can be moved here; false inside a sandbox that has no
  /// access to the trash.
  Future<bool> usable() async {
    try {
      await Directory(_files).create(recursive: true);
      await Directory(_info).create(recursive: true);
      final probe = await Directory(_files).createTemp('.spacesweep-');
      await probe.delete();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  @override
  Future<TrashedFile> move(String path) async {
    final base = p.basenameWithoutExtension(path);
    final ext = p.extension(path);
    for (var n = 1; ; n++) {
      final name = n == 1 ? '$base$ext' : '$base.$n$ext';
      final to = p.join(_files, name);
      final info = File(p.join(_info, '$name.trashinfo'));
      try {
        // Creating the info file claims the name, as the specification asks.
        await info.create(exclusive: true);
      } on PathExistsException {
        continue;
      }
      if (await _exists(to)) {
        await info.delete();
        continue;
      }
      try {
        final when = DateTime.now().toIso8601String().split('.').first;
        await info.writeAsString(
          '[Trash Info]\nPath=${Uri(path: path).path}\nDeletionDate=$when\n',
          flush: true,
        );
        await File(path).rename(to);
      } on FileSystemException {
        // Also when the file is on another disk: it stays where it is.
        await info.delete();
        rethrow;
      }
      return TrashedFile(path, to);
    }
  }

  @override
  Future<void> restore(TrashedFile file) async {
    if (await _exists(file.original)) {
      throw FileSystemException('Another file is there now', file.original);
    }
    await Directory(p.dirname(file.original)).create(recursive: true);
    await File(file.current).rename(file.original);
    final info = File(p.join(_info, '${p.basename(file.current)}.trashinfo'));
    if (await info.exists()) await info.delete();
  }
}

Future<bool> _exists(String path) async =>
    await FileSystemEntity.type(path, followLinks: false) !=
    FileSystemEntityType.notFound;
