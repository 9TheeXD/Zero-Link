import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:zero_link/src/rust/api/link.dart' as link;
import 'package:zero_link/src/rust/frb_generated.dart';

/// Run by CI on an Android emulator against `peer host` on the machine around it.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('pairs with a real host and measures the round trip', () async {
    await RustLib.init();
    final dir = await getApplicationSupportDirectory();
    await link.start(
      dataDir: dir.path,
      deviceName: 'emulator',
      kind: link.DeviceKind.phone,
    );
    final rtt = link.events().firstWhere((e) => e is link.LinkEvent_Rtt);
    // Through a shell and adb, `&` does not survive, so CI passes the link in hex.
    const hex = String.fromEnvironment('PAIRING_URI_HEX');
    final uri = String.fromCharCodes([
      for (var i = 0; i < hex.length; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ]);
    await link.pair(uri: uri);
    final event = await rtt.timeout(const Duration(seconds: 10));
    printOnFailure('$event');
  });
}
