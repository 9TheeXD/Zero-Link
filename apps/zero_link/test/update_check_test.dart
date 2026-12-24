import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zero_link/android.dart';
import 'package:zero_link/app_state.dart';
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

  test('finds the file this system can install', () {
    Map<String, Object?> asset(String name, {String? url, String? digest}) => {
      'name': name,
      'browser_download_url':
          url ??
          'https://github.com/9TheeXD/Zero-Link/releases/download/v1.0.0/$name',
      'size': 3,
      'digest': digest ?? 'sha256:${'a' * 64}',
    };
    Download? file(List<Object?> assets, [String suffix = '-Windows.exe']) =>
        newestRelease(
          jsonEncode([
            {...release('v1.0.0'), 'assets': assets},
          ]),
          suffix: suffix,
        )?.file;

    final apk = asset('ZeroLink-1.0.0-Android.apk');
    const exe = 'ZeroLink-1.0.0-Windows.exe';
    expect(file([apk, asset(exe)])?.url.pathSegments.last, exe);
    expect(file([apk]), isNull);
    // Google blocks this one on the phone, so the usual app must never take it.
    final control = asset('ZeroLink-1.0.0-Android-Control.apk');
    expect(file([control], '-Android.apk'), isNull);
    expect(file([asset(exe, url: 'https://evil.example/$exe')]), isNull);
    expect(file([asset(exe, digest: 'md5:1')]), isNull);
    expect(file([7]), isNull);
  });

  test('only the published bytes are kept', () async {
    final to = File('${dataDir.path}/setup.exe');
    final good = (url: Uri(), size: 3, sha256: '${sha256.convert([1, 2, 3])}');
    Future<void> save(List<List<int>> chunks) =>
        saveVerified(Stream.fromIterable(chunks), good, to, (_) {});

    await save([
      [1],
      [2, 3],
    ]);
    expect(to.readAsBytesSync(), [1, 2, 3]);
    for (final bad in [
      [1, 2],
      [1, 2, 4],
      [1, 2, 3, 4],
    ]) {
      await expectLater(save([bad]), throwsFormatException);
      expect(to.existsSync(), isFalse, reason: '$bad');
    }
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
    await tester.ensureVisible(find.text('Check for updates'));
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't check for updates"), findsOneWidget);
  });

  testWidgets('the one from Google Play leaves updates to it', (tester) async {
    fromPlay = true;
    addTearDown(() => fromPlay = false);
    final state = await pumpApp(tester, desktop);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Privacy policy'), findsOneWidget);
    expect(find.text('Check for updates'), findsNothing);
    await state.checkForUpdate(manual: true);
    expect(state.updateStatus, UpdateStatus.idle, reason: 'it asked GitHub');
  });

  testWidgets('a failed update leads to the release page', (tester) async {
    final state = await pumpApp(tester, desktop);
    state.update = (
      version: (0, 2, 0),
      tag: 'v0.2.0',
      page: Uri.parse('https://github.com/9TheeXD/Zero-Link/releases'),
      file: (url: Uri.parse('https://github.com/x.exe'), size: 1, sha256: ''),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(() async {
      await tester.tap(find.text('Update now').first);
      while (state.updateProgress != null) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pump();
    expect(find.text('Update now'), findsNothing);
    expect(find.textContaining("couldn't be installed"), findsOneWidget);
  });

  testWidgets('an update Windows did not allow can be tried again', (
    tester,
  ) async {
    final state = await pumpApp(tester, desktop);
    state.update = (
      version: (0, 2, 0),
      tag: 'v0.2.0',
      page: Uri.parse('https://github.com/9TheeXD/Zero-Link/releases'),
      file: (url: Uri.parse('https://github.com/x.exe'), size: 1, sha256: ''),
    );
    state.updateDeclined = true;
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Setup did not start'), findsOneWidget);
    expect(find.text('Update now'), findsOneWidget);
  });

  testWidgets('dismissing a release is remembered', (tester) async {
    final state = await pumpApp(tester, desktop);
    state.update = newestRelease(jsonEncode([release('v0.2.0')]));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Zero Link 0.2.0 is available'), findsOneWidget);
    await tester.tap(find.byTooltip('Close').first);
    await tester.pump();
    expect(find.text('Zero Link 0.2.0 is available'), findsNothing);
    final saved = File('${dataDir.path}/update_check.json').readAsStringSync();
    expect(jsonDecode(saved), {'dismissed': 'v0.2.0'});
  });
}
