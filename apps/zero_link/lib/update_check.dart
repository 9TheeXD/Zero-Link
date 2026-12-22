import 'dart:convert';
import 'dart:io';

const appVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '0.0.0-dev',
);

const _repo = '9TheeXD/Zero-Link';

typedef Version = (int, int, int);
typedef Release = ({Version version, String tag, Uri page});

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
Release? newestRelease(String body) {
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
        newest = (version: version, tag: tag, page: page);
      }
    }
  }
  return newest;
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
