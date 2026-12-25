import 'package:flutter/foundation.dart';

import '../src/rust/api/link.dart' show DeviceKind, DeviceOs;
import 'files.dart';

typedef SshAddress = ({String host, int port});

/// What a program on the server keeps alive when the connection drops.
enum SshKeeper { tmux, screen, nothing }

enum SshProxyKind { socks5, http }

typedef SshProxy = ({SshProxyKind kind, SshAddress address});

/// What a host can take over from its group. Null means it does.
class SshSettings {
  const SshSettings({
    this.user,
    this.key,
    this.hasPassword = false,
    this.jumps,
    this.proxy,
    this.startup,
    this.keeper,
    this.variables,
  });

  final String? user;

  /// The id of an [SshKey].
  final String? key;

  /// The password itself never comes back from where it is kept.
  final bool hasPassword;

  /// Ids of the hosts to go through, in order.
  final List<String>? jumps;
  final SshProxy? proxy;

  /// A command to run once connected.
  final String? startup;

  /// Null tries both.
  final SshKeeper? keeper;

  /// Set in the shell.
  final Map<String, String>? variables;
}

class SshGroup {
  const SshGroup({
    required this.id,
    required this.name,
    this.parent,
    this.settings = const SshSettings(),
  });

  /// Empty before it is first saved.
  final String id;
  final String name;
  final String? parent;
  final SshSettings settings;
}

/// Something to connect to.
sealed class SshPlace {
  const SshPlace();

  String get name;
}

/// Typed as `user@host`, and not saved.
class SshTarget extends SshPlace {
  const SshTarget({this.user, required this.address});

  final String? user;
  final SshAddress address;

  @override
  String get name =>
      user == null ? formatAddress(address) : '$user@${formatAddress(address)}';
}

/// A linked Zero Link device. SSH runs inside the link, as far as its owner allows.
class SshDevice extends SshPlace {
  const SshDevice({
    required this.fingerprint,
    required this.name,
    required this.os,
    required this.kind,
  });

  final String fingerprint;
  @override
  final String name;
  final DeviceOs os;
  final DeviceKind kind;
}

class SshHost extends SshPlace {
  const SshHost({
    required this.id,
    required this.name,
    required this.addresses,
    this.group,
    this.tags = const [],
    this.os,
    this.settings = const SshSettings(),
  });

  /// Empty before it is first saved.
  final String id;
  @override
  final String name;

  /// In the order they are tried.
  final List<SshAddress> addresses;
  final String? group;
  final List<String> tags;

  /// The `ID` of its /etc/os-release, or `windows` or `macos`. Null until it was seen once.
  final String? os;
  final SshSettings settings;
}

/// [local] and [dynamic] open a port on this device, [remote] opens one on the server. Only
/// programs on the same machine reach it.
enum SshForwardKind { local, dynamic, remote }

class SshForward {
  const SshForward({
    required this.id,
    required this.name,
    required this.through,
    required this.kind,
    this.port = 0,
    this.to,
  });

  /// Empty before it is first saved.
  final String id;
  final String name;

  /// The id of an [SshHost], or the fingerprint of an [SshDevice].
  final String through;
  final SshForwardKind kind;

  /// The port to open, 0 for any. On this device another one is taken if it is in use.
  final int port;

  /// As seen from the far end of the port. Null when [dynamic]: each program says where to go.
  final SshAddress? to;
}

/// What ever comes back of a private key: never the key itself.
typedef SshKey = ({
  String id,
  String name,
  String kind,
  String fingerprint,

  /// The line for `authorized_keys` on a server.
  String publicLine,
});

typedef SshKnownHost = ({SshAddress address, String fingerprint});

class SshSnippet {
  const SshSnippet({
    required this.id,
    required this.name,
    required this.text,
    this.run = false,
  });

  /// Empty before it is first saved.
  final String id;
  final String name;
  final String text;

  /// Enter follows it.
  final bool run;
}

/// A command that was run, and the [SshPlaceKey.key] of where.
typedef SshRan = ({String text, String place});

/// A host in an ssh_config file. The id of [host] is its name in the file, and so are its jumps.
typedef SshFound = ({SshHost host, List<String> keyFiles});

enum SshLeftOut { match, include, unsupported }

/// A line that was not understood, so that what it asks for is missing.
typedef SshLeftOutLine = ({String file, int line, String text, SshLeftOut why});

typedef SshConfig = ({
  String path,
  List<SshFound> hosts,
  List<SshLeftOutLine> leftOut,
});

typedef SshQuestion = ({String text, bool visible});

sealed class SshState {
  const SshState();
}

/// [through] names the hosts on the way.
class SshConnecting extends SshState {
  const SshConnecting(this.address, {this.through = const []});

  final SshAddress address;
  final List<String> through;
}

/// Waits for [SshLink.trust]. [known] is the fingerprint seen before, if it is another now.
class SshAskTrust extends SshState {
  const SshAskTrust(this.address, this.fingerprint, {this.known});

  final SshAddress address;
  final String fingerprint;
  final String? known;
}

/// Waits for [SshLink.answer]. The words are the server's, not ours.
class SshAskLogin extends SshState {
  const SshAskLogin(
    this.questions, {
    this.title = '',
    this.instructions = '',
    this.wrong = false,
  });

  final String title;
  final String instructions;
  final List<SshQuestion> questions;

  /// The server has just refused the answers of before, or the saved password.
  final bool wrong;
}

class SshConnected extends SshState {
  const SshConnected({this.address, this.keeper, this.answers = true});

  /// The one of the server that worked. Null for a linked device.
  final SshAddress? address;

  /// Null when a linked device keeps the programs itself.
  final SshKeeper? keeper;

  /// False while nothing comes back from the server, but there is still hope.
  final bool answers;
}

class SshReconnecting extends SshState {
  const SshReconnecting(this.attempt, this.next);

  final int attempt;

  /// Null while it is trying.
  final DateTime? next;
}

/// [error] is null when the shell ended by itself.
class SshEnded extends SshState {
  const SshEnded({this.code, this.error});

  final int? code;
  final String? error;
}

/// What a reconnect found of the programs that were running.
enum SshResume { exact, partial, tmux, screen, none }

/// A connection that comes back by itself. Notifies when [state] changes.
abstract class SshLink extends ChangeNotifier {
  SshPlace get place;
  SshState get state;

  void trust(bool yes);

  /// Null gives up.
  void answer(List<String>? answers);

  /// Reconnects now, also after it ended.
  void retry();

  String get title => place.name;

  /// The host may have been edited since.
  bool leadsTo(SshHost host) => switch (place) {
    SshHost(:final id) => id == host.id,
    _ => false,
  };
}

/// A running terminal.
abstract class SshSession extends SshLink {
  /// Bytes to show, and what each reconnect found, in order. One listener.
  Stream<SshOutput> get output;

  /// False when it was dropped, for want of a connection. It is never typed later: that shell may
  /// be another one.
  bool write(String text);
  void resize(int columns, int rows);
}

/// The files of a server.
abstract class SshFiles extends SshLink with ServerPaths {
  /// Copy a file, or a folder with everything in it, into a folder. Each starts when it is run.
  SshCopy download(String from, String into);
  SshCopy upload(String from, String into);
}

/// Bytes so far, of all files together. The last one says what was left out: links, devices, and
/// names this device can't hold.
typedef SshProgress = ({int done, int total, List<String> skipped});

/// One copy, which remembers how far it has come.
abstract class SshCopy {
  /// Goes on where it stopped, also over reconnects. Cancelling pauses, and completes once nothing
  /// is written any more. Without [overwrite] it fails if a file is already there.
  Stream<SshProgress> run({required bool overwrite});

  /// Removes the unfinished parts.
  Future<void> discard();
}

/// A forward that is on.
abstract class SshTunnel extends SshLink {
  SshForward get forward;

  /// The port that is really open. Null until it is.
  int? get port;

  /// Why it is not. The other tunnels go on.
  String? get portError;
}

sealed class SshOutput {
  const SshOutput();
}

class SshBytes extends SshOutput {
  const SshBytes(this.bytes);

  final Uint8List bytes;
}

class SshResumed extends SshOutput {
  const SshResumed(this.kind);

  final SshResume kind;
}

/// What the SSH screens need. Notifies when any list changes.
abstract class SshBackend extends ChangeNotifier {
  /// Why nothing can be saved, and nothing saved is shown.
  String? get problem => null;

  List<SshGroup> get groups;
  List<SshHost> get hosts;
  List<SshKey> get keys;
  List<SshSession> get sessions;
  List<SshForward> get forwards;
  List<SshTunnel> get tunnels;
  List<SshSnippet> get snippets;
  List<SshKnownHost> get knownHosts;

  /// The latest first, each text once per place. It may hold secrets, so it is kept encrypted.
  List<SshRan> get history;

  /// How many commands of one place are kept.
  static const historyLimit = 500;

  /// Puts it first. Does not notify.
  Future<void> addHistory(SshRan ran);

  /// Everywhere it was run. Null forgets all of them.
  Future<void> forgetHistory(String? text);

  /// Used where no other key is chosen. Null when it could not be read.
  SshKey? get deviceKey;

  /// [password] replaces the saved one; an empty one removes it.
  Future<SshHost> saveHost(SshHost host, {String? password});
  Future<void> deleteHost(SshHost host);
  Future<SshGroup> saveGroup(SshGroup group, {String? password});

  /// What is inside moves to its parent.
  Future<void> deleteGroup(SshGroup group);

  SshSession open(SshPlace place);

  /// The caller closes it. It is not one of [sessions].
  SshFiles openFiles(SshPlace place);
  Future<SshForward> saveForward(SshForward forward);
  Future<void> deleteForward(SshForward forward);

  /// Adds one of [tunnels]. [close] takes it away.
  void start(SshForward forward, SshPlace through);

  Future<SshSnippet> saveSnippet(SshSnippet snippet);
  Future<void> deleteSnippet(SshSnippet snippet);

  /// Makes a new Ed25519 key.
  Future<SshKey> createKey(String name);

  /// [passphrase] opens [pem] and is not kept.
  Future<SshKey> importKey(String name, String pem, {String? passphrase});

  /// Hosts and groups that chose it are left without a choice.
  Future<void> deleteKey(SshKey key);

  /// Its key is asked about again on the next connection.
  Future<void> forgetHost(SshKnownHost host);

  /// Reads an ssh_config file, the user's own one without a [path]. Saves nothing.
  Future<SshConfig> readConfig([String? path]);

  /// A jump that is not in [hosts] is the saved host of that name. Copies private keys only
  /// [withKeys], and returns those it could not copy.
  Future<List<({String file, String error})>> importHosts(
    List<SshFound> hosts, {
    required bool withKeys,
  });

  void close(SshLink link);

  /// The app is back in front: every link checks its connection now.
  void wake();
}

extension SshPlaceKey on SshPlace {
  /// Names it in what is remembered for it.
  String get key => switch (this) {
    SshHost(:final id) => id,
    SshDevice(:final fingerprint) => fingerprint,
    SshTarget(:final name) => name,
  };
}

extension SshInheritance on SshBackend {
  SshGroup? group(String? id) => groups.where((g) => g.id == id).firstOrNull;
  SshHost? host(String id) => hosts.where((h) => h.id == id).firstOrNull;

  /// The nearest group from [id] up that sets [read], and what it sets.
  (SshGroup, T)? inherited<T>(String? id, T? Function(SshSettings) read) {
    final seen = <String>{};
    for (var g = group(id); g != null && seen.add(g.id); g = group(g.parent)) {
      if (read(g.settings) case final value?) return (g, value);
    }
    return null;
  }

  /// Hosts and groups that log in with it, also when they take it over from a group.
  List<String> usersOf(SshKey key) => [
    for (final h in hosts)
      if ((h.settings.key ?? inherited(h.group, (s) => s.key)?.$2) == key.id)
        h.name,
    for (final g in groups)
      if (g.settings.key == key.id) g.name,
  ];

  String? userOf(SshHost host) =>
      host.settings.user ?? inherited(host.group, (s) => s.user)?.$2;
}

String formatAddress(SshAddress address, {bool always = false}) {
  final host = address.host.contains(':') ? '[${address.host}]' : address.host;
  return address.port == 22 && !always ? address.host : '$host:${address.port}';
}

final _address = RegExp(
  r'^(?:\[([0-9A-Fa-f:.]+)\]|([A-Za-z0-9_][A-Za-z0-9._-]*))(?::(\d{1,5}))?$',
);

/// Reads `host`, `host:22`, `[fd00::2]:22` or a bare IPv6 address. Null for anything else, and
/// without a port when [port] is null.
SshAddress? parseSshAddress(String text, {int? port = 22}) {
  if (RegExp(r'^[0-9A-Fa-f:]*:[0-9A-Fa-f:.]*:[0-9A-Fa-f:.]*$').hasMatch(text)) {
    return port == null ? null : (host: text, port: port);
  }
  final match = _address.firstMatch(text);
  if (match == null) return null;
  port = match[3] == null ? port : int.parse(match[3]!);
  if (port == null || port < 1 || port > 65535) return null;
  return (host: match[1] ?? match[2]!, port: port);
}

/// Reads `ssh user@host -p 22`, `user@host` or `user@host:22`. Null for anything else, which
/// is then a search.
SshTarget? parseSshTarget(String text) {
  final words = text.trim().split(RegExp(r'\s+'));
  final command = words.first == 'ssh';
  if (command) words.removeAt(0);
  int? port;
  final flag = words.indexWhere((word) => word.startsWith('-p'));
  if (command && flag >= 0) {
    final joined = words.removeAt(flag).substring(2);
    final value = joined.isNotEmpty
        ? joined
        : flag < words.length
        ? words.removeAt(flag)
        : '';
    port = int.tryParse(value);
    if (port == null) return null;
  }
  if (words.length != 1) return null;
  final (user, at) = switch (words.single.lastIndexOf('@')) {
    < 0 => (null, words.single),
    final i => (words.single.substring(0, i), words.single.substring(i + 1)),
  };
  if (!command && user == null) return null;
  // A leading dash would be an option to ssh, not a name.
  if (user != null && (user.isEmpty || user.startsWith('-'))) return null;
  final address = parseSshAddress(at);
  if (address == null) return null;
  if (port != null && (port < 1 || port > 65535)) return null;
  return SshTarget(
    user: user,
    address: (host: address.host, port: port ?? address.port),
  );
}
