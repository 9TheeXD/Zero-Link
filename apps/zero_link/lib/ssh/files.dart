import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../app_state.dart' show errorText;

enum FileKind { file, folder, link, other }

class FileEntry {
  const FileEntry({
    required this.path,
    required this.name,
    required this.kind,
    this.size = 0,
    this.modified,
  });

  /// For the other calls of the same [FileSide], never to show.
  final String path;
  final String name;
  final FileKind kind;
  final int size;
  final DateTime? modified;
}

/// One end of a copy. A path belongs to the side it came from.
abstract interface class FileSide {
  /// The folder to begin in.
  Future<String> home();
  Future<List<FileEntry>> list(String folder);
  Future<void> createFolder(String path);

  /// Never replaces what is already at [to].
  Future<void> rename(String from, String to);

  /// A folder goes with everything in it, but not with what its links lead to.
  Future<void> remove(FileEntry entry);

  /// Null at the top.
  String? parent(String folder);
  String join(String folder, String name);
  String show(String path);
  String read(String shown);
}

const alreadyExists = 'A file or folder with this name already exists';

/// In the sentences of core-ssh, also for a failure on this device.
String fileFailure(Object error) {
  if (error is! FileSystemException) return errorText(error);
  final sentence = switch (error.osError?.errorCode) {
    2 || 3 => 'The file or folder does not exist',
    1 || 5 || 13 => 'You may not open or change this file or folder',
    17 || 80 || 183 => alreadyExists,
    123 => 'This name cannot be used on this device',
    _ => 'This device could not read or write its files',
  };
  return '$sentence\n${error.path ?? ''} ${error.osError?.message ?? error.message}';
}

class LocalFiles implements FileSide {
  const LocalFiles();

  @override
  Future<String> home() async {
    if (Platform.isAndroid) {
      final own = (await getExternalStorageDirectory())!.path;
      // Older ones keep apps out of the shared folder, or want a permission first.
      final sdk = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
      return sdk < 30 ? own : '${own.split('/Android/').first}/Download';
    }
    if (Platform.isIOS) return (await getApplicationDocumentsDirectory()).path;
    return Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ??
        Directory.current.path;
  }

  /// Above the drives of Windows.
  static const _drives = '';

  @override
  Future<List<FileEntry>> list(String folder) async {
    if (folder == _drives) {
      return [
        for (var c = 0x41; c <= 0x5a; c++)
          if (await Directory('${String.fromCharCode(c)}:\\').exists())
            FileEntry(
              path: '${String.fromCharCode(c)}:\\',
              name: '${String.fromCharCode(c)}:',
              kind: FileKind.folder,
            ),
      ];
    }
    final found = await Directory(folder).list(followLinks: false).toList();
    return Future.wait([
      for (final entity in found)
        () async {
          final kind = switch (entity) {
            Directory() => FileKind.folder,
            File() => FileKind.file,
            Link() => FileKind.link,
            _ => FileKind.other,
          };
          final stat = await entity.stat();
          return FileEntry(
            path: entity.path,
            name: entity.path.substring(
              entity.path.lastIndexOf(Platform.pathSeparator) + 1,
            ),
            kind: kind,
            size: stat.size < 0 ? 0 : stat.size,
            modified: stat.type == FileSystemEntityType.notFound
                ? null
                : stat.modified,
          );
        }(),
    ]);
  }

  @override
  Future<void> createFolder(String path) async {
    await _mustBeFree(path);
    await Directory(path).create();
  }

  @override
  Future<void> rename(String from, String to) async {
    // Another case of the same name is the same file on Windows.
    if (!Platform.isWindows || from.toLowerCase() != to.toLowerCase()) {
      await _mustBeFree(to);
    }
    final type = await FileSystemEntity.type(from, followLinks: false);
    await switch (type) {
      FileSystemEntityType.directory => Directory(from).rename(to),
      FileSystemEntityType.link => Link(from).rename(to),
      _ => File(from).rename(to),
    };
  }

  static Future<void> _mustBeFree(String path) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type != FileSystemEntityType.notFound) {
      throw FileSystemException('', path, const OSError('', 17));
    }
  }

  @override
  Future<void> remove(FileEntry entry) => switch (entry.kind) {
    FileKind.folder => Directory(entry.path).delete(recursive: true),
    FileKind.link => Link(entry.path).delete(),
    _ => File(entry.path).delete(),
  };

  @override
  String? parent(String folder) {
    if (folder == _drives) return null;
    final up = Directory(folder).parent.path;
    if (up != folder) return up;
    return Platform.isWindows ? _drives : null;
  }

  @override
  String join(String folder, String name) =>
      folder.endsWith(Platform.pathSeparator)
      ? '$folder$name'
      : '$folder${Platform.pathSeparator}$name';

  @override
  String show(String path) => path;
  @override
  String read(String shown) => shown;
}

/// Paths of a server are bytes, which need not be UTF-8: here one character is one byte.
mixin ServerPaths implements FileSide {
  @override
  String? parent(String folder) {
    final path = folder.endsWith('/')
        ? folder.substring(0, folder.length - 1)
        : folder;
    final at = path.lastIndexOf('/');
    return at < 0
        ? null
        : at == 0
        ? '/'
        : path.substring(0, at);
  }

  @override
  String join(String folder, String name) =>
      '$folder${folder.endsWith('/') ? '' : '/'}${read(name)}';

  @override
  String show(String path) =>
      utf8.decode(latin1.encode(path), allowMalformed: true);

  @override
  String read(String shown) => latin1.decode(utf8.encode(shown));
}

/// A folder of one side on screen.
class FileView extends ChangeNotifier {
  FileView(this.side);

  final FileSide side;

  /// Where it began. Null until the first folder is open.
  String? home;
  String? folder;
  List<FileEntry>? entries;
  Object? error;
  bool loading = false, showHidden = false;

  /// Paths in [folder].
  Set<String> selected = {};
  int _turn = 0;

  List<FileEntry> get chosen => [
    for (final entry in shown)
      if (selected.contains(entry.path)) entry,
  ];

  List<FileEntry> get shown => [
    for (final entry in entries ?? const <FileEntry>[])
      if (showHidden || !entry.name.startsWith('.')) entry,
  ];

  /// Opens [to], or [folder] again. When that fails, the folder before stays.
  Future<void> open([String? to]) async {
    final turn = ++_turn;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final next = to ?? folder ?? (home = await side.home());
      final found = await side.list(next);
      if (turn != _turn) return;
      found.sort((a, b) {
        final folders = (b.kind == FileKind.folder ? 1 : 0).compareTo(
          a.kind == FileKind.folder ? 1 : 0,
        );
        return folders != 0
            ? folders
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      if (next != folder) selected = {};
      folder = next;
      entries = found;
      selected = selected.intersection({for (final e in found) e.path});
    } catch (e) {
      if (turn != _turn) return;
      error = e;
    }
    loading = false;
    notifyListeners();
  }

  /// Changes something here and lists the folder again, whether it worked or not.
  Future<void> change(Future<void> Function() what) async {
    Object? failure;
    try {
      await what();
    } catch (e) {
      failure = e;
    }
    if (_turn < 0) return;
    await open();
    if (failure != null && _turn >= 0) {
      error = failure;
      notifyListeners();
    }
  }

  void select(Set<String> paths) {
    selected = paths;
    notifyListeners();
  }

  void toggleHidden() {
    showHidden = !showHidden;
    selected = {for (final entry in chosen) entry.path};
    notifyListeners();
  }

  void clearError() {
    error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _turn = -1;
    super.dispose();
  }
}
