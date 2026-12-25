import 'dart:async';

import 'package:flutter/foundation.dart';

import 'files.dart';
import 'folders.dart';
import 'ssh.dart';

enum CopyState { waiting, running, paused, exists, failed, done }

/// A copy in the list, one for each file or folder the user chose.
class Transfer extends ChangeNotifier {
  Transfer({
    required this.work,
    required this.server,
    required this.upload,
    required this.name,
    required this.into,
    this.from,
  });

  final SshCopy work;
  final SshFiles server;
  final bool upload;
  final String name;

  /// The folder it goes to, on the side it goes to.
  final String into;

  /// What to read on this device, for an upload.
  final String? from;

  CopyState state = CopyState.waiting;
  int done = 0, total = 0;
  List<String> skipped = const [];
  Object? error;

  /// What is unfinished could not be removed at the other side.
  bool leftover = false;
  bool _overwrite = false;
  StreamSubscription<SshProgress>? _run;

  /// Completes when the run before has stopped writing.
  Future<void> _stopped = Future.value();

  bool get unfinished => state != CopyState.done;

  void _set(CopyState state) {
    this.state = state;
    notifyListeners();
  }
}

/// The file section: the folders on screen and every copy. It outlives the page.
class FilesDesk extends ChangeNotifier {
  FilesDesk(this.ssh, {FileSide? local})
    : here = FileView(local ?? LocalFiles());

  // Folders already copy several files at once.
  static const _atOnce = 3;

  final SshBackend ssh;
  final FileView here;

  /// The server on screen.
  SshFiles? server;
  FileView? there;
  final transfers = <Transfer>[];

  /// Taken with the keys or the menu, for the other side or to move within the same.
  ({FileView from, List<FileEntry> entries, bool cut})? clip;

  bool _connected = false;

  /// Every open one: a server left behind stays until its copies are done.
  final _servers = <SshFiles>{};

  void connect(SshPlace place) => show(ssh.openFiles(place));

  void show(SshFiles next) {
    if (next == server) return;
    clip = null;
    server?.removeListener(_onServer);
    there?.dispose();
    server = next..addListener(_onServer);
    _connected = false;
    there = FileView(next)..addListener(notifyListeners);
    _servers.add(next);
    _tidy();
    _onServer();
    notifyListeners();
  }

  void leave() {
    clip = null;
    server?.removeListener(_onServer);
    there?.dispose();
    server = there = null;
    _tidy();
    notifyListeners();
  }

  /// The folder the system's back leads to on a phone. Null leaves the section.
  String? get above => switch (there) {
    FileView(:final folder?, :final home, :final side) when folder != home =>
      side.parent(folder),
    _ => null,
  };

  void _onServer() {
    final view = there!;
    final connected = server!.state is SshConnected;
    if (connected &&
        !_connected &&
        (view.folder == null || view.error != null)) {
      view.open();
    }
    _connected = connected;
  }

  void _tidy() {
    final needed = {
      ?server,
      for (final copy in transfers)
        if (copy.unfinished) copy.server,
    };
    for (final left in _servers.difference(needed)) {
      _servers.remove(left);
      ssh.close(left);
    }
  }

  void download(Iterable<FileEntry> entries, String into) {
    for (final entry in entries) {
      _add(
        name: entry.name,
        upload: false,
        into: into,
        work: server!.download(entry.path, into),
      );
    }
  }

  /// [files] are local paths and their names.
  void upload(Iterable<(String, String)> files, {String? into}) {
    into ??= there!.folder!;
    for (final (path, name) in files) {
      _add(
        name: name,
        upload: true,
        into: into,
        work: server!.upload(path, into),
        from: path,
      );
    }
  }

  /// Whether [entries] can go from one view to [folder] in another, or in the same.
  bool canPut(
    FileView from,
    List<FileEntry> entries,
    FileView to,
    String? folder,
  ) =>
      folder != null &&
      entries.isNotEmpty &&
      {here, there}.containsAll({from, to}) &&
      (from != to || from.canMove(entries, folder));

  /// Copies to the other side, moves within the same.
  void put(FileView from, List<FileEntry> entries, FileView to, String folder) {
    if (!canPut(from, entries, to, folder)) return;
    if (from == to) {
      from.move(entries, folder);
    } else if (from == here) {
      upload([for (final e in entries) (e.path, e.name)], into: folder);
    } else {
      download(entries, folder);
    }
    from.select({});
  }

  void take(FileView from, {required bool cut}) {
    if (from.chosen.isEmpty) return;
    clip = (from: from, entries: from.chosen, cut: cut);
    notifyListeners();
  }

  void dropClip() {
    clip = null;
    notifyListeners();
  }

  /// What was cut stays on its side, what was copied goes to the other.
  bool canPaste(FileView to) => switch (clip) {
    (:final from, :final entries, :final cut) =>
      cut == (from == to) && canPut(from, entries, to, to.folder),
    null => false,
  };

  void paste(FileView to) {
    final (:from, :entries, cut: _) = clip!;
    dropClip();
    put(from, entries, to, to.folder!);
  }

  void _add({
    required String name,
    required bool upload,
    required String into,
    required SshCopy work,
    String? from,
  }) {
    transfers.add(
      Transfer(
        work: work,
        server: server!,
        upload: upload,
        name: name,
        into: into,
        from: from,
      ),
    );
    _next();
    notifyListeners();
  }

  void _next() {
    var free =
        _atOnce - transfers.where((t) => t.state == CopyState.running).length;
    for (final copy in transfers) {
      if (free > 0 && copy.state == CopyState.waiting) {
        free--;
        _start(copy);
      }
    }
  }

  Future<void> _start(Transfer copy) async {
    copy
      ..error = null
      .._set(CopyState.running);
    await copy._stopped;
    bool isOver() => copy.state != CopyState.running || copy._run != null;
    if (isOver()) return;
    if (copy.from case final from?) {
      try {
        await Folders.fetch(from);
      } catch (e) {
        if (isOver()) return;
        copy.error = e;
        return _ended(copy, CopyState.failed);
      }
      if (isOver()) return;
    }
    copy._run = copy.work
        .run(overwrite: copy._overwrite)
        .listen(
          (progress) => copy
            ..done = progress.done
            ..total = progress.total
            ..skipped = progress.skipped
            ..notifyListeners(),
          onError: (Object error) {
            copy.error = error;
            final exists = fileFailure(error).startsWith(alreadyExists);
            _ended(copy, exists ? CopyState.exists : CopyState.failed);
          },
          onDone: () => _ended(copy, CopyState.done),
          cancelOnError: true,
        );
  }

  void _ended(Transfer copy, CopyState state) {
    copy
      .._run = null
      .._set(state);
    _next();
    if (state == CopyState.done) {
      final view = !copy.upload
          ? here
          : copy.server == server
          ? there!
          : null;
      if (view != null && view.folder == copy.into) view.open();
      _tidy();
    }
    notifyListeners();
  }

  Future<void> pause(Transfer copy) async {
    if (copy._run case final run?) copy._stopped = run.cancel();
    copy
      .._run = null
      .._set(CopyState.paused);
    _next();
    await copy._stopped;
  }

  void resume(Transfer copy, {bool overwrite = false}) {
    if (copy.server.state is SshEnded) copy.server.retry();
    copy
      .._overwrite |= overwrite
      ..leftover = false
      .._set(CopyState.waiting);
    _next();
  }

  /// Stops it and removes what is unfinished. When that fails it says so, and a second time only
  /// forgets it.
  Future<void> cancel(Transfer copy) async {
    if (copy.unfinished && !copy.leftover) {
      await pause(copy);
      try {
        await copy.work.discard();
      } catch (e) {
        copy
          ..error = e
          ..leftover = true
          .._set(CopyState.failed);
        return;
      }
    }
    transfers.remove(copy);
    _tidy();
    notifyListeners();
  }

  void clearDone() {
    transfers.removeWhere((copy) => !copy.unfinished);
    notifyListeners();
  }
}
