import 'package:flutter/foundation.dart';

typedef SshAddress = ({String host, int port});
typedef SshTarget = ({String? user, SshAddress address});

class SshGroup {
  const SshGroup({required this.id, required this.name, this.parent});

  final String id;
  final String name;
  final String? parent;
}

class SshHost {
  const SshHost({
    required this.id,
    required this.name,
    required this.addresses,
    this.user,
    this.group,
    this.tags = const [],
    this.os,
  });

  final String id;
  final String name;

  /// In the order they are tried.
  final List<SshAddress> addresses;
  final String? user;
  final String? group;
  final List<String> tags;

  /// The `ID` of its /etc/os-release, or `windows` or `macos`. Null until it was seen once.
  final String? os;
}

/// A running terminal.
class SshSession {
  SshSession(this.id, this.title, {this.host});

  final String id;
  final String title;
  final SshHost? host;
}

/// What the SSH screens need. Notifies when any list changes.
abstract class SshBackend extends ChangeNotifier {
  List<SshGroup> get groups;
  List<SshHost> get hosts;
  List<SshSession> get sessions;

  SshSession open(SshHost host);
  SshSession openTarget(SshTarget target);
  void close(SshSession session);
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
  final match = RegExp(
    r'^(?:([^\s@:-][^\s@:]*)@)?(?:\[([0-9A-Fa-f:.]+)\]|([A-Za-z0-9_][A-Za-z0-9._-]*))(?::(\d{1,5}))?$',
  ).firstMatch(words.single);
  if (match == null || !command && match[1] == null) return null;
  port ??= int.parse(match[4] ?? '22');
  if (port < 1 || port > 65535) return null;
  return (user: match[1], address: (host: match[2] ?? match[3]!, port: port));
}
