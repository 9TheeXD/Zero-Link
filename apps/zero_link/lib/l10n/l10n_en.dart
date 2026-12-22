// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'l10n.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class L10nEn extends L10n {
  L10nEn([String locale = 'en']) : super(locale);

  @override
  String get starting => 'Starting…';

  @override
  String get startFailed => 'Zero-Link couldn\'t start';

  @override
  String get tryAgain => 'Try again';

  @override
  String get close => 'Close';

  @override
  String get cancel => 'Cancel';

  @override
  String get thisComputer => 'This computer';

  @override
  String get listening => 'Listening on';

  @override
  String get noNetwork => 'Not connected to a network';

  @override
  String get codeNeedsNetwork =>
      'The code appears once this computer is on a network.';

  @override
  String get pairedDevices => 'Paired devices';

  @override
  String get noPairedDevices =>
      'No paired devices yet. A phone appears here after it scans the code.';

  @override
  String get pairPhone => 'Pair a phone';

  @override
  String get pairPhoneHow =>
      'Open Zero-Link on the phone, tap Add computer, then scan this code.';

  @override
  String get pairingCode => 'Pairing QR code';

  @override
  String codeExpires(String time) {
    return 'Expires in $time';
  }

  @override
  String get codeFailed => 'Couldn\'t make a pairing code';

  @override
  String get newCode => 'New code';

  @override
  String get copyLink => 'Copy link';

  @override
  String get linkCopied => 'Link copied';

  @override
  String get pairingLink => 'Pairing link';

  @override
  String get connected => 'Connected';

  @override
  String get connecting => 'Connecting…';

  @override
  String get notConnected => 'Not connected';

  @override
  String get nearby => 'Nearby, not connected';

  @override
  String get notFound => 'Not found on this network';

  @override
  String get measuring => 'Measuring…';

  @override
  String get roundTrip => 'round trip';

  @override
  String roundTripSpoken(String time) {
    return 'Round trip $time milliseconds';
  }

  @override
  String get connect => 'Connect';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get forget => 'Forget';

  @override
  String forgetTitle(String name) {
    return 'Forget $name?';
  }

  @override
  String get forgetBody =>
      'It will be disconnected. To connect again, pair with a new code.';

  @override
  String get forgetFailed => 'Couldn\'t forget this device';

  @override
  String get codeRefused =>
      'This code was already used or has expired. Make a new code on the computer, then try again.';

  @override
  String get unpairedThere =>
      'The computer no longer knows this phone. Pair again with a new code.';

  @override
  String get versionMismatch =>
      'The two devices run versions that can\'t work together. Update Zero-Link on both.';

  @override
  String get noAnswer =>
      'No answer from the computer. Check that Zero-Link is open there and both are on the same network.';

  @override
  String linkFailed(String reason) {
    return 'Something went wrong: $reason';
  }

  @override
  String get computers => 'Computers';

  @override
  String get addComputer => 'Add computer';

  @override
  String get emptyTitle => 'Link your first computer';

  @override
  String get emptyStep1 => 'Open Zero-Link on the computer.';

  @override
  String get emptyStep2 => 'Keep both on the same network.';

  @override
  String get emptyStep3 => 'Tap Add computer and scan the code on its screen.';

  @override
  String get foundNearby => 'Found nearby';

  @override
  String get searching => 'Looking for computers on this network…';

  @override
  String get searchNone =>
      'Other computers running Zero-Link on this network show up here.';

  @override
  String get searchFailed =>
      'Couldn\'t search this network. You can still add a computer with its code.';

  @override
  String get nearbyUnpaired =>
      'Not paired. Scan the code on its screen to pair.';

  @override
  String get scanHow =>
      'Point the camera at the code on the computer\'s screen.';

  @override
  String get notOurCode => 'That isn\'t a Zero-Link code.';

  @override
  String get pasteInstead => 'Paste a link instead';

  @override
  String get scanInstead => 'Scan with the camera';

  @override
  String get pasteHow =>
      'On the computer, choose Copy link, send it to this phone, then paste it here.';

  @override
  String get paste => 'Paste';

  @override
  String get pair => 'Pair';

  @override
  String get linkInvalid => 'Paste the whole link. It starts with zerolink://';

  @override
  String get pairing => 'Pairing…';

  @override
  String get pairFailed => 'Couldn\'t pair';

  @override
  String get cameraDenied => 'Camera access is off';

  @override
  String get cameraDeniedBody =>
      'Allow the camera for Zero-Link in the phone\'s settings, or paste the link from the computer.';

  @override
  String get cameraUnavailable => 'No camera available';

  @override
  String get cameraUnavailableBody =>
      'Paste the link from the computer instead.';

  @override
  String versionBeta(String version) {
    return 'Version $version Beta';
  }

  @override
  String version(String version) {
    return 'Version $version';
  }

  @override
  String get versionDev => 'Development build';

  @override
  String get checkUpdate => 'Check for updates';

  @override
  String get checkingUpdate => 'Checking…';

  @override
  String get upToDate => 'You have the latest version';

  @override
  String get updateFailed => 'Couldn\'t check for updates';

  @override
  String updateAvailable(String version) {
    return 'Zero-Link $version is available';
  }

  @override
  String get viewRelease => 'View release';

  @override
  String get openFailed => 'Couldn\'t open the browser';

  @override
  String get licences => 'Licences';
}
