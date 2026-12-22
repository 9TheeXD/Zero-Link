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
  String get thisDevice => 'This device';

  @override
  String get noNetwork => 'Not connected to a network';

  @override
  String get pairedDevices => 'Paired devices';

  @override
  String get emptyHow =>
      'No paired devices yet. To pair two devices, show the code on one and scan or type it on the other. Either one can show it.';

  @override
  String get foundNearby => 'Found nearby';

  @override
  String get searching =>
      'Looking for devices with Zero-Link open on this network…';

  @override
  String get searchNone =>
      'Other devices with Zero-Link open on this network show up here.';

  @override
  String get searchFailed =>
      'Couldn\'t search this network. You can still pair with a code.';

  @override
  String get pair => 'Pair';

  @override
  String get showCode => 'Show code';

  @override
  String get enterCode => 'Enter code';

  @override
  String get scanCode => 'Scan code';

  @override
  String get showCodeHow =>
      'On the other device, scan this code or type the six digits.';

  @override
  String get pairingCode => 'Pairing QR code';

  @override
  String digitsSpoken(String digits) {
    return 'Pairing digits: $digits';
  }

  @override
  String get digitsLocked =>
      'The digits are off after too many wrong tries. The QR code still works. For new digits, choose New code.';

  @override
  String codeExpires(String time) {
    return 'Expires in $time';
  }

  @override
  String get codeFailed => 'Couldn\'t make a pairing code';

  @override
  String get codeNeedsNetwork =>
      'The code appears once this device is on a network.';

  @override
  String get newCode => 'New code';

  @override
  String get keepOpen =>
      'Keep Zero-Link on screen here. Other devices can reach this one only while it is open.';

  @override
  String get enterCodeHow =>
      'Choose Show code on the other device, then pick it here.';

  @override
  String get useAddress => 'Not listed? Enter its address';

  @override
  String get useAddressHow =>
      'Choose Show code on the other device, then type the address and digits it shows.';

  @override
  String get addressWithDigits =>
      'If this device isn\'t listed on the other one, type this address there too:';

  @override
  String get enterCodeHowWide =>
      'Choose Show code on the other device, then pick it under Found nearby.';

  @override
  String typeDigitsFrom(String name) {
    return 'Type the six digits shown on $name';
  }

  @override
  String get openShowCode =>
      'If you see no digits there, choose Show code on that device.';

  @override
  String get chooseOther => 'Choose another device';

  @override
  String get ipAddress => 'Address (IP:port)';

  @override
  String get ipAddressHint => 'Shown with the digits on the other device';

  @override
  String get ipAddressInvalid => 'Type an address like 192.168.1.20:53124';

  @override
  String get portMissing =>
      'The port is missing. Add the colon and the number after it. Every device has its own.';

  @override
  String get sixDigits => 'Six digits';

  @override
  String get digitsMissing => 'Type all six digits';

  @override
  String get connected => 'Connected';

  @override
  String get connecting => 'Connecting…';

  @override
  String get nearby => 'Nearby, not connected';

  @override
  String get notFound => 'Not found on this network';

  @override
  String get connectsToUs => 'Not connected. That device connects to this one.';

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
  String get wrongDigits =>
      'Those digits are wrong. Check the other screen and type them again.';

  @override
  String get lockedThere =>
      'Too many wrong tries. Choose New code on the other device, then type the new digits.';

  @override
  String get codeRefused =>
      'This code was already used or has expired. Make a new code on the other device, then try again.';

  @override
  String get unpairedThere =>
      'The other device no longer knows this one. Pair them again with a new code.';

  @override
  String get versionMismatch =>
      'The two devices run versions that can\'t work together. Update Zero-Link on both.';

  @override
  String get wrongDevice =>
      'A different device answered at that address. Pair again with a new code.';

  @override
  String get unreachable =>
      'The other device can\'t be reached from this network. Check these:';

  @override
  String get ownDevice =>
      'That is this device. Use the code or address of the other one.';

  @override
  String get noAddress =>
      'This device doesn\'t know the other one\'s address. Open Zero-Link there so it can be found, or pair again.';

  @override
  String get notOpen =>
      'Zero-Link is not open on the other device. Open it there, then try again.';

  @override
  String get cannotConnect => 'Couldn\'t connect to the other device.';

  @override
  String get closedThere => 'The other device closed the connection.';

  @override
  String get refusedThere =>
      'The other device couldn\'t accept the connection. Try again.';

  @override
  String get unpairedHere =>
      'This device is no longer paired. Pair it again with a new code.';

  @override
  String get cannotHost =>
      'This device couldn\'t start listening for connections.';

  @override
  String get dataError =>
      'Couldn\'t read or save Zero-Link\'s data on this device.';

  @override
  String linkFailed(String reason) {
    return 'Something went wrong: $reason';
  }

  @override
  String get noAnswer => 'No answer from the other device. Check these:';

  @override
  String get noAnswerOpen =>
      'Zero-Link is open there, and on screen if it is a phone or tablet.';

  @override
  String get noAnswerFirewall =>
      'If it runs Windows, its firewall allows Zero-Link. If not, the app there shows an Allow button.';

  @override
  String get noAnswerWifi => 'Both are on the same network, not a guest Wi-Fi.';

  @override
  String get localNetworkSetting =>
      'In Settings, Privacy & Security, Local Network, Zero-Link is turned on.';

  @override
  String get notStarted =>
      'Zero-Link is not running properly. Close it and open it again.';

  @override
  String get noAnswerVpn => 'VPN is off on both.';

  @override
  String get scanHow =>
      'Point the camera at the code on the other device\'s screen.';

  @override
  String get notOurCode => 'That isn\'t a Zero-Link code.';

  @override
  String get enterInstead => 'Enter the six digits instead';

  @override
  String get scanInstead => 'Scan with the camera';

  @override
  String get pairing => 'Pairing…';

  @override
  String get pairFailed => 'Couldn\'t pair';

  @override
  String get cameraDenied => 'Camera access is off';

  @override
  String get cameraDeniedBody =>
      'Allow the camera for Zero-Link in this device\'s settings, or enter the six digits.';

  @override
  String get cameraUnavailable => 'No camera available';

  @override
  String get cameraUnavailableBody => 'Enter the six digits instead.';

  @override
  String get firewallBlocked =>
      'Windows Firewall may block other devices from reaching this PC.';

  @override
  String get firewallWhat =>
      'Allow opens the firewall for this app only, on your local network only.';

  @override
  String get firewallAllow => 'Allow';

  @override
  String get firewallAsking => 'Waiting for Windows…';

  @override
  String get firewallAllowed =>
      'Windows Firewall now allows Zero-Link. Other devices can reach this PC.';

  @override
  String get firewallRefused =>
      'Nothing was changed, so the firewall may still block this PC. Windows needs an administrator to approve it.';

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

  @override
  String get devices => 'Devices';

  @override
  String get hosts => 'Hosts';

  @override
  String get files => 'Files';

  @override
  String get forwarding => 'Port forwarding';

  @override
  String get snippets => 'Snippets';

  @override
  String get keychain => 'Keychain';

  @override
  String get settings => 'Settings';

  @override
  String get more => 'More';

  @override
  String get search => 'Search';

  @override
  String get paletteHint => 'Search devices, settings and actions';

  @override
  String get paletteHintSsh => 'Search, or type user@host to connect';

  @override
  String get nothingFound => 'Nothing found';

  @override
  String get goTo => 'Go to';

  @override
  String connectTo(String target) {
    return 'Connect to $target';
  }

  @override
  String closeSession(String name) {
    return 'Close $name';
  }

  @override
  String get notConnected => 'Not connected';

  @override
  String get connectFailed => 'Couldn\'t connect';

  @override
  String get hostSearch => 'Find a host or type user@host';

  @override
  String get hostPressEnter => 'Press Enter to connect.';

  @override
  String get newHost => 'New host';

  @override
  String get groups => 'Groups';

  @override
  String hostCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hosts',
      one: '1 host',
    );
    return '$_temp0';
  }

  @override
  String sessionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sessions',
      one: '1 session',
    );
    return '$_temp0';
  }

  @override
  String get hostsEmpty =>
      'No hosts yet. A host is any server you reach over SSH. Save it once, then open it with one tap.';

  @override
  String get filesEmpty =>
      'Open a host to browse its files and copy them to and from this device.';

  @override
  String get forwardingEmpty =>
      'No forwards yet. A forward makes a port on one machine reachable from the other, through SSH.';

  @override
  String get snippetsEmpty =>
      'No snippets yet. Save a command you use often, then run it on any host.';

  @override
  String get keychainEmpty =>
      'No keys yet. Keys and passwords you save here are encrypted and never shown again.';

  @override
  String get language => 'Language';

  @override
  String get appearance => 'Appearance';

  @override
  String get likeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String permissionsTitle(String name) {
    return 'What $name may do here';
  }

  @override
  String get permissionsHow =>
      'Turn on only what you need. Turning one off stops it at once.';

  @override
  String get permissionNotSaved =>
      'This works now, but couldn\'t be saved. It will be back as it was after a restart.';

  @override
  String get viewTitle => 'See this screen';

  @override
  String get viewWhat =>
      'Everything on it, including messages and passwords that appear.';

  @override
  String get controlTitle => 'Control this device';

  @override
  String get controlWhat =>
      'Move the mouse and type, as if sitting in front of it.';

  @override
  String get terminalTitle => 'Open a terminal';

  @override
  String get terminalWhat =>
      'Run any command with your account, without asking you.';

  @override
  String get filesTitle => 'Use files';

  @override
  String get filesWhat => 'Read, change and delete any file your account can.';

  @override
  String get forwardTitle => 'Reach the network from here';

  @override
  String get forwardWhat =>
      'Connect to services on this device and on networks it can reach.';

  @override
  String allowsYou(String name, String what) {
    return '$name lets this device: $what';
  }

  @override
  String allowsNothing(String name) {
    return '$name has not turned on anything for this device yet.';
  }

  @override
  String get mayView => 'see its screen';

  @override
  String get mayControl => 'control it';

  @override
  String get mayTerminal => 'open a terminal';

  @override
  String get mayFiles => 'use its files';

  @override
  String get mayForward => 'reach its network';
}
