import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'android.dart' show controllable, fromPlay, hasGitHub;

const appVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '0.0.0-dev',
);

const _repo = hasGitHub ? '9TheeXD/Zero-Link' : '';

typedef Version = (int, int, int);
typedef Download = ({Uri url, int size, String sha256});
typedef Release = ({Version version, String tag, Uri page, Download? file});

/// The end of the name of the file this app can install by itself. Null where the system leaves
/// that to a store, a package manager or a sideloading tool, and for the portable Windows version.
final String? installableSuffix = !hasGitHub || fromPlay
    ? null
    : Platform.isAndroid
    ? (controllable ? '-Android-Control.apk' : '-Android.apk')
    : Platform.isWindows &&
          File(
            '${File(Platform.resolvedExecutable).parent.path}\\uninstall.exe',
          ).existsSync()
    ? '-Windows.exe'
    : null;

/// There Flatpak brings updates, and the app runs in a sandbox.
final bool inFlatpak = Platform.environment.containsKey('FLATPAK_ID');

/// Null for anything that isn't plain `X.Y.Z`, such as a development build.
Version? parseVersion(String text) {
  final match = RegExp(r'^v?(\d{1,6})\.(\d{1,6})\.(\d{1,6})$').firstMatch(text);
  if (match == null) return null;
  return (int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!));
}

int compareVersions(Version a, Version b) {
  if (a.$1 != b.$1) return a.$1.compareTo(b.$1);
  if (a.$2 != b.$2) return a.$2.compareTo(b.$2);
  return a.$3.compareTo(b.$3);
}

bool isReleasePage(Uri url) =>
    url.toString().startsWith('https://github.com/$_repo/');

/// The highest published `vX.Y.Z` in a GitHub releases response, prereleases included.
Release? newestRelease(String body, {String? suffix}) {
  Release? newest;
  for (final item in jsonDecode(body) as List) {
    if (item case {
      'draft': false,
      'tag_name': final String tag,
      'html_url': final String link,
    }) {
      final version = tag.startsWith('v') ? parseVersion(tag) : null;
      final page = Uri.tryParse(link);
      if (version == null || page == null || !isReleasePage(page)) continue;
      if (newest == null || compareVersions(version, newest.version) > 0) {
        newest = (
          version: version,
          tag: tag,
          page: page,
          file: suffix == null ? null : _file(item['assets'], suffix),
        );
      }
    }
  }
  return newest;
}

Download? _file(Object? assets, String suffix) {
  if (assets is! List) return null;
  for (final asset in assets) {
    if (asset
        case {
          'name': final String name,
          'browser_download_url': final String link,
          'size': final int size,
          'digest': final String digest,
        }
        when name.endsWith(suffix)) {
      final url = Uri.tryParse(link);
      final hash = RegExp(r'^sha256:([0-9a-f]{64})$').firstMatch(digest)?[1];
      if (url != null && isReleasePage(url) && hash != null) {
        return (url: url, size: size, sha256: hash);
      }
    }
  }
  return null;
}

/// Writes [bytes] to [to] and throws, leaving nothing behind, unless they are exactly [file].
Future<void> saveVerified(
  Stream<List<int>> bytes,
  Download file,
  File to,
  void Function(double) onProgress,
) async {
  final sink = to.openWrite();
  try {
    var done = 0;
    final hash = await sha256
        .bind(
          bytes.map((chunk) {
            done += chunk.length;
            if (done > file.size) throw const FormatException('too long');
            sink.add(chunk);
            onProgress(done / file.size);
            return chunk;
          }),
        )
        .first;
    if (done != file.size || '$hash' != file.sha256) {
      throw const FormatException('not the published file');
    }
    await sink.close();
  } catch (_) {
    await sink.close().catchError((_) {});
    if (to.existsSync()) to.deleteSync();
    rethrow;
  }
}

Future<File> downloadUpdate(
  Download file,
  void Function(double) onProgress,
) async {
  final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
  if (dir.existsSync()) dir.deleteSync(recursive: true);
  dir.createSync(recursive: true);
  final to = File('${dir.path}/${file.url.pathSegments.last}');
  final client = HttpClient()
    ..userAgent = 'zero-link'
    ..connectionTimeout = const Duration(seconds: 15);
  try {
    final response = await (await client.getUrl(file.url)).close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('GitHub answered ${response.statusCode}');
    }
    await saveVerified(
      response.timeout(const Duration(seconds: 30)),
      file,
      to,
      onProgress,
    );
    return to;
  } finally {
    client.close(force: true);
  }
}

/// Hands [file] to the system, which asks the user. False if they said no or setup did not start.
Future<bool> startInstall(File file) async {
  if (Platform.isAndroid) {
    await const MethodChannel('zero_link/update')
        .invokeMethod<void>('install', file.path);
    return true;
  }
  final path = file.path.replaceAll('/', r'\').replaceAll("'", "''");
  final result = await Process.run(
    '${Platform.environment['SystemRoot'] ?? r'C:\Windows'}'
    r'\System32\WindowsPowerShell\v1.0\powershell.exe',
    [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      "\$ErrorActionPreference = 'Stop'; "
          "Start-Process -FilePath '$path' -Verb RunAs -ArgumentList '/UPDATE'",
    ],
  );
  if (result.exitCode != 0) return false;
  // Setup waits for this program to end and opens the new one.
  exit(0);
}

Future<String> fetchReleases() async {
  final client = HttpClient()..userAgent = 'zero-link';
  try {
    return await () async {
      final request = await client.getUrl(
        Uri.https('api.github.com', '/repos/$_repo/releases', {
          'per_page': '10',
        }),
      );
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('GitHub answered ${response.statusCode}');
      }
      return utf8.decodeStream(response);
    }().timeout(const Duration(seconds: 15));
  } finally {
    client.close(force: true);
  }
}
