import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../app_state.dart' show errorText;
import 'folders.dart';

String formatSize(int bytes) {
  const units = ['B', 'kB', 'MB', 'GB', 'TB'];
  var size = bytes.toDouble();
  var unit = 0;
  // 999.95 would round up to 1000.
  while (size >= 999.95 && unit < units.length - 1) {
    size /= 1000;
    unit++;
  }
  return '${size.toStringAsFixed(unit == 0 || size >= 100 ? 0 : 1)} ${units[unit]}';
}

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

  FileType get type => switch (kind) {
    FileKind.folder => FileType.folder,
    FileKind.link => FileType.link,
    FileKind.other => FileType.other,
    FileKind.file => _types[extension] ?? FileType.other,
  };

  /// Without the dot, in lower case. Empty for `.profile` and `README`.
  String get extension {
    final dot = name.lastIndexOf('.');
    return dot < 1 ? '' : name.substring(dot + 1).toLowerCase();
  }
}

/// What a name says about its file, in the order of sorting by type.
enum FileType {
  folder,
  link,
  image,
  video,
  audio,
  document,
  code,
  text,
  archive,
  program,
  other,
}

final _types = {
  for (final MapEntry(:key, :value) in const {
    FileType.image: 'png jpg jpeg gif webp bmp ico heic heif avif tif tiff',
    FileType.video: 'mp4 mkv mov avi webm m4v mpg mpeg wmv ts 3gp',
    FileType.audio: 'mp3 flac wav ogg opus m4a aac wma mid',
    FileType.document: 'pdf doc docx odt rtf xls xlsx ods ppt pptx odp epub',
    FileType.code:
        'dart rs py js mjs jsx tsx c h cc cpp hpp cs java kt kts swift go rb '
        'php lua pl sh bash zsh fish ps1 bat cmd sql html htm css scss vue '
        'svg xml json yaml yml toml gradle cmake proto diff patch tf nix',
    FileType.text:
        'txt md log csv tsv ini cfg conf env properties srt tex rst pub pem '
        'service lock',
    FileType.archive:
        'zip tar gz tgz bz2 xz zst 7z rar jar iso img dmg deb rpm',
    FileType.program: 'exe msi apk ipa appimage so dll bin',
  }.entries)
    for (final extension in value.split(' ')) extension: key,
};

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

  /// Where [entry] is once it is in [folder], by its real name and not by the one shown.
  String moved(FileEntry entry, String folder);

  /// Null when it has to be fetched first.
  File? local(FileEntry entry);
  String show(String path);
  String read(String shown);
}

const alreadyExists = 'A file or folder with this name already exists';
const otherDrive = 'This cannot be moved to another drive, only copied';

/// In the sentences of core-ssh, also for a failure on this device.
String fileFailure(Object error) {
  if (error is! FileSystemException) return errorText(error);
  final sentence = switch (error.osError?.errorCode) {
    2 || 3 => 'The file or folder does not exist',
    1 || 5 || 13 => 'You may not open or change this file or folder',
    // Windows and the others number these two differently.
    17 when Platform.isWindows => otherDrive,
    18 when !Platform.isWindows => otherDrive,
    17 || 80 || 183 => alreadyExists,
    123 => 'This name cannot be used on this device',
    _ => 'This device could not read or write its files',
  };
  return '$sentence\n${error.path ?? ''} ${error.osError?.message ?? error.message}';
}

class LocalFiles implements FileSide {
  LocalFiles([this.roots = const {}]);

  /// All that a phone lets this app see, by the path, with the name to show. The first one is where
  /// received files are, and nothing is above any of them. Empty on a computer.
  Map<String, String> roots;

  /// After the owner of an iPhone or iPad added or removed one.
  Future<void> findFolders() async {
    final MapEntry(:key, :value) = roots.entries.first;
    roots = {key: value, ...await Folders.list()};
  }

  @override
  Future<String> home() async {
    if (Platform.isAndroid) {
      final own = (await getExternalStorageDirectory())!.path;
      // Older ones keep apps out of the shared folder, or want a permission first.
      final sdk = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
      if (sdk < 30) {
        roots = {own: 'Zero Link'};
        return own;
      }
      final storage = own.split('/Android/').first;
      roots = {storage: ''};
      return '$storage/Download';
    }
    if (Platform.isIOS && roots.isEmpty) {
      // As the Files app calls it.
      roots = {(await getApplicationDocumentsDirectory()).path: 'Zero Link'};
      await findFolders();
    }
    if (roots.isNotEmpty) return roots.keys.first;
    return Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ??
        Directory.current.path;
  }

  static final _placeholder = RegExp(r'^\.(.+)\.icloud$');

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
          final name = entity.path.substring(
            entity.path.lastIndexOf(Platform.pathSeparator) + 1,
          );
          // iOS has this in place of a file that is only in iCloud.
          final away = roots.isEmpty ? null : _placeholder.firstMatch(name)?[1];
          if (away != null) {
            return FileEntry(
              path: join(folder, away),
              name: away,
              kind: FileKind.file,
            );
          }
          return FileEntry(
            path: entity.path,
            name: name,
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
      throw FileSystemException('', path, const OSError('', 80));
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
    if (folder == _drives || roots.containsKey(folder)) return null;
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
  String moved(FileEntry entry, String folder) => join(folder, entry.name);

  @override
  File? local(FileEntry entry) => File(entry.path);

  @override
  String show(String path) {
    for (final MapEntry(key: root, value: name) in roots.entries) {
      if (path == root || path.startsWith('$root/')) {
        return '$name${path.substring(root.length)}';
      }
    }
    return path;
  }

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
  String moved(FileEntry entry, String folder) =>
      '$folder${folder.endsWith('/') ? '' : '/'}'
      '${entry.path.substring(entry.path.lastIndexOf('/') + 1)}';

  @override
  File? local(FileEntry entry) => null;

  @override
  String show(String path) =>
      utf8.decode(latin1.encode(path), allowMalformed: true);

  @override
  String read(String shown) => latin1.decode(utf8.encode(shown));
}

/// [folder] and those above it, from the top, each with its own name.
List<(String path, String name)> crumbs(FileSide side, String folder) {
  final found = <(String, String)>[];
  for (String? at = folder; at != null; at = side.parent(at)) {
    final shown = side.show(at);
    final parts = shown.split(RegExp(r'[/\\]')).where((p) => p.isNotEmpty);
    found.insert(0, (at, parts.lastOrNull ?? shown));
  }
  return found;
}

enum FileSort { name, size, modified, type }

final fileLook = FileLook();

/// How folders are shown, on this device.
class FileLook extends ChangeNotifier {
  static const sizes = 5;

  bool grid = false, down = false;

  /// From 0 to [sizes] - 1.
  int size = 1;
  FileSort sort = FileSort.name;
  File? _file;

  Future<void> load() async {
    Map<String, dynamic> saved = const {};
    try {
      final dir = (await getApplicationSupportDirectory()).path;
      _file = File('$dir/files.json');
      saved = jsonDecode(_file!.readAsStringSync()) as Map<String, dynamic>;
    } catch (_) {
      // Nothing was changed yet.
    }
    grid = saved['grid'] == true;
    down = saved['down'] == true;
    size = switch (saved['size']) {
      final int size when size >= 0 && size < sizes => size,
      _ => 1,
    };
    sort = FileSort.values.asNameMap()[saved['sort']] ?? FileSort.name;
    notifyListeners();
  }

  void change({bool? grid, int? size, FileSort? sort, bool? down}) {
    this.grid = grid ?? this.grid;
    this.size = size ?? this.size;
    this.sort = sort ?? this.sort;
    this.down = down ?? this.down;
    notifyListeners();
    try {
      _file?.writeAsStringSync(
        jsonEncode({
          'grid': this.grid,
          'size': this.size,
          'sort': this.sort.name,
          'down': this.down,
        }),
      );
    } on FileSystemException {
      // Worst case it is chosen again next time.
    }
  }

  /// The same column again turns the order around. New and large files are looked for first.
  void sortBy(FileSort by) => change(
    sort: by,
    down: by == sort ? !down : by == FileSort.size || by == FileSort.modified,
  );

  int compare(FileEntry a, FileEntry b) {
    final folders = (b.kind == FileKind.folder ? 1 : 0).compareTo(
      a.kind == FileKind.folder ? 1 : 0,
    );
    if (folders != 0) return folders;
    final names = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    final order = switch (sort) {
      FileSort.name => 0,
      FileSort.size => a.size.compareTo(b.size),
      FileSort.modified => (a.modified?.millisecondsSinceEpoch ?? 0).compareTo(
        b.modified?.millisecondsSinceEpoch ?? 0,
      ),
      FileSort.type =>
        a.type != b.type
            ? a.type.index.compareTo(b.type.index)
            : a.extension.compareTo(b.extension),
    };
    // Equal ones stay in the order of their names either way.
    if (order == 0) return down && sort == FileSort.name ? -names : names;
    return down ? -order : order;
  }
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

  /// The path the keys work on, and where a range of them began.
  String? cursor, _anchor;
  int _turn = 0;

  List<FileEntry> _shown = const [];
  Object? _shownFor;

  List<FileEntry> get chosen => [
    for (final entry in shown)
      if (selected.contains(entry.path)) entry,
  ];

  List<FileEntry> get shown {
    final now = (entries, showHidden, fileLook.sort, fileLook.down);
    if (_shownFor != now) {
      _shownFor = now;
      _shown = [
        for (final entry in entries ?? const <FileEntry>[])
          if (showHidden || !entry.name.startsWith('.')) entry,
      ]..sort(fileLook.compare);
    }
    return _shown;
  }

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
      final paths = {for (final e in found) e.path};
      if (next != folder) {
        selected = {};
        // Going up ends on the folder it came from.
        cursor = folder;
      }
      folder = next;
      entries = found;
      selected = selected.intersection(paths);
      if (!paths.contains(cursor)) cursor = null;
      if (!paths.contains(_anchor)) _anchor = null;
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

  /// Whether [entries] of the folder on screen can move to [into]: not where they are, and no
  /// folder into itself.
  bool canMove(List<FileEntry> entries, String into) {
    final way = {for (final (path, _) in crumbs(side, into)) path};
    return entries.every(
      (e) => side.parent(e.path) != into && !way.contains(e.path),
    );
  }

  Future<void> move(List<FileEntry> entries, String into) => change(() async {
    for (final entry in entries) {
      await side.rename(entry.path, side.moved(entry, into));
    }
  });

  void select(Set<String> paths) {
    selected = paths;
    notifyListeners();
  }

  void selectAll() => select({for (final entry in shown) entry.path});

  /// Chooses [path] alone, or adds or takes it away, or all from the last one to it.
  void point(String path, {bool toggle = false, bool extend = false}) {
    final paths = [for (final entry in shown) entry.path];
    if (extend) {
      final from = paths.indexOf(_anchor ?? cursor ?? path);
      final to = paths.indexOf(path);
      final first = from < 0 ? to : min(from, to);
      selected = paths.sublist(first, max(from, to) + 1).toSet();
      _anchor ??= cursor ?? path;
    } else {
      selected = !toggle
          ? {path}
          : selected.contains(path)
          ? ({...selected}..remove(path))
          : {...selected, path};
      _anchor = path;
    }
    cursor = path;
    notifyListeners();
  }

  /// Moves the cursor by [by] entries, as far as there are any.
  void step(int by, {bool extend = false}) {
    if (shown.isEmpty) return;
    final at = shown.indexWhere((entry) => entry.path == cursor);
    final next = at < 0 ? 0 : (at + by).clamp(0, shown.length - 1);
    point(shown[next].path, extend: extend);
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
