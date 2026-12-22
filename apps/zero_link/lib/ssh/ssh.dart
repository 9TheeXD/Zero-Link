import 'package:flutter/foundation.dart';

typedef SshAddress = ({String host, int port});
typedef SshTarget = ({String? user, SshAddress address});

/// What a program on the server keeps alive when the connection drops.
enum SshKeeper { tmux, screen }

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

class SshHost {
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
  final String name;

  /// In the order they are tried.
  final List<SshAddress> addresses;
  final String? group;
  final List<String> tags;

  /// The `ID` of its /etc/os-release, or `windows` or `macos`. Null until it was seen once.
  final String? os;
  final SshSettings settings;
}

typedef SshKey = ({String id, String name, String kind});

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

/// Waits for [SshSession.trust]. [known] is the fingerprint seen before, if it is another now.
class SshAskTrust extends SshState {
  const SshAskTrust(this.address, this.fingerprint, {this.known});

  final SshAddress address;
  final String fingerprint;
  final String? known;
}

/// Waits for [SshSession.answer]. The words are the server's, not ours.
class SshAskLogin extends SshState {
  const SshAskLogin(this.questions, {this.title = '', this.instructions = ''});

  final String title;
  final String instructions;
  final List<SshQuestion> questions;
}

class SshConnected extends SshState {
  const SshConnected();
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

/// A running terminal. Notifies when [state] changes.
abstract class SshSession extends ChangeNotifier {
  String get title;
  SshHost? get host;
  SshState get state;

  /// Bytes to show, and what each reconnect found, in order. One listener.
  Stream<SshOutput> get output;

  void write(String text);
  void resize(int columns, int rows);
  void trust(bool yes);

  /// Null gives up.
  void answer(List<String>? answers);

  /// Reconnects now, also after it ended.
  void retry();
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
  List<SshGroup> get groups;
  List<SshHost> get hosts;
  List<SshKey> get keys;
  List<SshSession> get sessions;

  /// [password] replaces the saved one; an empty one removes it.
  Future<SshHost> saveHost(SshHost host, {String? password});
  Future<void> deleteHost(SshHost host);
  Future<SshGroup> saveGroup(SshGroup group, {String? password});

  /// What is inside moves to its parent.
  Future<void> deleteGroup(SshGroup group);

  SshSession open(SshHost host);
  SshSession openTarget(SshTarget target);
  void close(SshSession session);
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

  String? userOf(SshHost host) =>
      host.settings.user ?? inherited(host.group, (s) => s.user)?.$2;
}

String formatAddress(SshAddress address) {
  final host = address.host.contains(':') ? '[${address.host}]' : address.host;
  return address.port == 22 ? address.host : '$host:${address.port}';
}

final _address = RegExp(
  r'^(?:\[([0-9A-Fa-f:.]+)\]|([A-Za-z0-9_][A-Za-z0-9._-]*))(?::(\d{1,5}))?$',
);

/// Reads `host`, `host:22`, `[fd00::2]:22` or a bare IPv6 address. Null for anything else.
SshAddress? parseSshAddress(String text) {
  if (RegExp(r'^[0-9A-Fa-f:]*:[0-9A-Fa-f:.]*:[0-9A-Fa-f:.]*$').hasMatch(text)) {
    return (host: text, port: 22);
  }
  final match = _address.firstMatch(text);
  if (match == null) return null;
  final port = int.parse(match[3] ?? '22');
  if (port < 1 || port > 65535) return null;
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
  return (
    user: user,
    address: (host: address.host, port: port ?? address.port),
  );
}
