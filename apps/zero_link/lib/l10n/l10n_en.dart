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
  String get startFailed => 'Zero Link couldn\'t start';

  @override
  String get tryAgain => 'Try again';

  @override
  String get close => 'Close';

  @override
  String get cancel => 'Cancel';

  @override
  String get thisDevice => 'This device';

  @override
  String get renameDevice => 'Name this device';

  @override
  String get renameDeviceHow =>
      'Your other devices see this name. Leave it empty to use the system\'s.';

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
      'Looking for devices with Zero Link open on this network…';

  @override
  String get searchNone =>
      'Other devices with Zero Link open on this network show up here.';

  @override
  String get searchFailed =>
      'Couldn\'t search this network. You can still pair with a code.';

  @override
  String get pair => 'Pair';

  @override
  String pairLink(String name) {
    return 'Pair with $name?';
  }

  @override
  String get pairLinkOnly =>
      'Only go on if you just scanned the code on that device yourself.';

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
      'Keep Zero Link on screen here. Other devices can reach this one only while it is open.';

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
      'The two devices run versions that can\'t work together. Update Zero Link on both.';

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
      'This device doesn\'t know the other one\'s address. Open Zero Link there so it can be found, or pair again.';

  @override
  String get notOpen =>
      'Zero Link is not open on the other device. Open it there, then try again.';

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
      'Couldn\'t read or save Zero Link\'s data on this device.';

  @override
  String linkFailed(String reason) {
    return 'Something went wrong: $reason';
  }

  @override
  String get noAnswer => 'No answer from the other device. Check these:';

  @override
  String get noAnswerOpen =>
      'Zero Link is open there, and on screen if it is a phone or tablet.';

  @override
  String get noAnswerFirewall =>
      'If it runs Windows, its firewall allows Zero Link. If not, the app there shows an Allow button.';

  @override
  String get noAnswerWifi => 'Both are on the same network, not a guest Wi-Fi.';

  @override
  String get localNetworkSetting =>
      'In Settings, Privacy & Security, Local Network, Zero Link is turned on.';

  @override
  String get notStarted =>
      'Zero Link is not running properly. Close it and open it again.';

  @override
  String get noAnswerVpn => 'VPN is off on both.';

  @override
  String get noAnswerOutside =>
      'The other device does not answer over the internet. It may be off, or the address of its home has changed. Then link once more at home, or use a VPN such as Tailscale or WireGuard.';

  @override
  String get wayCable => 'USB cable';

  @override
  String get wayNetwork => 'Wi-Fi / LAN';

  @override
  String get wayInternet => 'Internet';

  @override
  String get cableGuide => 'Guide, also for an iPad without mobile data';

  @override
  String get cableHow =>
      'Links a computer and a phone or tablet by cable, faster and steadier than Wi-Fi.\n\n1. Plug in the cable and unlock the phone.\n2. Android: look for “USB tethering” in its settings and turn it on.\niPhone and iPad: turn on Personal Hotspot and tap Trust for this computer. Windows needs the Apple Devices app or iTunes.\n3. Open Zero Link on both and connect. If they are linked over Wi-Fi, disconnect first.\n\nThe computer may use the phone\'s internet meanwhile. To avoid the cost, keep Android on Wi-Fi or turn its mobile data off.';

  @override
  String get outsideTitle => 'Links from outside';

  @override
  String get outsideHow =>
      'Lets paired devices link to this one over the internet while Zero Link is open. It asks the router to open one port, and closes it afterwards. After turning this on, link once at home, so that the other device knows the way back.';

  @override
  String get outsideLooking => 'Asking the router…';

  @override
  String get outsideOpen =>
      'Ready. If the address of this home changes, link once more at home.';

  @override
  String get outsideOnlyIpv6 =>
      'Works only from places with IPv6, and if the router lets it in. If it does not, use a VPN such as Tailscale or WireGuard.';

  @override
  String get outsideShared =>
      'Direct links from outside cannot work: this connection has no address of its own on the internet (CGNAT, or a second router). Use a VPN such as Tailscale or WireGuard on both devices, then link once at home.';

  @override
  String get outsideClosed =>
      'The router opens no port. Try turning on UPnP in its settings, or use a VPN such as Tailscale or WireGuard on both devices, then link once at home.';

  @override
  String get outsideFirewall =>
      'Windows Firewall still keeps devices from outside away.';

  @override
  String get outsideFirewallLeft =>
      'Windows Firewall still lets devices from outside in.';

  @override
  String get outsideFirewallFix => 'Change it in Windows';

  @override
  String get checkOutsideWhat =>
      'Paired devices link to this one from other networks.';

  @override
  String get scanHow =>
      'Point the camera at the code on the other device\'s screen.';

  @override
  String get notOurCode => 'That isn\'t a Zero Link code.';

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
      'Allow the camera for Zero Link in this device\'s settings, or enter the six digits.';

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
      'Windows Firewall now allows Zero Link. Other devices can reach this PC.';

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
  String get updateNow => 'Update now';

  @override
  String updateDownloading(int percent) {
    return 'Downloading $percent%';
  }

  @override
  String get updateInstallFailed =>
      'The update couldn\'t be installed. You can download it from the release page.';

  @override
  String get updateDeclined =>
      'Setup did not start. Windows needs your permission to install the update.';

  @override
  String updateAvailable(String version) {
    return 'Zero Link $version is available';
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
  String get hosts => 'Servers';

  @override
  String get files => 'Files';

  @override
  String get forwarding => 'Port forwarding';

  @override
  String get snippets => 'Saved commands';

  @override
  String get keychain => 'Keys';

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
  String get hostSearch => 'Find a server or type user@host';

  @override
  String get hostPressEnter => 'Press Enter to connect.';

  @override
  String get newHost => 'New server';

  @override
  String get groups => 'Groups';

  @override
  String hostCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count servers',
      one: '1 server',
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
      'No servers yet. Save one, and the next time a tap opens it.';

  @override
  String get filesEmpty =>
      'Browse and copy files on a server or a linked device.';

  @override
  String get forwardingEmpty =>
      'Reach a database, a web page or anything else behind a server as if it ran on this device.';

  @override
  String get snippetsEmpty =>
      'Save a command you use often, then send it to any open terminal.';

  @override
  String get keychainEmpty =>
      'No keys yet. Keys and passwords you save here are encrypted and never shown again.';

  @override
  String get language => 'Language';

  @override
  String get checkDevice => 'Check this device';

  @override
  String get checkDeviceHow =>
      'What the features need from this device\'s system, and whether it is there.';

  @override
  String get checkNow => 'Check now';

  @override
  String get checkLooking => 'Checking…';

  @override
  String get checkReady => 'Ready';

  @override
  String get checkMissing => 'Not ready';

  @override
  String get checkUnknown => 'The system does not say';

  @override
  String get checkPage => 'Open official page';

  @override
  String get checkSystemBrings =>
      'It has to fit your system, so it comes from there, where its name can differ. Still not ready? Sign in to this PC again.';

  @override
  String get checkOpen => 'Open settings';

  @override
  String get checkInstall => 'Install';

  @override
  String checkFailed(String error) {
    return 'That did not work: $error';
  }

  @override
  String checkNeeds(String names) {
    return 'Needs: $names';
  }

  @override
  String get checkFirewall => 'Firewall';

  @override
  String get checkFirewallWhat =>
      'Lets your other devices on this network reach this PC.';

  @override
  String get checkExtraWhat =>
      'The driver that gives this PC more displays. Only needed when you want one.';

  @override
  String get checkScreen => 'Share this screen';

  @override
  String get checkScreenWhat =>
      'The screen sharing of your desktop (its portal) and PipeWire, which bring the picture.';

  @override
  String get checkScreenWayland =>
      'Works on a Wayland desktop only, and this is another one.';

  @override
  String get checkControl => 'Be controlled';

  @override
  String get checkInputWhat =>
      'Access to uinput, the virtual keyboard and mouse that devices you allow use here.';

  @override
  String get checkServiceWhat =>
      'The accessibility service of Zero Link, which taps and types for devices you allow.';

  @override
  String get checkCodecs => 'Video codecs';

  @override
  String get checkCodecsWhat =>
      'The H.264 plugins of GStreamer, to see other screens and to share this one.';

  @override
  String get checkSecrets => 'Keyring';

  @override
  String get checkSecretsWhat =>
      'A program such as GNOME Keyring or KWallet, which keeps SSH passwords and keys safe.';

  @override
  String get checkNotices => 'Notifications';

  @override
  String get checkNoticesWhat =>
      'Say that links go on in the background, and that files wait for your answer.';

  @override
  String get checkBattery => 'Keep running in the background';

  @override
  String get checkBatteryWhat =>
      'Optional: so that Android does not end the links once Zero Link has been in the background for long.';

  @override
  String get checkBatteryHow =>
      'On the page that opens, tap “Battery” and choose “Unrestricted”. If your phone has a list for auto-start or for sleeping apps, allow Zero Link there, too. It uses a little more battery.';

  @override
  String get checkCamera => 'Camera';

  @override
  String get checkCameraWhat =>
      'Scans the code to pair, and is the camera of a computer that you allow.';

  @override
  String get checkSound => 'Sound of this device';

  @override
  String get checkSoundWhat =>
      'For devices that view this screen. Android calls it the microphone, which is on only for a computer that you allow to use it.';

  @override
  String get checkLocal => 'Local network';

  @override
  String get checkLocalWhat => 'Finds and reaches your other devices.';

  @override
  String get appearance => 'Appearance';

  @override
  String get likeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeBlack => 'Black';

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
      'Everything on it, even messages and passwords, and its sound.';

  @override
  String get controlTitle => 'Control this device';

  @override
  String get controlWhat =>
      'Move the mouse and type, as if sitting in front of it.';

  @override
  String get viewWhatPhone =>
      'Everything on it, including messages and passwords that appear, and what apps play (Android 10 and later). Android asks you when someone starts to look, and only while Zero Link is open here. It also asks to record audio: that is for this sound, the microphone stays off.';

  @override
  String get controlWhatPhone => 'Tap, swipe and type, as if holding it.';

  @override
  String get controlSetupTitle => 'One more step: Android has to allow it';

  @override
  String get controlSetupWhat =>
      'Android calls this an accessibility service. It is a broad permission: an app that has it can read the screen, tap and type anywhere. Zero Link uses it only for the taps, swipes and text of devices you allow to control this one, and reads only the text field it types into. Without it, they can still see the screen but not touch it.\n\nIn the settings, choose Zero Link (it may be under “Downloaded apps”) and turn it on.';

  @override
  String get controlSetupOpen => 'Open Android\'s settings';

  @override
  String get controlRestricted =>
      'Does Android say “Restricted setting”? It does that with apps from outside the Play Store. Open App info, tap ⋮ in the corner, choose “Allow restricted settings”, then turn Zero Link on again.';

  @override
  String get openAppInfo => 'Open App info';

  @override
  String get stayConnected => 'Stay connected in the background';

  @override
  String get stayConnectedHow =>
      'Links go on when you leave the app or turn off the screen, and a silent notification says so. This uses some battery. Swiping the app away ends them.';

  @override
  String get inTray => 'Stays open in the tray';

  @override
  String get inTrayHow =>
      'Closing the window leaves Zero Link running next to the clock, so links stay up. To end it, choose “Quit” from the menu of its icon there.';

  @override
  String get quit => 'Quit';

  @override
  String get linksChannel => 'Links';

  @override
  String linkedTo(String names) {
    return 'Linked to $names';
  }

  @override
  String get linkedToHow => 'The link goes on in the background.';

  @override
  String seenBy(String name) {
    return '$name sees this screen';
  }

  @override
  String controlledBy(String name) {
    return '$name sees this screen and may control it';
  }

  @override
  String lookingFor(String names) {
    return 'Looking for $names';
  }

  @override
  String get lookingForHow =>
      'The link was lost. Zero Link keeps trying for 5 minutes.';

  @override
  String get stopSharing => 'Stop sharing';

  @override
  String get terminalTitle => 'Open a terminal';

  @override
  String get terminalWhat =>
      'Run any command and open any program with your account, without asking you.';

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

  @override
  String get back => 'Back';

  @override
  String get copy => 'Copy';

  @override
  String get paste => 'Paste';

  @override
  String get done => 'Done';

  @override
  String get next => 'Continue';

  @override
  String get save => 'Save';

  @override
  String get saveAndConnect => 'Save and connect';

  @override
  String get saveFailed =>
      'Couldn\'t save this on the device. Nothing was changed.';

  @override
  String get delete => 'Delete';

  @override
  String get remove => 'Remove';

  @override
  String get moveUp => 'Move up';

  @override
  String get none => 'None';

  @override
  String get name => 'Name';

  @override
  String get nameOptional => 'Name (optional)';

  @override
  String get nameMissing => 'Type a name';

  @override
  String get newGroup => 'New group';

  @override
  String get editHost => 'Edit server';

  @override
  String get editGroup => 'Edit group';

  @override
  String edit(String name) {
    return 'Edit $name';
  }

  @override
  String get group => 'Group';

  @override
  String get groupHow =>
      'Set something here once, and every server in the group uses it unless it has its own.';

  @override
  String get hostAddress => 'Address';

  @override
  String hostAddressNext(String number) {
    return 'Address $number';
  }

  @override
  String get hostAddressHint =>
      'A name or IP address. Add :port if it is not 22.';

  @override
  String get hostAddressInvalid =>
      'Type an address like server.example.com or 10.0.0.5:2222';

  @override
  String get addAddress => 'Add another address to try';

  @override
  String get userName => 'User name';

  @override
  String get password => 'Password';

  @override
  String get passwordSaved => 'Saved. Type to replace it.';

  @override
  String get passwordGoes => 'Will be removed when you save.';

  @override
  String get passwordRemove => 'Remove the saved password';

  @override
  String get passwordHidden => 'saved';

  @override
  String get passwordAsked => 'Leave empty to be asked when connecting.';

  @override
  String inheritedFrom(String group, String value) {
    return 'From $group: $value';
  }

  @override
  String get key => 'Key';

  @override
  String get tags => 'Tags';

  @override
  String get tagsHow => 'Separate them with commas';

  @override
  String get moreSettings => 'More settings';

  @override
  String get jump => 'Go through another server';

  @override
  String get jumpHow => 'For servers you can only reach from another one.';

  @override
  String get jumpNext => 'And then through';

  @override
  String jumpStep(String number, String name) {
    return '$number. $name';
  }

  @override
  String get proxy => 'Proxy';

  @override
  String get proxyAddress => 'Proxy address (host:port)';

  @override
  String get startup => 'Run after connecting';

  @override
  String get startupHow => 'For example: cd /srv/app';

  @override
  String get keeper => 'Keep programs running';

  @override
  String get keeperHow =>
      'If the connection drops, tmux or screen on the server keeps your programs alive. Zero Link uses them only if they are already there.';

  @override
  String get keeperAuto => 'Whichever is there';

  @override
  String deleteTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String get deleteHostBody =>
      'Its saved password goes too. Nothing changes on the server.';

  @override
  String get deleteGroupBody =>
      'The servers in it stay and move one level up. They lose what this group set for them.';

  @override
  String get sessions => 'Sessions';

  @override
  String get newSession => 'New session';

  @override
  String get split => 'Split the view';

  @override
  String splitNew(String name) {
    return 'New session on $name';
  }

  @override
  String get needsYou => 'Waiting for you';

  @override
  String get reconnect => 'Reconnect';

  @override
  String get reconnecting => 'Reconnecting';

  @override
  String get tryNow => 'Try now';

  @override
  String sshConnecting(String address) {
    return 'Connecting to $address…';
  }

  @override
  String sshConnectingVia(String address, String hosts) {
    return 'Connecting to $address through $hosts…';
  }

  @override
  String sshReconnectingNow(int count) {
    return 'Reconnecting, try $count…';
  }

  @override
  String sshReconnectingIn(int count, int seconds) {
    return 'Reconnecting, try $count, in $seconds s';
  }

  @override
  String get sshEnded => 'Session ended';

  @override
  String sshEndedCode(String code) {
    return 'Session ended with code $code';
  }

  @override
  String get sshAsks => 'The server asks';

  @override
  String get sshWrong =>
      'The server did not accept that password or answer. Try again.';

  @override
  String get sshNoAddress =>
      'No address was found for this name. Check the spelling and your network.';

  @override
  String get sshNoAnswer =>
      'The server does not answer. It may be off, or a firewall may be in the way.';

  @override
  String get sshNotListening =>
      'That machine answers, but nothing listens for SSH at this port.';

  @override
  String get sshCannotConnect => 'Couldn\'t connect to the server.';

  @override
  String get sshLoginRefused =>
      'The server refused the login. Check the user name and the password or key.';

  @override
  String get sshClosed => 'The server closed the connection.';

  @override
  String get sshBadKey => 'This file isn\'t a private key Zero Link can read.';

  @override
  String get sshKeyLocked => 'This key needs its passphrase.';

  @override
  String get sshBadPassphrase => 'The passphrase of this key is wrong.';

  @override
  String trustNew(String address) {
    return 'First connection to $address';
  }

  @override
  String get trustNewWhy =>
      'Compare this fingerprint with the one from whoever runs the server. If they match, you are talking to the right machine.';

  @override
  String get trustKey => 'Fingerprint';

  @override
  String get trustAccept => 'Trust and connect';

  @override
  String trustChanged(String address) {
    return 'The key of $address has changed';
  }

  @override
  String get trustChangedWhy =>
      'This happens when a server is reinstalled. It also happens when someone is in between, reading what you type. Ask whoever runs the server before you go on.';

  @override
  String get trustBefore => 'Known until now';

  @override
  String get trustNow => 'Shown now';

  @override
  String get trustRefuse => 'Don\'t connect';

  @override
  String get trustReplace => 'Replace the key and connect';

  @override
  String get resumedPartial =>
      'Reconnected. Programs kept running, but some output in between is missing.';

  @override
  String resumedIn(String keeper) {
    return 'Reconnected. $keeper kept your programs running.';
  }

  @override
  String get resumedNone =>
      'Reconnected with a new shell. Programs that were running have ended.';

  @override
  String get pasteTitle => 'Paste this?';

  @override
  String pasteLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Paste $count lines?',
    );
    return '$_temp0';
  }

  @override
  String get pasteBody =>
      'Every line may run as a command the moment it is pasted.';

  @override
  String get pasteHidden =>
      'It has hidden control characters, marked below. They will be left out.';

  @override
  String get selectAllText => 'Select all';

  @override
  String get selectText => 'Select text';

  @override
  String get selectHow => 'Drag over the text to select it';

  @override
  String get textSize => 'Text size';

  @override
  String get smaller => 'Smaller';

  @override
  String get larger => 'Larger';

  @override
  String get gestures => 'Gestures';

  @override
  String get gestureArrows => 'Hold, then drag: arrow keys';

  @override
  String get gestureTab => 'Double tap: Tab';

  @override
  String get gestureHold => 'Hold and let go: select, copy, paste';

  @override
  String get gesturePinch => 'Pinch: text size';

  @override
  String get keyLeft => 'Left arrow';

  @override
  String get keyRight => 'Right arrow';

  @override
  String get keyUp => 'Up arrow';

  @override
  String get keyDown => 'Down arrow';

  @override
  String get keyLocked => 'locked';

  @override
  String get sshNotAllowed =>
      'The other device does not allow this. Its owner can turn it on for this device.';

  @override
  String get sshProxyRefused =>
      'The proxy could not reach the server. Check the proxy and the address.';

  @override
  String get sshWrongSettings =>
      'These settings do not work together. Edit the server and check them.';

  @override
  String get discardTitle => 'Discard your changes?';

  @override
  String get discard => 'Discard';

  @override
  String get keepEditing => 'Keep editing';

  @override
  String get viewScreen => 'View screen';

  @override
  String viewScreenOf(String name) {
    return 'View the screen of $name';
  }

  @override
  String screenOf(String name) {
    return 'Screen of $name';
  }

  @override
  String screenOpening(String name) {
    return 'Opening the screen of $name…';
  }

  @override
  String screenLost(String name) {
    return 'The link to $name is gone';
  }

  @override
  String get screenRelinking =>
      'It reconnects by itself as soon as both devices reach each other.';

  @override
  String screenNotAllowed(String name) {
    return '$name does not let this device see its screen';
  }

  @override
  String screenAllowHow(String name, String setting) {
    return 'To see its screen here, open Zero Link on $name, choose this device and turn on “$setting”.';
  }

  @override
  String screenBusy(String name) {
    return 'Another device is viewing $name';
  }

  @override
  String get screenBusyHow =>
      'One device at a time can see a display. Close it on that device, or add an extra display in Settings there if it is a PC. Then try again.';

  @override
  String screenUnsupported(String name) {
    return '$name cannot show its screen to other devices yet.';
  }

  @override
  String screenNotInFront(String name) {
    return '$name has to ask its owner first';
  }

  @override
  String screenNotInFrontHow(String name) {
    return 'Its system only asks while Zero Link is open there. Open it on $name, then try again.';
  }

  @override
  String screenStopped(String name) {
    return '$name stopped showing its screen';
  }

  @override
  String screenFailed(String name) {
    return 'The screen of $name could not be shown';
  }

  @override
  String inputBlockedLinux(String name) {
    return '$name does not take taps and keys, because Zero Link may not control its mouse and keyboard. The Arch package allows it once that PC has restarted.';
  }

  @override
  String inputBlockedAndroid(String name, String setting) {
    return '$name only shows its screen. To control it, open Zero Link there, choose this device and follow the step below “$setting”.';
  }

  @override
  String androidBack(String name) {
    return 'Back on $name';
  }

  @override
  String androidHome(String name) {
    return 'Home on $name';
  }

  @override
  String androidRecents(String name) {
    return 'Recent apps on $name';
  }

  @override
  String inputBlocked(String setting, String name) {
    return '$name does not take taps and keys for what is in front there now. That happens with the lock screen, and with programs that run as administrator. The settings of Zero Link there can allow it: “$setting”.';
  }

  @override
  String get viewOnly => 'View only';

  @override
  String viewOnlyHow(String name, String setting) {
    return 'To use mouse and keyboard from here, open Zero Link on $name, choose this device and turn on “$setting”.';
  }

  @override
  String get keyboard => 'Keyboard';

  @override
  String get modeMouse => 'Mouse';

  @override
  String get modeTouch => 'Touch';

  @override
  String get modeController => 'Controller';

  @override
  String get modeLook => 'View only';

  @override
  String modeNow(String mode) {
    return '$mode mode';
  }

  @override
  String get fullScreen => 'Full screen';

  @override
  String get leaveFullScreen => 'Leave full screen';

  @override
  String get sendSystemKeys => 'Send Alt+Tab and the Windows key too';

  @override
  String get keepSystemKeys => 'Keep Alt+Tab and the Windows key here';

  @override
  String get mouseAndKeys => 'Mouse and keyboard';

  @override
  String get screenGesturesMouse =>
      'The mouse and its wheel work there while the pointer is on the picture\nThe keyboard goes there after a click on the picture\nPinch on a touchpad, or Ctrl+Alt+Shift with the wheel, +, - or 0: zoom the picture, only here\nCtrl+Alt+Shift+Q: get the keyboard back, also from full screen';

  @override
  String keysGoThere(String name) {
    return 'Keys go to $name. Ctrl+Alt+Shift+Q brings them back.';
  }

  @override
  String get turnSoundOff => 'Turn sound off';

  @override
  String get turnSoundOn => 'Turn sound on';

  @override
  String get chooseDisplay => 'Choose a display';

  @override
  String get showSpeed => 'Show speed';

  @override
  String statsWorst(String millis) {
    return 'round trip up to $millis ms';
  }

  @override
  String statsSound(String percent) {
    return 'sound lost $percent%';
  }

  @override
  String statsLine(
    String fps,
    String megabits,
    String network,
    String decoding,
  ) {
    return '$fps pictures/s · $megabits Mbit/s · network $network ms · decoding $decoding ms';
  }

  @override
  String get screenGesturesTouchpad =>
      'Slide: move the pointer\nTap: click\nTap with two fingers: right click\nHold, then slide: drag\nSlide with two fingers: scroll\nPinch: zoom';

  @override
  String get screenGesturesTouch =>
      'Tap: click there\nTap with two fingers: right click\nHold, then slide: drag\nSlide: move the zoomed picture\nSlide with two fingers: scroll\nPinch: zoom';

  @override
  String get screenGesturesAndroid =>
      'Tap: tap there\nTap with two fingers: Back\nHold: long press\nHold, then slide: drag\nSlide with two fingers: scroll\nSlide: move the zoomed picture\nPinch: zoom';

  @override
  String get screenGesturesView =>
      'Pinch: zoom\nSlide: move the zoomed picture';

  @override
  String get screenGesturesKeys =>
      'Tap Ctrl, Alt or Shift once: hold it for the next key\nTap it twice: hold it until you tap it again\nTap Win twice: open the Start menu';

  @override
  String closeTitle(String name) {
    return 'Close $name?';
  }

  @override
  String closeManyTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Close $count sessions?',
    );
    return '$_temp0';
  }

  @override
  String get closeBody => 'Programs still running there will end.';

  @override
  String get unsteady =>
      'The server has not answered for a while. Still waiting…';

  @override
  String get keeperNone => 'Do not use them';

  @override
  String get keyThisDevice => 'This device\'s own key';

  @override
  String get keepSession => 'Keep open';

  @override
  String get sshCannotListen => 'This device couldn\'t open a port for it.';

  @override
  String get fileNotFound => 'This file or folder is not there any more.';

  @override
  String get fileDenied => 'You are not allowed to open or change this.';

  @override
  String get fileExists => 'Something with this name is already there.';

  @override
  String get fileBadName => 'This device can\'t use that name.';

  @override
  String get fileChanged =>
      'The file changed while it was copied. Try again to copy it from the start.';

  @override
  String get filesOther =>
      'The other side couldn\'t do this. Its disk may be full.';

  @override
  String get filesHere =>
      'This device couldn\'t read or write the file. The disk may be full.';

  @override
  String get upload => 'Upload';

  @override
  String get download => 'Download';

  @override
  String get transfers => 'Transfers';

  @override
  String get transfersDone => 'All transfers are done';

  @override
  String get transfersAsk => 'A transfer needs you';

  @override
  String transfersLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count transfers left',
      one: '1 transfer left',
    );
    return '$_temp0';
  }

  @override
  String get filesWhere => 'Open files on';

  @override
  String get linkedDevice => 'Linked device';

  @override
  String get newFolder => 'New folder';

  @override
  String get refresh => 'Refresh';

  @override
  String get folder => 'Folder';

  @override
  String get folderUp => 'Folder above';

  @override
  String get goToFolder => 'Go to a folder';

  @override
  String get clearSelection => 'Clear selection';

  @override
  String selectedCount(int count) {
    return '$count selected';
  }

  @override
  String get rename => 'Rename';

  @override
  String get folderEmpty => 'This folder is empty.';

  @override
  String folderEmptyIos(String folders) {
    return 'Files that other devices send are kept here. Once there is one, the Files app shows them too: On My iPad (or iPhone), then Zero Link. The button “$folders” opens other folders.';
  }

  @override
  String folderEmptyAndroid(String upload) {
    return 'Android shows an app only the files that this app saved itself. To send others, choose them with “$upload” beside the name of the server.';
  }

  @override
  String get foldersOther => 'Other folders';

  @override
  String get folderAdd => 'Open another folder…';

  @override
  String folderForget(String name) {
    return 'Take “$name” off this list';
  }

  @override
  String get fileNotHere =>
      'This is only in the cloud and could not be fetched. Check the internet, or open it in the Files app first.';

  @override
  String get hideHidden => 'Hide hidden files';

  @override
  String showHidden(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show $count hidden files',
      one: 'Show 1 hidden file',
    );
    return '$_temp0';
  }

  @override
  String get fileLink => 'Link';

  @override
  String deleteCount(int count) {
    return 'Delete $count items?';
  }

  @override
  String deleteFiles(String name) {
    return 'They are removed from $name. This can\'t be undone.';
  }

  @override
  String deleteFolders(String name) {
    return 'Folders go with everything in them. This is on $name and can\'t be undone.';
  }

  @override
  String get nameInvalid => 'Type a name without /';

  @override
  String get ok => 'OK';

  @override
  String get open => 'Open';

  @override
  String get show => 'Show';

  @override
  String get replace => 'Replace';

  @override
  String get clearDone => 'Clear finished';

  @override
  String cancelCopy(String name) {
    return 'Cancel $name';
  }

  @override
  String removeFromList(String name) {
    return 'Remove $name from the list';
  }

  @override
  String pauseCopy(String name) {
    return 'Pause $name';
  }

  @override
  String resumeCopy(String name) {
    return 'Continue $name';
  }

  @override
  String bytesOf(String done, String total) {
    return '$done of $total';
  }

  @override
  String get copyWaiting => 'Waiting for its turn';

  @override
  String get copyStarting => 'Starting…';

  @override
  String copyPaused(String progress) {
    return 'Paused at $progress';
  }

  @override
  String get copyExists =>
      'Files with this name are already there. Replace them?';

  @override
  String get copyLeftover =>
      'Stopped, but the unfinished part couldn\'t be removed.';

  @override
  String copyDone(String size) {
    return 'Done, $size';
  }

  @override
  String copySkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Done, but $count items were left out',
      one: 'Done, but 1 item was left out',
    );
    return '$_temp0';
  }

  @override
  String get skippedTitle => 'Left out';

  @override
  String get skippedWhy =>
      'Links, special files, and names this device can\'t use are not copied.';

  @override
  String get openTerminal => 'Open a terminal';

  @override
  String get openFiles => 'Open files';

  @override
  String get forwardingNoHost =>
      'Reach a database, a web page or anything else behind a server as if it ran on this device. Add a server first.';

  @override
  String get newForward => 'New forward';

  @override
  String get editForward => 'Edit forward';

  @override
  String get forwards => 'Forwards';

  @override
  String forwardLocal(String to, String place) {
    return '$to on $place';
  }

  @override
  String forwardDynamic(String place) {
    return 'Proxy through $place';
  }

  @override
  String forwardRemote(String to, String place) {
    return '$to here, for $place';
  }

  @override
  String get forwardGone => 'a missing server';

  @override
  String get forwardNotNow => 'Its server or device is not available now';

  @override
  String get off => 'Off';

  @override
  String forwardOpen(String address) {
    return 'Open at $address';
  }

  @override
  String forwardOpenThere(String place, String address) {
    return 'Open on $place at $address';
  }

  @override
  String get copyAddress => 'Copy the address';

  @override
  String get forwardKind => 'What to do';

  @override
  String get forwardLocalKind => 'Reach something behind a server';

  @override
  String get forwardLocalHow =>
      'Opens a port on this device that leads to one address there.';

  @override
  String get forwardDynamicKind => 'Browse through a server';

  @override
  String get forwardDynamicHow =>
      'Opens a SOCKS5 proxy on this device. Set it in a browser, and its pages load from there.';

  @override
  String get forwardRemoteKind => 'Let a server reach something here';

  @override
  String get forwardRemoteHow =>
      'Opens a port on the server that leads to one address here. Programs on that server can use it.';

  @override
  String get forwardThrough => 'Through';

  @override
  String get forwardThroughMissing => 'Choose a server';

  @override
  String get choose => 'Choose…';

  @override
  String get forwardTo => 'Leads to';

  @override
  String get forwardToThere =>
      'As seen from the server, for example localhost:5432';

  @override
  String get forwardToHere =>
      'As seen from this device, for example localhost:3000';

  @override
  String get forwardToInvalid =>
      'Type an address with its port, like localhost:5432';

  @override
  String get forwardDeviceOnly =>
      'A linked device only leads to itself. Use localhost and a port.';

  @override
  String get portHere => 'Port on this device (optional)';

  @override
  String get portHereHow => 'If it is in use, another one is opened and shown.';

  @override
  String get portThere => 'Port on the server (optional)';

  @override
  String get portThereHow => 'Leave it empty and the server picks a free one.';

  @override
  String get portInvalid => 'Type a number from 1 to 65535';

  @override
  String get deleteForwardTitle => 'Delete this forward?';

  @override
  String get deleteForwardBody => 'If it is on, it stops now.';

  @override
  String get hideTransfers => 'Hide transfers';

  @override
  String get copied => 'Copied';

  @override
  String get snippetsHow =>
      'Open them in a terminal with the saved commands button.';

  @override
  String get newSnippet => 'New command';

  @override
  String get editSnippet => 'Edit command';

  @override
  String snippetTo(String name) {
    return 'Send to $name';
  }

  @override
  String get snippetText => 'Command';

  @override
  String get snippetMissing => 'Type a command';

  @override
  String get snippetRun => 'Run it right away';

  @override
  String get snippetRunHow => 'Off: it is typed, and you press Enter.';

  @override
  String get deleteSnippetBody => 'This can\'t be undone.';

  @override
  String get keychainHow =>
      'Private keys are encrypted on this device and never shown. Servers only need the public key.';

  @override
  String get keys => 'Keys';

  @override
  String get newKey => 'New key';

  @override
  String get newKeyHow => 'Makes an Ed25519 key.';

  @override
  String get importKey => 'Import a key';

  @override
  String get importKeyHow =>
      'Choose the private key file, or paste its text. The file itself is left as it is.';

  @override
  String get privateKey => 'Private key';

  @override
  String get privateKeyPaste => 'Private key text';

  @override
  String get keyMissing => 'Choose a file or paste the key';

  @override
  String get passphrase => 'Passphrase';

  @override
  String get passphraseHow =>
      'Only if the key has one. It is used once and not kept.';

  @override
  String get import => 'Import';

  @override
  String get create => 'Create';

  @override
  String get chooseFile => 'Choose a file';

  @override
  String get chooseOtherFile => 'Choose another file';

  @override
  String get copyPublicKey => 'Copy the public key';

  @override
  String get publicKey => 'Public key';

  @override
  String get publicKeyHow =>
      'To log in with it, add this line to ~/.ssh/authorized_keys on the server.';

  @override
  String get fingerprint => 'Fingerprint';

  @override
  String get keyThisDeviceBroken => 'This device\'s own key could not be read.';

  @override
  String keyUsedBy(String names) {
    return 'Used by $names';
  }

  @override
  String get deleteKeyBody =>
      'This key can\'t be brought back. What used it is left without a chosen key.';

  @override
  String get knownHosts => 'Trusted servers';

  @override
  String get knownHostsHow =>
      'Servers you trusted, by the fingerprint of their key.';

  @override
  String get knownHostsEmpty =>
      'No server is trusted yet. You are asked on the first connection.';

  @override
  String get knownHostsOpen => 'Show trusted servers';

  @override
  String forgetHostTitle(String name) {
    return 'Forget $name?';
  }

  @override
  String get forgetHostBody =>
      'The next connection asks whether to trust its key again.';

  @override
  String get importHosts => 'Import from SSH';

  @override
  String get importHostsHow =>
      'Choose an SSH config file, usually ~/.ssh/config. You see what is in it before anything is saved.';

  @override
  String importNone(String path) {
    return 'No servers in $path.';
  }

  @override
  String importFound(int count, String path) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count servers in $path',
      one: '1 server in $path',
    );
    return '$_temp0';
  }

  @override
  String importThrough(String names) {
    return 'through $names';
  }

  @override
  String get importSaved => 'already saved';

  @override
  String get importNeeded => 'needed by another';

  @override
  String importKeys(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Also copy $count private keys',
      one: 'Also copy 1 private key',
    );
    return '$_temp0';
  }

  @override
  String get importKeysHow =>
      'They are kept encrypted under Keys. Without them these servers have no key chosen.';

  @override
  String importLeftOut(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines are left out',
      one: '1 line is left out',
    );
    return '$_temp0';
  }

  @override
  String get leftOutMatch =>
      'Match rules are not supported. What is under them doesn\'t apply.';

  @override
  String get leftOutInclude =>
      'These other files were not read. Choose them here to import from them.';

  @override
  String get leftOutUnsupported => 'Zero Link has no such setting.';

  @override
  String importCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Import $count servers',
      one: 'Import 1 server',
    );
    return '$_temp0';
  }

  @override
  String get importedWithout =>
      'The servers are imported, but these private keys were not copied. Import them under Keys, then choose them for the server.';

  @override
  String get terminal => 'Terminal';

  @override
  String get terminalLook => 'Terminal look';

  @override
  String get resetTerminalLook => 'Reset the terminal look';

  @override
  String lookOf(String name) {
    return 'Look of $name';
  }

  @override
  String get hostLookHow =>
      'Only for this server. What you leave alone follows the look of all terminals.';

  @override
  String get reset => 'Reset';

  @override
  String get resetLookTitle => 'Reset the look?';

  @override
  String get resetLookBody =>
      'Theme, font and the rest go back to how they came. The themes you made stay.';

  @override
  String get resetHostLookBody =>
      'This server then looks like all other terminals.';

  @override
  String get colours => 'Colours';

  @override
  String get font => 'Font';

  @override
  String get moreLook => 'More';

  @override
  String get duplicateTheme => 'Duplicate and edit';

  @override
  String get editTheme => 'Edit theme';

  @override
  String get ownThemes => 'Yours and the app\'s';

  @override
  String get darkThemes => 'Dark';

  @override
  String get lightThemes => 'Light';

  @override
  String get themeLikeApp => 'Like the app';

  @override
  String copyOf(String name) {
    return '$name (copy)';
  }

  @override
  String get deleteThemeBody =>
      'Terminals that use it go back to the theme of the app.';

  @override
  String get hardToRead => 'The text is hard to read on this background.';

  @override
  String faintColours(String names) {
    return 'Hard to see on this background: $names';
  }

  @override
  String get colourBackground => 'Background';

  @override
  String get colourText => 'Text';

  @override
  String get colourCursor => 'Cursor';

  @override
  String get colourSelection => 'Selection';

  @override
  String get black => 'Black';

  @override
  String get red => 'Red';

  @override
  String get green => 'Green';

  @override
  String get yellow => 'Yellow';

  @override
  String get blue => 'Blue';

  @override
  String get magenta => 'Magenta';

  @override
  String get cyan => 'Cyan';

  @override
  String get white => 'White';

  @override
  String brightColour(String name) {
    return 'Bright $name';
  }

  @override
  String get colourCode => 'Colour code';

  @override
  String get colourCodeWrong => 'Six digits from 0 to f';

  @override
  String get hue => 'Hue';

  @override
  String get saturation => 'Saturation';

  @override
  String get lightness => 'Brightness';

  @override
  String get openFont => 'Use your own font';

  @override
  String get openFontHow =>
      'A .ttf or .otf file of up to 20 MB. It is copied into the app.';

  @override
  String get fontUnreadable => 'This file is not a font the app can use.';

  @override
  String get fontUneven =>
      'The letters of this font have different widths, so they will not sit well in columns.';

  @override
  String get lineHeight => 'Line height';

  @override
  String get letterSpacing => 'Letter spacing';

  @override
  String get cursorShape => 'Cursor shape';

  @override
  String get cursorBlock => 'Block';

  @override
  String get cursorUnderline => 'Underline';

  @override
  String get cursorBar => 'Bar';

  @override
  String get cursorBlinks => 'Blinking cursor';

  @override
  String get terminalPadding => 'Space around the text';

  @override
  String get bell => 'When a program rings the bell';

  @override
  String get bellOff => 'Nothing';

  @override
  String get bellFlash => 'Flash';

  @override
  String get bellSound => 'Sound';

  @override
  String get bellVibrate => 'Vibrate';

  @override
  String get scrollback => 'Lines kept to scroll back';

  @override
  String get scrollbackHow => 'Used by terminals you open from now on.';

  @override
  String lineCount(String lines) {
    return '$lines lines';
  }

  @override
  String get editKeys => 'Keys on screen';

  @override
  String get editKeysHow =>
      'Bars sit above the keyboard of a terminal: swipe between them. The button at their right opens the key panel, which shows a group for each page in the keyboard\'s place.';

  @override
  String get addPage => 'Add a page';

  @override
  String get emptyPage => 'Empty page';

  @override
  String get newPage => 'New page';

  @override
  String get deletePage => 'Delete this page';

  @override
  String pageNumber(int count) {
    return 'Page $count';
  }

  @override
  String keyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count keys',
      one: '1 key',
    );
    return '$_temp0';
  }

  @override
  String get pageBar => 'Bar';

  @override
  String get pageGrid => 'Key panel';

  @override
  String get pageBasic => 'Basic';

  @override
  String get pageSymbols => 'Symbols';

  @override
  String get pageFunctionKeys => 'F keys';

  @override
  String get resetKeysTitle => 'Bring the first pages back?';

  @override
  String get resetKeysBody => 'The pages you made or changed are lost.';

  @override
  String get keysPerRow => 'Keys in a row';

  @override
  String get keyHeight => 'Height of a key';

  @override
  String get addKey => 'Add a key';

  @override
  String get editKey => 'Edit key';

  @override
  String removeNamed(String name) {
    return 'Remove $name';
  }

  @override
  String moveNamed(String name) {
    return 'Move $name';
  }

  @override
  String get keyDoes => 'What it does';

  @override
  String get doKeys => 'Presses keys';

  @override
  String get doText => 'Types text';

  @override
  String get doRun => 'Runs a command';

  @override
  String get doSaved => 'Uses a saved command';

  @override
  String get doApp => 'Something in the app';

  @override
  String keyPresses(String keys) {
    return 'Presses $keys';
  }

  @override
  String keyTypes(String text) {
    return 'Types $text';
  }

  @override
  String keyRuns(String text) {
    return 'Runs $text';
  }

  @override
  String get keySaved => 'A saved command';

  @override
  String get keyApp => 'Works in the app';

  @override
  String get keyHeld => 'Held for the next key';

  @override
  String get commandGone => 'Deleted command';

  @override
  String get keyLabel => 'Label (optional)';

  @override
  String get chooseKey => 'Choose a key';

  @override
  String get chooseNextKey => 'Then another key';

  @override
  String get chooseKeyHow =>
      'Turn on Ctrl, Alt or Shift first to combine them with the key.';

  @override
  String get keySearch => 'Search for a key, or type a character';

  @override
  String get keyNotSecret =>
      'Saved without encryption. For anything secret, use a saved command.';

  @override
  String get keyboardShowHide => 'Show or hide the keyboard';

  @override
  String get nextPage => 'Next page';

  @override
  String get previousPage => 'Previous page';

  @override
  String fillIn(String command) {
    return 'Fill in $command';
  }

  @override
  String get suggestCommands => 'Suggest commands';

  @override
  String get suggestCommandsHow =>
      'While you type, shows commands you ran before. They are kept encrypted on this device. Passwords typed when a program asks are never read.';

  @override
  String forgetCommand(String command) {
    return 'Forget \"$command\"?';
  }

  @override
  String get forgetCommandBody => 'It is no longer suggested, for any server.';

  @override
  String get forgetCommands => 'Forget all commands';

  @override
  String get forgetCommandsTitle => 'Forget all commands you ran?';

  @override
  String get forgetCommandsBody =>
      'Suggestions start from nothing. Saved commands stay.';

  @override
  String get commandsForgotten => 'All commands are forgotten';

  @override
  String get shortcuts => 'Shortcuts';

  @override
  String get shortcutsHow =>
      'The app keeps these keys for itself. Everything else goes to the terminal.';

  @override
  String get resetShortcutsTitle => 'Reset all shortcuts?';

  @override
  String get resetShortcutsBody => 'The ones you changed are lost.';

  @override
  String get noShortcut => 'None';

  @override
  String get removeShortcut => 'Use none';

  @override
  String get pressShortcut =>
      'Press the new keys. Hold Ctrl or Alt, or use an F key.';

  @override
  String shortcutClash(String names) {
    return 'Also used for: $names';
  }

  @override
  String get shortcutForPrograms =>
      'Programs in the terminal no longer get these keys';

  @override
  String get closeTab => 'Close session';

  @override
  String get nextTab => 'Next tab';

  @override
  String get previousTab => 'Previous tab';

  @override
  String get largerText => 'Larger text';

  @override
  String get smallerText => 'Smaller text';

  @override
  String get acceptSuggestion => 'Fill in the suggestion';

  @override
  String get nextSuggestion => 'Next suggestion';

  @override
  String get pageControl => 'Ctrl keys';

  @override
  String get pageBoth => 'Both';

  @override
  String get pageBothHow => 'Sits above the keyboard, and in the key panel.';

  @override
  String get showKeys => 'Show the keys';

  @override
  String get showKeyboard => 'Show the keyboard';

  @override
  String get hideKeyboard => 'Hide';

  @override
  String get panelKeys => 'Keys';

  @override
  String get panelCommands => 'Commands';

  @override
  String get editCommands => 'Edit saved commands';

  @override
  String get pageBarHow => 'Sits above the keyboard.';

  @override
  String get pageGridHow =>
      'A group in the panel that takes the keyboard\'s place.';

  @override
  String get sshNoUser =>
      'This server needs a user name. Edit the server, or type name@address.';

  @override
  String get sshNoKeystore =>
      'This device has no place to keep secrets, so servers and keys can\'t be saved. On Linux, start GNOME Keyring or KWallet, then open Zero Link again.';

  @override
  String get sshVaultLocked =>
      'Your saved servers can\'t be opened, because the key this device kept for them is gone or the file is damaged. The file was left as it is.';

  @override
  String get variables => 'Environment variables';

  @override
  String get variablesHow => 'One per line, for example: LANG=en_US.UTF-8';

  @override
  String variablesInvalid(String line) {
    return '\"$line\" is not NAME=value.';
  }

  @override
  String forwardMoved(String address, String port) {
    return 'Open at $address, because port $port is in use here';
  }

  @override
  String get clipboardTitle => 'Send the clipboard automatically';

  @override
  String get clipboardWhat =>
      'Copy text or a picture on one device and paste it on the other right away, once both have this on. What a password manager marks as secret is never sent.';

  @override
  String get mayClipboard => 'send it the clipboard';

  @override
  String get mediaTitle => 'Music and volume';

  @override
  String get mediaWhat =>
      'See and control what plays here, and set the volume of each program.';

  @override
  String get mayMedia => 'control music and volume';

  @override
  String get systemTitle => 'System';

  @override
  String get systemWhat =>
      'See how busy this device is and which program is in front, and lock it, put it to sleep, restart it or shut it down.';

  @override
  String get maySystem => 'see how it runs, lock it and turn it off';

  @override
  String get computerOpen => 'Control without the screen';

  @override
  String computerGone(String name) {
    return '$name is not connected, or no longer lets this device do this.';
  }

  @override
  String computerFailed(String name) {
    return '$name did not do it';
  }

  @override
  String commandSent(String name) {
    return 'Sent to $name';
  }

  @override
  String get nothingPlays => 'Nothing is playing.';

  @override
  String get play => 'Play';

  @override
  String get pause => 'Pause';

  @override
  String get nextTrack => 'Next';

  @override
  String get previousTrack => 'Previous';

  @override
  String get playPosition => 'Position';

  @override
  String get volumeMain => 'Main volume';

  @override
  String get volumeSystem => 'System sounds';

  @override
  String get volumeNone =>
      'This computer has no sound output, or doesn\'t tell its volume.';

  @override
  String mute(String name) {
    return 'Mute $name';
  }

  @override
  String unmute(String name) {
    return 'Unmute $name';
  }

  @override
  String get loadTitle => 'How busy it is';

  @override
  String get loadCpu => 'Processor';

  @override
  String get loadGpu => 'Graphics card';

  @override
  String get loadMemory => 'Memory';

  @override
  String get loadHeat => 'Temperature';

  @override
  String get loadBoard => 'Board';

  @override
  String get loadNetwork => 'Network';

  @override
  String get loadDisk => 'Disk';

  @override
  String get loadRead => 'Read';

  @override
  String get loadWrite => 'Write';

  @override
  String get loadUnknown => 'Its system doesn\'t tell';

  @override
  String get powerTitle => 'Power';

  @override
  String get powerNone =>
      'This computer lets nothing be done here without a password.';

  @override
  String get powerLock => 'Lock';

  @override
  String get powerSleep => 'Sleep';

  @override
  String get powerRestart => 'Restart';

  @override
  String get powerOff => 'Shut down';

  @override
  String powerRestartAsk(String name) {
    return 'Restart $name?';
  }

  @override
  String powerOffAsk(String name) {
    return 'Shut down $name?';
  }

  @override
  String get powerAskHow => 'Save what is open on it first.';

  @override
  String get wake => 'Wake it up';

  @override
  String get wakeHow =>
      'Works only with Wake-on-LAN turned on in its BIOS and network card settings.';

  @override
  String wakeSent(String name) {
    return 'Sent. $name can take a minute to appear.';
  }

  @override
  String get wakeFailed =>
      'Couldn\'t send it. Check that this device is on the same network.';

  @override
  String get noticesTitle => 'Notifications';

  @override
  String get noticesWhat =>
      'Read the notifications of this device, and answer messages in them.';

  @override
  String get mayNotices => 'read its notifications';

  @override
  String get cameraTitle => 'Camera and microphone';

  @override
  String get cameraWhat =>
      'Be the camera and microphone of this device, as if plugged in.';

  @override
  String get mayCamera => 'be its camera and microphone';

  @override
  String get sendClipboard => 'Send clipboard';

  @override
  String clipboardSent(String name) {
    return 'Sent. Paste it on $name.';
  }

  @override
  String clipboardNotSent(String name) {
    return 'Couldn\'t send the clipboard to $name. Try again.';
  }

  @override
  String get clipboardEmpty =>
      'There is no text or picture in the clipboard, or this system didn\'t let Zero Link read it.';

  @override
  String get clipboardSecret =>
      'This is marked as secret, so Zero Link doesn\'t send it.';

  @override
  String get clipboardTooLong =>
      'This is too large. Zero Link sends text up to 1 MB and pictures up to 32 MB.';

  @override
  String get sendFiles => 'Send files';

  @override
  String sharingNeedsUpdate(String name) {
    return '$name has an older Zero Link. Update it there to send files and share the clipboard.';
  }

  @override
  String offerTitle(String name) {
    return '$name wants to send you files';
  }

  @override
  String offerSize(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return '$_temp0, $size';
  }

  @override
  String andMore(int count) {
    return 'and $count more';
  }

  @override
  String filesAndMore(String name, int count) {
    return '$name and $count more';
  }

  @override
  String get offerDownloads =>
      'They will be in your Downloads. Nothing there is replaced.';

  @override
  String get offerFilesApp =>
      'They will be in the folder of Zero Link in the Files app. Nothing there is replaced.';

  @override
  String offerFolder(String folder) {
    return 'They will be in $folder. Nothing there is replaced.';
  }

  @override
  String get accept => 'Accept';

  @override
  String get refuse => 'Refuse';

  @override
  String get receiving => 'Receiving';

  @override
  String get sending => 'Sending';

  @override
  String sharePaused(String done) {
    return '$done. The link is lost. This goes on when the devices are linked again and Zero Link is open on both.';
  }

  @override
  String shareAsked(String name) {
    return 'Waiting for $name to accept. If it doesn\'t ask, open Zero Link there.';
  }

  @override
  String shareSent(String name) {
    return 'Sent to $name';
  }

  @override
  String shareReceived(String name) {
    return 'Received from $name';
  }

  @override
  String shareRefused(String name) {
    return '$name refused';
  }

  @override
  String shareCancelled(String name) {
    return '$name cancelled';
  }

  @override
  String shareNoSpace(String name) {
    return 'No space left on $name';
  }

  @override
  String get shareNoSpaceHere => 'No space left on this device';

  @override
  String shareNotSaved(String name) {
    return '$name couldn\'t save it';
  }

  @override
  String get shareNotSavedHere => 'Couldn\'t save it on this device';

  @override
  String get shareUnreadable => 'A file could not be read, or was changed';

  @override
  String shareUnavailable(String name) {
    return '$name can\'t take files right now. Open Zero Link there, answer what it asks, and try again.';
  }

  @override
  String tooManyFiles(int count) {
    return 'Too many files. Choose up to $count at once.';
  }

  @override
  String get offersChannel => 'Files to accept';

  @override
  String offerNotice(String files) {
    return '$files. Open Zero Link to accept or refuse.';
  }

  @override
  String get shareTo => 'Send to';

  @override
  String get shareNobody =>
      'No linked device can take files now. Open Zero Link on the other device.';

  @override
  String get sharePreparing => 'Preparing the files…';

  @override
  String get shareFailed =>
      'The other app didn\'t hand over the files. There may be no space left here.';

  @override
  String shareOnlyFiles(String button) {
    return 'Zero Link takes files from other apps. To send text, copy it and use “$button”.';
  }

  @override
  String get fileOtherDrive =>
      'This is on another drive. Nothing was moved: copy it there instead.';

  @override
  String get fileImage => 'Image';

  @override
  String get fileVideo => 'Video';

  @override
  String get fileAudio => 'Audio';

  @override
  String get fileDocument => 'Document';

  @override
  String get fileCode => 'Code';

  @override
  String get fileText => 'Text';

  @override
  String get fileArchive => 'Archive';

  @override
  String get fileProgram => 'Program';

  @override
  String get fileOther => 'File';

  @override
  String get filesView => 'View and sort';

  @override
  String get filesList => 'List';

  @override
  String get filesGrid => 'Grid';

  @override
  String get filesItemSize => 'Item size';

  @override
  String get filesSortBy => 'Sort by';

  @override
  String get filesSize => 'Size';

  @override
  String get filesDate => 'Date';

  @override
  String get filesType => 'Type';

  @override
  String get filesUp => 'Ascending';

  @override
  String get filesDown => 'Descending';

  @override
  String get filesMore => 'More actions';

  @override
  String get filesMove => 'Move';

  @override
  String filesMoveHere(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Moving $count items. Open the folder they go to.',
    );
    return '$_temp0';
  }

  @override
  String filesCopyHere(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items to copy here',
      one: '1 item to copy here',
    );
    return '$_temp0';
  }

  @override
  String get filePreview => 'Preview';

  @override
  String get fileNext => 'Next file';

  @override
  String get filePrevious => 'Previous file';

  @override
  String get previewNone => 'There is no preview for this kind of file.';

  @override
  String get previewTooBig => 'This file is too large for a preview.';

  @override
  String previewAsk(String size) {
    return '$size must be loaded first to show it.';
  }

  @override
  String get previewLoading => 'Loading…';

  @override
  String get previewLoad => 'Load';

  @override
  String previewCut(String size) {
    return 'Only the first $size are shown.';
  }

  @override
  String get previewBroken => 'This picture can\'t be shown.';

  @override
  String get screenGesturesEvery =>
      'Every finger touches there as it does here, up to ten at once\nTo zoom the picture here, open More in the toolbar. Then drag the scrollbars to move it';

  @override
  String get screenGesturesPen =>
      'A pen draws there with its pressure, tilt and eraser';

  @override
  String get captureMouse => 'Capture the mouse, for games';

  @override
  String mouseCaptured(String name) {
    return 'The mouse works only on $name now. Ctrl+Alt+Shift+Q gives it back.';
  }

  @override
  String get captureFailed =>
      'The desktop of this device does not let apps capture the mouse. On Linux it has to be a Wayland desktop.';

  @override
  String get inputOptions => 'Pointer, zoom and controller';

  @override
  String get zoomIn => 'Zoom in';

  @override
  String get zoomOut => 'Zoom out';

  @override
  String get wholeScreen => 'Whole screen';

  @override
  String get follow => 'When zoomed in, the picture moves with the pointer';

  @override
  String get followEdge => 'When the pointer gets to the edge of the picture';

  @override
  String get followCentre => 'Always, so that the pointer stays in the middle';

  @override
  String get followOff => 'Never. Move it yourself, also with the scrollbars';

  @override
  String get screenGesturesViewMouse =>
      'Ctrl+wheel, or pinch on a touchpad: zoom the picture, only here\nWheel, or slide with two fingers on a touchpad: move the zoomed picture';

  @override
  String get pointerSpeed => 'Pointer speed';

  @override
  String get pointerAcceleration => 'Faster when you move fast';

  @override
  String get pointerCurve =>
      'To the right: how fast your hand moves. Up: how fast the pointer goes. For touchpad mode and a captured mouse.';

  @override
  String get controllerSize => 'Size of the on-screen controller';

  @override
  String get controllerHow =>
      'A game controller connected to this device also works there';

  @override
  String get controllerHowPhone =>
      'A game controller connected to this device also works there, and so does the one on this screen\nTap a stick, then hold it: press the stick in';

  @override
  String get leftStick => 'Left stick';

  @override
  String get rightStick => 'Right stick';

  @override
  String get padUp => 'Up';

  @override
  String get padDown => 'Down';

  @override
  String get padLeft => 'Left';

  @override
  String get padLayout => 'Controller layout';

  @override
  String get padRetro => 'Retro';

  @override
  String get padEdit => 'Arrange the controller';

  @override
  String get padEditHow =>
      'Drag a button to move it, or tap it to change its size. Sideways and upright are arranged separately.';

  @override
  String get padHide => 'Hide this one';

  @override
  String get padAdd => 'Add a button';

  @override
  String get padCopy => 'Copy as a new layout';

  @override
  String get padMovePanel => 'Move this panel up or down';

  @override
  String get padFold => 'Show only the first line of this panel';

  @override
  String get padUnfold => 'Show all of this panel';

  @override
  String get controllerOpacity => 'Visibility of the on-screen controller';

  @override
  String get padCross => 'Direction buttons';

  @override
  String get padButtons => 'Four buttons on the right';

  @override
  String get padRight => 'Right';

  @override
  String get gyro => 'Turn this device to steer, while a controller is in use';

  @override
  String get gyroStick => 'Right stick';

  @override
  String get gyroMouse => 'Mouse';

  @override
  String get gyroSpeed => 'How much turning steers';

  @override
  String get gyroMissing => 'This device cannot tell how it is turned.';

  @override
  String controllerMissing(String name) {
    return '$name needs a driver for controllers';
  }

  @override
  String controllerNeeds(String name) {
    return 'Zero Link can be a game controller for $name, but Windows needs the ViGEmBus driver for that. Install it on $name, then turn the controller on again here.';
  }

  @override
  String get controllerDriverWhy =>
      'Its maker no longer looks after it, though it still works. So Zero Link does not bring it, and you decide.';

  @override
  String get controllerCheck => 'Game controllers';

  @override
  String get controllerDriverWhat =>
      'Lets controllers of linked devices work in the games on this PC';

  @override
  String get viewOptions => 'Picture, sound and display';

  @override
  String get hideToolbar => 'Hide the toolbar';

  @override
  String get showToolbar => 'Show the toolbar';

  @override
  String get toolbarAutomatic => 'Toolbar where there is room';

  @override
  String get toolbarLeft => 'Toolbar on the left';

  @override
  String get toolbarTop => 'Toolbar at the top';

  @override
  String get toolbarRight => 'Toolbar on the right';

  @override
  String get toolbarBottom => 'Toolbar at the bottom';

  @override
  String get receiveTitle => 'What arrives here';

  @override
  String get receiveHow =>
      'More looks better and needs a faster link. If the picture fails on this device, choose a smaller one.';

  @override
  String get pictureSize => 'Picture size';

  @override
  String get pictureRate => 'Pictures per second';

  @override
  String get pictureQuality => 'Picture quality';

  @override
  String get soundQuality => 'Sound quality';

  @override
  String upToPixels(String pixels) {
    return 'Up to $pixels pixels';
  }

  @override
  String hertz(String number) {
    return '$number Hz';
  }

  @override
  String get qualityLow => 'Low';

  @override
  String get qualityMedium => 'Medium';

  @override
  String get qualityHigh => 'High';

  @override
  String get qualityHighest => 'Highest';

  @override
  String displayOf(String name) {
    return 'The display of $name';
  }

  @override
  String get fitDisplay => 'Fit it to this device';

  @override
  String get displaySize => 'Display size';

  @override
  String get displayRate => 'Refresh rate';

  @override
  String get displayComesBack =>
      'It goes back to how it was when you stop viewing.';

  @override
  String get displayStays =>
      'This is an extra display. It keeps this size until somebody changes it.';

  @override
  String get extraDisplay => 'Extra display';

  @override
  String get extraDisplayHow =>
      'Adds displays to this PC that linked devices can show, like more monitors. Add one for each device.';

  @override
  String get extraDisplayFirst =>
      'Windows asks for permission each time a display is added or removed. The first time it also asks whether to trust the driver from SignPath Foundation.';

  @override
  String get extraNotAdded =>
      'The driver was not installed. Allow it in both Windows questions.';

  @override
  String get extraNoMore =>
      'There are no more displays to add. Allow it if Windows asks. There can be 16 at most.';

  @override
  String get addOneDisplay => 'Add a display';

  @override
  String get removeThisDisplay => 'Remove this display';

  @override
  String get extraPlace =>
      'They stay until you remove them, with their size and place, whoever looks at them. Move them in the display settings of this PC.';

  @override
  String extraSpare(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count more displays are made but not used, which can slow this PC.',
      one: '1 more display is made but not used, which can slow this PC.',
    );
    return '$_temp0';
  }

  @override
  String get extraRemoveSpare => 'Take them out';

  @override
  String get extraUnsupported =>
      'This desktop cannot add displays. KDE Plasma 6, GNOME, Sway and Hyprland can.';

  @override
  String get extraLacksSizes =>
      'The driver on this PC only has the shapes of monitors, such as 16:9.';

  @override
  String get extraAddSizes => 'Add the sizes of tablets';

  @override
  String displayNotChanged(String error) {
    return 'The display was not changed: $error';
  }

  @override
  String get checkIphone => 'Control an iPhone or iPad';

  @override
  String get checkIphoneWhat =>
      'Bluetooth, over which this PC acts as their mouse and keyboard.';

  @override
  String get checkExtensionWhat =>
      'The part of the app that iOS sends the picture of the screen to.';

  @override
  String get checkHevc => 'HEVC video';

  @override
  String get checkHevcWhat =>
      'Sees other screens with less data. Without it H.264 is used, and everything works.';

  @override
  String get checkHevcWhy =>
      'Microsoft sells it in its store, so this app cannot bring it. The graphics chip has to know HEVC too.';

  @override
  String get checkDeckWhat => 'Another device opens files and websites here.';

  @override
  String get deckOpen => 'Macro Deck (shortcut buttons)';

  @override
  String deckOf(String name) {
    return 'Buttons for $name';
  }

  @override
  String get deckEdit => 'Edit the buttons';

  @override
  String get deckStop => 'Stop what runs';

  @override
  String get deckMore => 'More';

  @override
  String get deckGrid => 'Size of the grid';

  @override
  String get deckColumns => 'Buttons across';

  @override
  String get deckRows => 'Rows on the screen';

  @override
  String get deckExport => 'Save as a file';

  @override
  String deckExportTo(String name) {
    return 'Send as a file to $name';
  }

  @override
  String get deckExported => 'Saved';

  @override
  String get deckExportFailed => 'The file could not be written';

  @override
  String get deckImport => 'Add from a file';

  @override
  String get deckImportHow =>
      'Choose a file that Zero Link saved. You see what its buttons do before anything is kept.';

  @override
  String get deckImportRisky =>
      'Its buttons press keys, type, or open programs, which can do anything on the computer. Keep it only if you trust where it is from.';

  @override
  String deckImportAdd(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add these $count pages',
      one: 'Add this page',
    );
    return '$_temp0';
  }

  @override
  String get deckImportEmpty => 'No button';

  @override
  String get deckNotOne =>
      'This is not a deck that Zero Link saved, or the file is damaged.';

  @override
  String get deckTooBig => 'This is larger than a deck can be.';

  @override
  String deckUnknownAct(String what) {
    return 'This version does not know the action “$what”. Nothing was added.';
  }

  @override
  String deckWrongAct(String what) {
    return 'An action “$what” is not written right.';
  }

  @override
  String deckSamePage(String what) {
    return 'Two pages are named “$what”.';
  }

  @override
  String deckNotAllowed(String name, String what) {
    return '$name does not allow: $what';
  }

  @override
  String deckNoPage(String what) {
    return 'There is no page “$what”.';
  }

  @override
  String deckAway(String name) {
    return '$name is not connected';
  }

  @override
  String get deckEmpty => 'No button here yet';

  @override
  String get deckMoveHow =>
      'Tap a button to change it. Hold it and drag to move it.';

  @override
  String get deckNewButton => 'Add a button';

  @override
  String get deckNoName => 'Button without a name';

  @override
  String get deckEditButton => 'Edit button';

  @override
  String get deckEditPage => 'Name and program of this page';

  @override
  String get deckEarlier => 'Move earlier';

  @override
  String get deckLater => 'Move later';

  @override
  String get deckLabel => 'Name on the button';

  @override
  String get deckIcon => 'Icon';

  @override
  String get deckColor => 'Colour';

  @override
  String deckColorName(String color) {
    String _temp0 = intl.Intl.selectLogic(color, {
      'blue': 'Blue',
      'teal': 'Teal',
      'orange': 'Orange',
      'pink': 'Pink',
      'violet': 'Violet',
      'other': 'Grey',
    });
    return '$_temp0';
  }

  @override
  String get deckDoes => 'What it does, in this order';

  @override
  String get deckAddAct => 'Add an action';

  @override
  String get deckAct => 'Action';

  @override
  String deckKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'keys': 'Press keys',
      'text': 'Type text',
      'player': 'Music and video',
      'volume': 'Volume',
      'power': 'Lock and power',
      'open': 'Open a program, file or website',
      'page': 'Go to a page',
      'wait': 'Wait',
      'other': 'Script',
    });
    return '$_temp0';
  }

  @override
  String get deckKindTitle => 'Action';

  @override
  String get deckChoose => 'What to do with it';

  @override
  String get deckKey => 'Key';

  @override
  String get deckKeyNone => 'Only the ones above';

  @override
  String get deckKeyMissing => 'Choose at least one key';

  @override
  String get deckText => 'Text';

  @override
  String get deckMissing => 'This is missing or too long';

  @override
  String get deckLouder => 'Louder';

  @override
  String get deckQuieter => 'Quieter';

  @override
  String get deckVolumeTo => 'Set to';

  @override
  String get deckMute => 'Mute or unmute';

  @override
  String get deckPercent => 'Percent';

  @override
  String get deckPercentWrong => 'From 0 to 100';

  @override
  String get deckOfProgram => 'Program (optional)';

  @override
  String get deckOfProgramHow =>
      'Empty for all sound, or a program such as spotify';

  @override
  String get deckOpenWhat => 'Program, file, folder or web address';

  @override
  String get deckOpenHow =>
      'As it is named on that computer, such as notepad, firefox, /home/me/run.sh or https://example.com';

  @override
  String get deckArguments => 'Arguments of the program (optional)';

  @override
  String get deckPage => 'Page';

  @override
  String get deckSeconds => 'Seconds';

  @override
  String get deckSecondsWrong => 'From 0 to 600';

  @override
  String get deckScript => 'Script';

  @override
  String get deckScriptHow =>
      'Runs on this device and can only do what buttons do. It ends by itself after 10 minutes.';

  @override
  String get deckScriptFor => 'Where a value can be unknown, it is ().';

  @override
  String scriptLine(int line, String why) {
    return 'Line $line: $why';
  }

  @override
  String deckSaysOpen(String what) {
    return 'Opens $what';
  }

  @override
  String deckSaysPage(String what) {
    return 'Goes to “$what”';
  }

  @override
  String deckSaysWait(String seconds) {
    return 'Waits $seconds s';
  }

  @override
  String deckSaysVolume(String what) {
    return 'Volume: $what';
  }

  @override
  String get deckPageName => 'Name of the page';

  @override
  String get deckPageNameWrong => 'It needs a name that no other page has';

  @override
  String get deckProgram => 'Program (optional)';

  @override
  String get deckProgramHow =>
      'The page comes up by itself while this program is in front on the computer.';

  @override
  String get deckSeen => 'In front lately:';

  @override
  String get deckDeletePageBody => 'Its buttons go with it.';

  @override
  String get videoFormat => 'Video format';

  @override
  String get videoAutomatic => 'Automatic';

  @override
  String get videoFormatHow =>
      'HEVC gives the same picture with less data. Automatic uses it when the chips of both devices can, and H.264 otherwise.';

  @override
  String get viewWhatIos =>
      'Everything on it, including messages and passwords that appear, and what apps play. iOS asks you when someone starts to look, and only while Zero Link is open here. To stop, tap the red mark at the top of the screen.';

  @override
  String get controlWhatIos =>
      'Tap and type over Bluetooth, as iOS lets no app do that. The other device has to be close by, and you pair it in the Bluetooth settings of this one.';

  @override
  String get iosExtensionMissing =>
      'This copy of Zero Link can\'t show the screen: the tool that installed it left a part out. Install the .ipa again, and choose “Keep App Extensions” when SideStore or AltStore asks.';

  @override
  String iphoneControl(String name) {
    return 'Control $name over Bluetooth';
  }

  @override
  String get iphoneWhy =>
      'iOS lets no app tap or type, but it accepts a Bluetooth touch screen, mouse and keyboard. This device acts as one.';

  @override
  String get iphoneStarting => 'Getting Bluetooth ready…';

  @override
  String iphoneWaiting(String name) {
    return 'Waiting for $name…';
  }

  @override
  String iphonePair(String name, String own) {
    return 'On $name, open Settings > Bluetooth and tap “$own”.';
  }

  @override
  String get iphoneZoom =>
      'For taps, turn on Settings > Accessibility > Zoom there. If everything gets larger, double-tap with three fingers.';

  @override
  String iphonePointer(String mouse) {
    return 'If taps do nothing, turn on Settings > Accessibility > Touch > AssistiveTouch there, and choose “$mouse” beside the picture.';
  }

  @override
  String iphoneAgain(String own) {
    return 'If “$own” is in that list but does not connect, forget it there and pair again.';
  }

  @override
  String iphoneAsks(String name) {
    return 'Does $name show this number?';
  }

  @override
  String iphoneAsksPlain(String name) {
    return 'A device wants to pair over Bluetooth. Is it $name?';
  }

  @override
  String iphoneConnected(String device) {
    return 'Connected to “$device”. Taps and keys go there.';
  }

  @override
  String get iphoneOff => 'Bluetooth is off. Turn it on, then try again.';

  @override
  String get iphoneRefused =>
      'Zero Link may not use Bluetooth. Allow “Nearby devices” for it in the settings of this device, then try again.';

  @override
  String iphoneUnsupported(String name) {
    return 'The Bluetooth of this device can\'t act as a keyboard. Use another computer or Android device to control $name.';
  }

  @override
  String get iphoneFailed => 'Bluetooth did not start.';

  @override
  String iphoneNotFromHere(String name) {
    return 'iOS lets no app act as a Bluetooth mouse and keyboard. To control $name, use Zero Link on Windows, Linux or Android.';
  }

  @override
  String get iphoneAsMouse => 'Use as a mouse';

  @override
  String get iphoneAsFinger => 'Use as a finger';

  @override
  String get iphoneGestures =>
      'Tap: tap there\nHold: long press\nHold, then slide: drag\nSlide with two fingers: scroll\nSlide: move the zoomed picture\nPinch: zoom';

  @override
  String get iphoneKeys =>
      'Win is Cmd there: Win+C copies, Win alone goes Home';

  @override
  String get guardTitle => 'Administrator questions and sign-in screen';

  @override
  String get guardHow =>
      'Lets the devices that control this PC also confirm Windows\' administrator questions, use programs that run as administrator, and use the lock and sign-in screen. Whoever holds such a device can then do everything here that an administrator can. Installs a small Windows service; turning this off removes it.';

  @override
  String get guardWhat =>
      'For controlling administrator questions, programs that run as administrator, and the lock screen from another device. Leave it off if you do not need that.';

  @override
  String get guardOn => 'Turn on';

  @override
  String get guardPlace =>
      'Only possible when Zero Link is installed in Program Files, where other programs cannot change it. Run the installer again and keep the folder that it suggests.';

  @override
  String get guardNobody =>
      'First allow a linked device to see and control this PC.';

  @override
  String guardMay(String names) {
    return 'Allowed: $names';
  }

  @override
  String guardAlso(String names) {
    return 'Also allow $names';
  }

  @override
  String get guardNotChanged =>
      'Nothing was changed. Windows, or Zero Link after it, was answered with No.';

  @override
  String protectedAsk(String name) {
    return '$name shows a protected screen: an administrator question, or the lock screen. A click there can give a program full rights on that PC. Go on only if you expected it.';
  }

  @override
  String get protectedUse => 'Use this screen';

  @override
  String protectedUsed(String name) {
    return 'You are using a protected screen of $name';
  }

  @override
  String get privacyPolicy => 'Privacy policy';

  @override
  String get shellWhat =>
      'The free app Shizuku lets Zero Link tap and type here, only while a device you allow controls this one. Android gives this right to no ordinary app. Shizuku passes it on, without root.';

  @override
  String get shellStepGet => 'Install Shizuku from Google Play.';

  @override
  String get shellStepDeveloper =>
      'Open Android’s settings › About phone and tap “Build number” 7 times, until it says that you are a developer. Once is enough.';

  @override
  String get shellStepWireless =>
      'Be on Wi-Fi. In Android’s settings › System › Developer options turn on “Wireless debugging”.';

  @override
  String get shellStepPair =>
      'Open Shizuku, allow its notifications and choose “Pairing” under “Start via Wireless debugging”. Then tap “Wireless debugging” itself in Developer options › “Pair device with pairing code”, and type the 6 digits into Shizuku’s notification. Once is enough.';

  @override
  String get shellStepStart =>
      'In Shizuku tap “Start” and wait until it says that Shizuku is running.';

  @override
  String get shellStepAllow => 'Come back here and tap “Allow Zero Link”.';

  @override
  String get shellAgain =>
      'After each restart of this device: only turn on Wireless debugging and tap “Start” in Shizuku again.';

  @override
  String get shellByComputer =>
      'Android 10 or older, or no Wi-Fi: turn on “USB debugging” in Developer options, plug this device into a computer with adb, and run there the command that Shizuku shows under “Start by connecting to a computer”.';

  @override
  String get shellMakers =>
      'If it runs but taps do nothing: on Xiaomi also turn on “USB debugging (Security settings)”, on OPPO, realme and OnePlus “Disable permission monitoring”, both in Developer options.';

  @override
  String get shellRuns => 'Shizuku is running. One step is left:';

  @override
  String get shellDeveloper => 'Open Developer options';

  @override
  String get shellGet => 'Get Shizuku';

  @override
  String get shellOpen => 'Open Shizuku';

  @override
  String get shellAsk => 'Allow Zero Link';

  @override
  String get shellSetUp => 'Set up Shizuku';

  @override
  String get checkReadNotices => 'Read notifications';

  @override
  String get checkReadNoticesWhat =>
      'Notification access, so that devices you allow see the notifications of this one.';

  @override
  String get consentAgree => 'Agree and open settings';

  @override
  String get controlConsentTitle => 'Let Zero Link tap and type here?';

  @override
  String get controlConsentBody =>
      'Zero Link uses Android\'s accessibility service only so that the linked devices you allow to control this one can tap, swipe and type here. For typing, it reads the text field that has the cursor. Nothing it reads is saved, and none of it goes to us or to anyone else.\n\nWithout it, everything else still works. You can turn it off in Android\'s settings at any time.';

  @override
  String get noticesSetupWhat =>
      'Android calls this “notification access”. Until you allow it, no linked device sees anything.';

  @override
  String get noticesConsentTitle => 'Let Zero Link read your notifications?';

  @override
  String get noticesConsentBody =>
      'Zero Link reads the notifications of the apps on this device: the app\'s name, title, text and icon. It sends them, encrypted, only to the linked devices you allow this for, and only while they are linked. There they can be read, dismissed and answered.\n\nNothing is saved, and none of it goes to us or to anyone else. You choose which apps are left out, and you can turn it off in Android\'s settings at any time.';

  @override
  String get noticesApps => 'Choose the apps';

  @override
  String get noticesAppsHow =>
      'Notifications of an app that is off never leave this device. Music, notifications that always stay, and those an app marks as secret are never sent.';

  @override
  String noticesSmsOff(String name) {
    return 'This Android does not hide one-time codes from apps, so $name is off until you turn it on.';
  }

  @override
  String noticesOf(String name) {
    return 'Notifications of $name';
  }

  @override
  String get noticesNone => 'No notifications there. New ones show up here.';

  @override
  String get noticesHere =>
      'This computer also shows new ones as its own while the two are linked.';

  @override
  String get noticeDismiss => 'Dismiss there';

  @override
  String get noticeAnswer => 'Answer';

  @override
  String noticeAnswerTo(String name) {
    return 'Answer $name';
  }

  @override
  String get noticeSend => 'Send';

  @override
  String get noticeFailed => 'That did not work. It may be gone there already.';

  @override
  String get cameraOpen => 'Use its camera and microphone';

  @override
  String cameraBe(String name) {
    return 'Be the camera of $name';
  }

  @override
  String cameraBeHow(String setting, String name) {
    return 'This turns on “$setting” for $name. This device says so while it is used, and stops it at once.';
  }

  @override
  String cameraAsked(String name) {
    return '$name was asked. Agree there.';
  }

  @override
  String cameraAskFailed(String name) {
    return '$name could not be asked. Try again, or open the camera there, on the page of this device.';
  }

  @override
  String cameraOffered(String name) {
    return '$name offers to be the camera of this computer';
  }

  @override
  String get cameraOfferedHow =>
      'Programs here, like those for meetings, can use its camera and microphone.';

  @override
  String get cameraUse => 'Use as camera';

  @override
  String cameraUsedBy(String name) {
    return '$name uses the camera or microphone of this device';
  }

  @override
  String cameraIs(String name) {
    return '$name is the camera of this computer';
  }

  @override
  String get cameraStop => 'Stop camera and microphone';

  @override
  String get cameraSwitch => 'Camera';

  @override
  String get microphoneSwitch => 'Microphone';

  @override
  String cameraChoose(String name) {
    return 'In your program, choose “$name”';
  }

  @override
  String cameraNoOutlet(String error) {
    return 'Programs do not get it: $error';
  }

  @override
  String get cameraFlip => 'Front or back camera';

  @override
  String get cameraTurn => 'Turn the picture';

  @override
  String get cameraTorch => 'Light';

  @override
  String get cameraSize => 'Resolution';

  @override
  String get cameraGoesOn =>
      'You can close this page. Camera and microphone go on until you stop them.';

  @override
  String get cameraNeeds =>
      'Some programs of this computer may need something installed before they see it.';

  @override
  String cameraWaiting(String name) {
    return 'Waiting for $name. If it asks to use the camera, allow it there.';
  }

  @override
  String cameraLate(String name) {
    return 'No picture from $name yet. Open Zero Link on its screen, on an iPad in full screen, allow the camera if it asks, and close other apps that use the camera.';
  }

  @override
  String get cameraFullScreen =>
      'An iPad gives its camera only to an app in full screen. Make Zero Link fill the screen there, then try again.';

  @override
  String get cameraTaken =>
      'Another app there uses the camera. Close it, then try again.';

  @override
  String get cameraHot =>
      'It is too hot for its camera now. Let it cool down, then try again.';

  @override
  String get cameraRefused =>
      'Zero Link may not use the camera there. Allow it in the settings of that device, then try again.';

  @override
  String get cameraSilent =>
      'No picture came from its camera. Open Zero Link there again, close other apps that use the camera, then try again.';

  @override
  String get cameraOff => 'The camera is off';

  @override
  String cameraNotAllowed(String name) {
    return '$name does not let this computer use its camera';
  }

  @override
  String cameraAllowHow(String name, String setting) {
    return 'Open Zero Link on $name, choose this computer, and turn on “$setting”.';
  }

  @override
  String cameraBusy(String name) {
    return 'Another computer uses the camera of $name';
  }

  @override
  String cameraNotInFront(String name) {
    return 'Open Zero Link on the screen of $name, then try again';
  }

  @override
  String cameraStopped(String name) {
    return '$name stopped its camera and microphone';
  }

  @override
  String cameraFailed(String name) {
    return 'The camera of $name does not work';
  }

  @override
  String get checkPhoneCamera => 'A phone as the camera';

  @override
  String get checkPhoneCameraWhat =>
      'For programs that take cameras from PipeWire, like OBS.';

  @override
  String get checkPhoneCameraWindows =>
      'Needs Windows 11 and this app installed by its setup, not the zip.';

  @override
  String get checkLoopback => 'A phone as the camera of every program';

  @override
  String get checkLoopbackWhat =>
      'Programs like Zoom, Discord and Chrome see the phone only through it.';

  @override
  String get checkLoopbackWhy =>
      'A module that has to fit your kernel, so this app does not bring it. Restart after installing it.';

  @override
  String get checkCable => 'A phone as the microphone';

  @override
  String get checkCableWhat =>
      'The virtual microphone that this app plays the phone into.';

  @override
  String get checkCableWhy =>
      'Windows brings none. This driver is by VB-Audio, who gives it out alone: free for your own use, see its terms for use at work.';

  @override
  String get checkMicrophone => 'Microphone';

  @override
  String get checkMicrophoneWhat =>
      'For when this device is the microphone of a computer that you allow.';

  @override
  String get clipboardTitleIos => 'Receive the clipboard automatically';

  @override
  String get clipboardWhatAndroid =>
      'Copy text or a picture on one device and paste it on the other, once both have this on. On Android 10 and newer, what you copy here goes when you open Zero Link, or at once from every app with the free app Shizuku.';

  @override
  String clipboardWhatIos(String button) {
    return 'What you copy on the other device arrives here while Zero Link is open, once both have this on. To send from here, tap “$button”. To stop iOS from asking each time, open the page of Zero Link in Settings and set “Paste from Other Apps” to “Allow”.';
  }

  @override
  String get clipboardSetup =>
      'For now it goes when you open Zero Link. To send at once from every app, use the free app Shizuku.';

  @override
  String clipboardNotAllowed(String name, String setting) {
    return '$name doesn\'t take the clipboard of this device yet. Open Zero Link on $name, choose this device and turn on “$setting”.';
  }

  @override
  String get clipboardNothing =>
      'Nothing to send: the clipboard has no text or picture, or it is too large or marked as secret.';
}
