import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zero_link/update_check.dart';

import 'fakes.dart';

Map<String, Object?> release(String tag, {bool draft = false, String? url}) => {
  'tag_name': tag,
  'draft': draft,
  'prerelease': true,
  'html_url': url ?? 'https://github.com/9TheeXD/Zero-Link/releases/tag/$tag',
};

void main() {
  useFakes();

  test('versions compare as numbers', () {
    expect(parseVersion('v0.10.2'), (0, 10, 2));
    for (final bad in ['0.0.0-dev', '1.2', '1.2.3.4', 'v1.2.x', '']) {
      expect(parseVersion(bad), isNull, reason: bad);
    }
    expect(compareVersions((0, 10, 0), (0, 9, 9)), isPositive);
    expect(compareVersions((1, 0, 0), (0, 99, 99)), isPositive);
    expect(compareVersions((0, 1, 2), (0, 1, 10)), isNegative);
    expect(compareVersions((0, 1, 2), (0, 1, 2)), 0);
  });

  test('picks the highest published release on our own page', () {
    final newest = newestRelease(
      jsonEncode([
        release('v0.9.0'),
        release('v0.10.0'),
        release('v3.0.0', draft: true),
        release('nightly'),
        release('v4.0.0', url: 'https://evil.example/9TheeXD/Zero-Link/'),
        {'tag_name': 7},
      ]),
    );
    expect(newest?.tag, 'v0.10.0');
    expect(newestRelease('[]'), isNull);
    expect(
      () => newestRelease('{"message":"rate limited"}'),
      throwsA(anything),
    );
  });

  test('only this repository on github.com can be opened', () {
    bool allowed(String url) => isReleasePage(Uri.parse(url));
    expect(
      allowed('https://github.com/9TheeXD/Zero-Link/releases/tag/v1.0.0'),
      isTrue,
    );
    for (final bad in [
      'http://github.com/9TheeXD/Zero-Link/releases',
      'https://github.com.evil.example/9TheeXD/Zero-Link/releases',
      'https://github.com@evil.example/9TheeXD/Zero-Link/releases',
      'https://github.com:444/9TheeXD/Zero-Link/releases',
      'https://github.com/9TheeXD/Zero-Link/../../other/repo',
      'https://github.com/9TheeXD/Zero-Link/%2e%2e/%2e%2e/other/repo',
      'https://github.com/9TheeXD/Zero-Link-fake/releases',
      'javascript:alert(1)',
    ]) {
      expect(allowed(bad), isFalse, reason: bad);
    }
  });

  testWidgets('a manual check reports failure', (tester) async {
    // flutter_test answers every HTTP request with 400.
    await pumpApp(tester, desktop);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't check for updates"), findsOneWidget);
  });

  testWidgets('dismissing a release is remembered', (tester) async {
    final state = await pumpApp(tester, desktop);
    state.update = newestRelease(jsonEncode([release('v0.2.0')]));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Zero-Link 0.2.0 is available'), findsOneWidget);
    await tester.tap(find.byTooltip('Close').first);
    await tester.pump();
    expect(find.text('Zero-Link 0.2.0 is available'), findsNothing);
    final saved = File('${dataDir.path}/update_check.json').readAsStringSync();
    expect(jsonDecode(saved), {'dismissed': 'v0.2.0'});
  });
}
