import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel, PlatformException;
import 'package:path_provider/path_provider.dart';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show AnyhowException;

import '../app_state.dart' show errorText;
import '../src/rust/api/ssh.dart' as rust;
import 'files.dart';
import 'ssh.dart';

/// The SSH screens on top of `core-ssh`.
class RustSsh extends SshBackend {
  @override
  String? problem;
  @override
  List<SshGroup> groups = const [];
  @override
  List<SshHost> hosts = const [];
  @override
  List<SshKey> keys = const [];
  @override
  List<SshForward> forwards = const [];
  @override
  List<SshSnippet> snippets = const [];
  @override
  List<SshKnownHost> knownHosts = const [];
  @override
  List<SshRan> history = const [];
  @override
  SshKey? deviceKey;
  @override
  final List<SshSession> sessions = [];
  @override
  final List<SshTunnel> tunnels = [];

  /// Call it once the link is started. Sessions to servers that are not saved, and to linked
  /// devices, work also when this finds a [problem].
  Future<void> begin() async {
    try {
      final dir = await getApplicationSupportDirectory();
      await rust.startSsh(dataDir: dir.path);
      await loadKnownHosts();
      // The system may ask the user something first.
      await rust.openVault(
        key: Platform.isAndroid ? await _androidKey() : null,
      );
      await _load();
    } catch (e) {
      problem = errorText(e);
      notifyListeners();
    }
  }

  static Future<Uint8List?> _androidKey() async {
    try {
      return await const MethodChannel('zero_link/keystore')
          .invokeMethod('key');
    } on PlatformException catch (e) {
      throw AnyhowException(
        'This device has no place to keep secrets\n${e.message}',
      );
    }
  }

  Future<void> _load({bool notify = true}) async {
    final saved = await rust.saved();
    groups = [for (final g in saved.groups) _group(g)];
    hosts = [for (final h in saved.hosts) _host(h)];
    forwards = [for (final f in saved.forwards) _forward(f)];
    snippets = [for (final s in saved.snippets) _snippet(s)];
    keys = [for (final k in saved.keys) _key(k)];
    deviceKey = _key(saved.deviceKey);
    history = [for (final r in saved.history) (text: r.text, place: r.place)];
    if (notify) notifyListeners();
  }

  Future<void> loadKnownHosts() async {
    try {
      knownHosts = [
        for (final (address, fingerprint) in await rust.knownHosts())
          (address: _address(address), fingerprint: fingerprint),
      ];
    } catch (e) {
      problem ??= errorText(e);
    }
    notifyListeners();
  }

  /// Changes what is saved, and shows it.
  Future<T> _change<T>(
    Future<T> Function() change, {
    bool notify = true,
  }) async {
    if (problem case final problem?) throw AnyhowException(problem);
    final result = await change();
    await _load(notify: notify);
    return result;
  }

  @override
  Future<SshHost> saveHost(SshHost host, {String? password}) => _change(
    () async =>
        _host(await rust.saveHost(host: _toHost(host), password: password)),
  );

  @override
  Future<void> deleteHost(SshHost host) =>
      _change(() => rust.deleteHost(id: host.id));

  @override
  Future<SshGroup> saveGroup(SshGroup group, {String? password}) => _change(
    () async => _group(
      await rust.saveGroup(
        group: rust.Group(
          id: group.id,
          name: group.name,
          parent: group.parent,
          settings: _toSettings(group.settings),
        ),
        password: password,
      ),
    ),
  );

  @override
  Future<void> deleteGroup(SshGroup group) =>
      _change(() => rust.deleteGroup(id: group.id));

  @override
  Future<SshForward> saveForward(SshForward forward) => _change(
    () async => _forward(
      await rust.saveForward(
        forward: rust.SavedForward(
          id: forward.id,
          name: forward.name,
          through: forward.through,
          rule: _rule(forward),
        ),
      ),
    ),
  );

  @override
  Future<void> deleteForward(SshForward forward) =>
      _change(() => rust.deleteForward(id: forward.id));

  @override
  Future<SshSnippet> saveSnippet(SshSnippet snippet) => _change(
    () async => _snippet(
      await rust.saveSnippet(
        snippet: rust.Snippet(
          id: snippet.id,
          name: snippet.name,
          text: snippet.text,
          run: snippet.run,
        ),
      ),
    ),
  );

  @override
  Future<void> deleteSnippet(SshSnippet snippet) =>
      _change(() => rust.deleteSnippet(id: snippet.id));

  @override
  Future<SshKey> createKey(String name) =>
      _change(() async => _key(await rust.createKey(name: name)));

  @override
  Future<SshKey> importKey(String name, String pem, {String? passphrase}) =>
      _change(
        () async => _key(
          await rust.importKey(name: name, pem: pem, passphrase: passphrase),
        ),
      );

  @override
  Future<void> deleteKey(SshKey key) =>
      _change(() => rust.deleteKey(id: key.id));

  @override
  Future<void> addHistory(SshRan ran) async {
    // Nobody asked for it, so nobody has to hear that it is not kept.
    if (problem != null) return;
    await _change(
      () => rust.addHistory(
        ran: rust.Ran(text: ran.text, place: ran.place),
      ),
      notify: false,
    );
  }

  @override
  Future<void> forgetHistory(String? text) =>
      _change(() => rust.forgetHistory(text: text));

  @override
  Future<void> forgetHost(SshKnownHost host) async {
    await rust.forgetHost(address: _toAddress(host.address));
    await loadKnownHosts();
  }

  @override
  Future<SshConfig> readConfig([String? path]) async {
    final config = await rust.readConfig(path: path);
    return (
      path: config.path,
      hosts: [
        for (final found in config.hosts)
          (host: _host(found.host), keyFiles: found.keyFiles),
      ],
      leftOut: [
        for (final left in config.leftOut)
          (
            file: left.file,
            line: left.line,
            text: left.text,
            why: SshLeftOut.values.byName(left.why.name),
          ),
      ],
    );
  }

  @override
  Future<List<({String file, String error})>> importHosts(
    List<SshFound> hosts, {
    required bool withKeys,
  }) => _change(
    () async => [
      for (final (file, error) in await rust.importHosts(
        found: [
          for (final found in hosts)
            rust.Found(host: _toHost(found.host), keyFiles: found.keyFiles),
        ],
        withKeys: withKeys,
      ))
        (file: file, error: error),
    ],
  );

  @override
  SshSession open(SshPlace place) {
    final session = _Session(this, place).._open();
    sessions.add(session);
    notifyListeners();
    return session;
  }

  @override
  SshFiles openFiles(SshPlace place) => _Files(this, place).._open();

  @override
  void start(SshForward forward, SshPlace through) {
    tunnels.add(_Tunnel(this, forward, through).._open());
    notifyListeners();
  }

  @override
  void close(SshLink link) {
    if (link case final _RustLink link) link._close();
    sessions.remove(link);
    tunnels.remove(link);
    notifyListeners();
  }

  @override
  void wake() => rust.wakeSessions();
}

mixin _RustLink on SshLink {
  RustSsh get _ssh;

  late SshState _state = SshConnecting(_firstAddress);
  int? _id;
  bool _closed = false, _asked = false;

  SshAddress get _firstAddress => switch (place) {
    SshHost(:final addresses) => addresses.first,
    SshTarget(:final address) => address,
    // Its name is all there is to show of the link.
    SshDevice(:final name) => (host: name, port: 22),
  };

  @override
  SshState get state => _state;

  Future<int> _start();

  Future<void> _open() async {
    try {
      final id = await _start();
      if (_closed) return rust.closeSession(session: id);
      _id = id;
      while (true) {
        final event = await rust.nextEvent(session: id);
        if (event == null || _closed) return;
        await _on(event);
      }
    } catch (e) {
      if (!_closed) _set(SshEnded(error: errorText(e)));
    }
  }

  void _set(SshState state) {
    _state = state;
    notifyListeners();
  }

  Future<void> _on(rust.SshEvent event) async {
    switch (event) {
      case rust.SshEvent_State(:final state):
        _set(_shown(state));
        if (_asked && state is rust.State_Connected) {
          _asked = false;
          unawaited(_ssh.loadKnownHosts());
        }
      case rust.SshEvent_System(:final os):
        final host = place;
        if (host is SshHost && _ssh.host(host.id)?.os != os) {
          await _ssh._change(() => rust.seen(host: host.id, os: os));
        }
      case _:
    }
  }

  SshState _shown(rust.State state) => switch (state) {
    rust.State_Connecting(:final address, :final through) => SshConnecting(
      place is SshDevice ? _firstAddress : _address(address),
      through: through,
    ),
    rust.State_AskTrust(:final address, :final fingerprint, :final known) =>
      SshAskTrust(_address(address), fingerprint, known: known),
    rust.State_AskLogin(
      :final title,
      :final instructions,
      :final questions,
      :final wrong,
    ) =>
      SshAskLogin(
        [
          for (final (text, visible) in questions)
            (text: text, visible: visible),
        ],
        title: title,
        instructions: instructions,
        wrong: wrong,
      ),
    rust.State_Connected(:final address, :final kept, :final answers) =>
      SshConnected(
        address: place is SshDevice ? null : _address(address),
        keeper: switch (kept) {
          rust.Kept.exactly => null,
          rust.Kept.tmux => SshKeeper.tmux,
          rust.Kept.screen => SshKeeper.screen,
          rust.Kept.nothing => SshKeeper.nothing,
        },
        answers: answers,
      ),
    rust.State_Reconnecting(:final attempt, :final next) => SshReconnecting(
      attempt,
      next == null ? null : DateTime.fromMillisecondsSinceEpoch(next.toInt()),
    ),
    rust.State_Ended(:final code, :final error) => SshEnded(
      code: code,
      error: error,
    ),
  };

  @override
  void trust(bool yes) {
    _asked = yes;
    if (_id case final id?) rust.trustServer(session: id, yes: yes);
  }

  @override
  void answer(List<String>? answers) {
    if (_id case final id?) rust.answerServer(session: id, answers: answers);
  }

  @override
  void retry() {
    if (_id case final id?) {
      rust.retrySession(session: id);
    } else if (_state is SshEnded) {
      _set(SshConnecting(_firstAddress));
      unawaited(_open());
    }
  }

  void _close() {
    _closed = true;
    if (_id case final id?) rust.closeSession(session: id);
  }
}

class _Session extends SshSession with _RustLink {
  _Session(this._ssh, this.place);

  @override
  final RustSsh _ssh;
  @override
  final SshPlace place;

  /// What the server prints waits there until this is listened to, and while it is paused.
  late final _output = StreamController<SshOutput>(
    onListen: _taken,
    onResume: _taken,
  );
  var _taking = Completer<void>();
  final _typed = BytesBuilder();
  bool _writing = false;
  int _columns = 80, _rows = 24;

  @override
  Stream<SshOutput> get output => _output.stream;

  void _taken() {
    if (!_taking.isCompleted) _taking.complete();
  }

  @override
  Future<int> _start() async {
    final size = (_columns, _rows);
    final id = await rust.openSession(place: _place(place), size: size);
    if (size != (_columns, _rows)) {
      rust.resizeSession(session: id, columns: _columns, rows: _rows);
    }
    return id;
  }

  @override
  Future<void> _on(rust.SshEvent event) async {
    final output = switch (event) {
      rust.SshEvent_Output(:final data) => SshBytes(data),
      rust.SshEvent_Returned(:final found) => SshResumed(switch (found) {
        rust.Return_Exact() => SshResume.exact,
        rust.Return_Partial() => SshResume.partial,
        rust.Return_Tmux() => SshResume.tmux,
        rust.Return_Screen() => SshResume.screen,
        rust.Return_Nothing() => SshResume.none,
      }),
      _ => null,
    };
    if (output == null) return super._on(event);
    while (_output.isPaused && !_closed) {
      await (_taking = Completer()).future;
    }
    _output.add(output);
  }

  @override
  void _set(SshState state) {
    // Meant for a shell that may be another one after this.
    if (state is! SshConnected) _typed.clear();
    super._set(state);
  }

  @override
  bool write(String text) {
    if (_state is! SshConnected) return false;
    _typed.add(utf8.encode(text));
    if (!_writing) unawaited(_send());
    return true;
  }

  /// One at a time, or the keys could arrive in another order.
  Future<void> _send() async {
    _writing = true;
    while (_typed.isNotEmpty && !_closed) {
      await rust.writeSession(session: _id!, data: _typed.takeBytes());
    }
    _writing = false;
  }

  @override
  void resize(int columns, int rows) {
    _columns = columns.clamp(1, 0xffff);
    _rows = rows.clamp(1, 0xffff);
    if (_id case final id?) {
      rust.resizeSession(session: id, columns: _columns, rows: _rows);
    }
  }

  @override
  void _close() {
    super._close();
    _taken();
    unawaited(_output.close());
  }
}

class _Tunnel extends SshTunnel with _RustLink {
  _Tunnel(this._ssh, this.forward, this.place);

  @override
  final RustSsh _ssh;
  @override
  final SshForward forward;
  @override
  final SshPlace place;
  @override
  int? port;
  @override
  String? portError;

  @override
  Future<int> _start() =>
      rust.openSession(place: _place(place), forward: _rule(forward));

  @override
  Future<void> _on(rust.SshEvent event) async {
    if (event case rust.SshEvent_Forward(:final port, :final error)) {
      this.port = port;
      portError = error;
      notifyListeners();
    } else {
      await super._on(event);
    }
  }
}

class _Files extends SshFiles with _RustLink {
  _Files(this._ssh, this.place);

  @override
  final RustSsh _ssh;
  @override
  final SshPlace place;

  int get _session =>
      _id ?? (throw AnyhowException('The SSH connection was closed'));

  @override
  Future<int> _start() => rust.openSession(place: _place(place));

  @override
  Future<String> home() async =>
      latin1.decode(await rust.homeFolder(session: _session));

  @override
  Future<List<FileEntry>> list(String folder) async => [
    for (final entry in await rust.listFolder(
      session: _session,
      folder: latin1.encode(folder),
    ))
      FileEntry(
        path: latin1.decode(entry.path),
        name: entry.name,
        kind: FileKind.values.byName(entry.kind.name),
        size: entry.size.toInt(),
        modified: entry.modified == 0
            ? null
            : DateTime.fromMillisecondsSinceEpoch(entry.modified * 1000),
      ),
  ];

  @override
  Future<void> createFolder(String path) =>
      rust.createFolder(session: _session, path: latin1.encode(path));

  @override
  Future<void> rename(String from, String to) => rust.renameFile(
    session: _session,
    from: latin1.encode(from),
    to: latin1.encode(to),
  );

  @override
  Future<void> remove(FileEntry entry) =>
      rust.removeFile(session: _session, path: latin1.encode(entry.path));

  @override
  SshCopy download(String from, String into) => _Copy(
    rust.SshCopy(
      session: _session,
      upload: false,
      from: latin1.encode(from),
      into: utf8.encode(into),
    ),
  );

  @override
  SshCopy upload(String from, String into) => _Copy(
    rust.SshCopy(
      session: _session,
      upload: true,
      from: utf8.encode(from),
      into: latin1.encode(into),
    ),
  );
}

class _Copy extends SshCopy {
  _Copy(this._copy);

  final rust.SshCopy _copy;

  @override
  Stream<SshProgress> run({required bool overwrite}) {
    late final StreamSubscription<void> steps;
    late final StreamController<SshProgress> out;
    out = StreamController(
      onListen: () => steps = _copy
          .run(overwrite: overwrite)
          .listen(
            (p) => out.add((done: p.done, total: p.total, skipped: p.skipped)),
            onError: out.addError,
            onDone: out.close,
          ),
      onCancel: () async {
        await _copy.pause();
        await steps.cancel();
      },
    );
    return out.stream;
  }

  @override
  Future<void> discard() => _copy.discard();
}

rust.SshPlace _place(SshPlace place) => switch (place) {
  SshHost(:final id) => rust.SshPlace.host(id: id),
  SshDevice(:final fingerprint) => rust.SshPlace.device(
    fingerprint: fingerprint,
  ),
  SshTarget(:final user, :final address) => rust.SshPlace.typed(
    user: user,
    address: _toAddress(address),
  ),
};

SshAddress _address(rust.Address address) =>
    (host: address.host, port: address.port);
rust.Address _toAddress(SshAddress address) =>
    rust.Address(host: address.host, port: address.port);

SshGroup _group(rust.Group group) => SshGroup(
  id: group.id,
  name: group.name,
  parent: group.parent,
  settings: _settings(group.settings),
);

SshHost _host(rust.Host host) => SshHost(
  id: host.id,
  name: host.name,
  addresses: [for (final address in host.addresses) _address(address)],
  group: host.group,
  tags: host.tags,
  os: host.os,
  settings: _settings(host.settings),
);

rust.Host _toHost(SshHost host) => rust.Host(
  id: host.id,
  name: host.name,
  addresses: [for (final address in host.addresses) _toAddress(address)],
  group: host.group,
  tags: host.tags,
  os: host.os,
  settings: _toSettings(host.settings),
);

SshSettings _settings(rust.Settings settings) => SshSettings(
  user: settings.user,
  key: settings.key,
  hasPassword: settings.hasPassword,
  jumps: settings.jumps,
  proxy: switch (settings.proxy) {
    null => null,
    rust.Proxy(:final kind, :final address) => (
      kind: SshProxyKind.values.byName(kind.name),
      address: _address(address),
    ),
  },
  startup: settings.startup,
  keeper: switch (settings.keep) {
    null || rust.Keep.any => null,
    final keep => SshKeeper.values.byName(keep.name),
  },
  variables: switch (settings.variables) {
    null => null,
    final all => {for (final (name, value) in all) name: value},
  },
);

rust.Settings _toSettings(SshSettings settings) => rust.Settings(
  user: settings.user,
  key: settings.key,
  hasPassword: settings.hasPassword,
  jumps: settings.jumps,
  proxy: switch (settings.proxy) {
    null => null,
    (:final kind, :final address) => rust.Proxy(
      kind: rust.ProxyKind.values.byName(kind.name),
      address: _toAddress(address),
    ),
  },
  startup: settings.startup,
  keep: switch (settings.keeper) {
    null => null,
    final keeper => rust.Keep.values.byName(keeper.name),
  },
  variables: settings.variables?.entries.map((v) => (v.key, v.value)).toList(),
);

SshKey _key(rust.Key key) => (
  id: key.id,
  name: key.name,
  kind: key.kind,
  fingerprint: key.fingerprint,
  publicLine: key.publicLine,
);

SshSnippet _snippet(rust.Snippet snippet) => SshSnippet(
  id: snippet.id,
  name: snippet.name,
  text: snippet.text,
  run: snippet.run,
);

SshForward _forward(rust.SavedForward forward) {
  final (kind, port, to) = switch (forward.rule) {
    rust.Rule_Local(:final port, :final to) => (SshForwardKind.local, port, to),
    rust.Rule_Dynamic(:final port) => (SshForwardKind.dynamic, port, null),
    rust.Rule_Remote(:final port, :final to) => (
      SshForwardKind.remote,
      port,
      to,
    ),
  };
  return SshForward(
    id: forward.id,
    name: forward.name,
    through: forward.through,
    kind: kind,
    port: port,
    to: to == null ? null : _address(to),
  );
}

rust.Rule _rule(SshForward forward) => switch (forward.kind) {
  SshForwardKind.local => rust.Rule.local(
    port: forward.port,
    to: _toAddress(forward.to!),
  ),
  SshForwardKind.dynamic => rust.Rule.dynamic_(port: forward.port),
  SshForwardKind.remote => rust.Rule.remote(
    port: forward.port,
    to: _toAddress(forward.to!),
  ),
};
