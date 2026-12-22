import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'l10n_en.dart';
import 'l10n_th.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of L10n
/// returned by `L10n.of(context)`.
///
/// Applications need to include `L10n.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/l10n.dart';
///
/// return MaterialApp(
///   localizationsDelegates: L10n.localizationsDelegates,
///   supportedLocales: L10n.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the L10n.supportedLocales
/// property.
abstract class L10n {
  L10n(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static L10n of(BuildContext context) {
    return Localizations.of<L10n>(context, L10n)!;
  }

  static const LocalizationsDelegate<L10n> delegate = _L10nDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('th'),
  ];

  /// No description provided for @starting.
  ///
  /// In en, this message translates to:
  /// **'Starting…'**
  String get starting;

  /// No description provided for @startFailed.
  ///
  /// In en, this message translates to:
  /// **'Zero-Link couldn\'t start'**
  String get startFailed;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @thisDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get thisDevice;

  /// No description provided for @noNetwork.
  ///
  /// In en, this message translates to:
  /// **'Not connected to a network'**
  String get noNetwork;

  /// No description provided for @pairedDevices.
  ///
  /// In en, this message translates to:
  /// **'Paired devices'**
  String get pairedDevices;

  /// No description provided for @emptyHow.
  ///
  /// In en, this message translates to:
  /// **'No paired devices yet. To pair two devices, show the code on one and scan or type it on the other. Either one can show it.'**
  String get emptyHow;

  /// No description provided for @foundNearby.
  ///
  /// In en, this message translates to:
  /// **'Found nearby'**
  String get foundNearby;

  /// No description provided for @searching.
  ///
  /// In en, this message translates to:
  /// **'Looking for devices with Zero-Link open on this network…'**
  String get searching;

  /// No description provided for @searchNone.
  ///
  /// In en, this message translates to:
  /// **'Other devices with Zero-Link open on this network show up here.'**
  String get searchNone;

  /// No description provided for @searchFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t search this network. You can still pair with a code.'**
  String get searchFailed;

  /// No description provided for @pair.
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get pair;

  /// No description provided for @showCode.
  ///
  /// In en, this message translates to:
  /// **'Show code'**
  String get showCode;

  /// No description provided for @enterCode.
  ///
  /// In en, this message translates to:
  /// **'Enter code'**
  String get enterCode;

  /// No description provided for @scanCode.
  ///
  /// In en, this message translates to:
  /// **'Scan code'**
  String get scanCode;

  /// No description provided for @showCodeHow.
  ///
  /// In en, this message translates to:
  /// **'On the other device, scan this code or type the six digits.'**
  String get showCodeHow;

  /// No description provided for @pairingCode.
  ///
  /// In en, this message translates to:
  /// **'Pairing QR code'**
  String get pairingCode;

  /// No description provided for @digitsSpoken.
  ///
  /// In en, this message translates to:
  /// **'Pairing digits: {digits}'**
  String digitsSpoken(String digits);

  /// No description provided for @digitsLocked.
  ///
  /// In en, this message translates to:
  /// **'The digits are off after too many wrong tries. The QR code still works. For new digits, choose New code.'**
  String get digitsLocked;

  /// No description provided for @codeExpires.
  ///
  /// In en, this message translates to:
  /// **'Expires in {time}'**
  String codeExpires(String time);

  /// No description provided for @codeFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t make a pairing code'**
  String get codeFailed;

  /// No description provided for @codeNeedsNetwork.
  ///
  /// In en, this message translates to:
  /// **'The code appears once this device is on a network.'**
  String get codeNeedsNetwork;

  /// No description provided for @newCode.
  ///
  /// In en, this message translates to:
  /// **'New code'**
  String get newCode;

  /// No description provided for @keepOpen.
  ///
  /// In en, this message translates to:
  /// **'Keep Zero-Link on screen here. Other devices can reach this one only while it is open.'**
  String get keepOpen;

  /// No description provided for @enterCodeHow.
  ///
  /// In en, this message translates to:
  /// **'Choose Show code on the other device, then pick it here.'**
  String get enterCodeHow;

  /// No description provided for @useAddress.
  ///
  /// In en, this message translates to:
  /// **'Not listed? Enter its address'**
  String get useAddress;

  /// No description provided for @useAddressHow.
  ///
  /// In en, this message translates to:
  /// **'Choose Show code on the other device, then type the address and digits it shows.'**
  String get useAddressHow;

  /// No description provided for @addressWithDigits.
  ///
  /// In en, this message translates to:
  /// **'If this device isn\'t listed on the other one, type this address there too:'**
  String get addressWithDigits;

  /// No description provided for @enterCodeHowWide.
  ///
  /// In en, this message translates to:
  /// **'Choose Show code on the other device, then pick it under Found nearby.'**
  String get enterCodeHowWide;

  /// No description provided for @typeDigitsFrom.
  ///
  /// In en, this message translates to:
  /// **'Type the six digits shown on {name}'**
  String typeDigitsFrom(String name);

  /// No description provided for @openShowCode.
  ///
  /// In en, this message translates to:
  /// **'If you see no digits there, choose Show code on that device.'**
  String get openShowCode;

  /// No description provided for @chooseOther.
  ///
  /// In en, this message translates to:
  /// **'Choose another device'**
  String get chooseOther;

  /// No description provided for @ipAddress.
  ///
  /// In en, this message translates to:
  /// **'Address (IP:port)'**
  String get ipAddress;

  /// No description provided for @ipAddressHint.
  ///
  /// In en, this message translates to:
  /// **'Shown with the digits on the other device'**
  String get ipAddressHint;

  /// No description provided for @ipAddressInvalid.
  ///
  /// In en, this message translates to:
  /// **'Type an address like 192.168.1.20:53124'**
  String get ipAddressInvalid;

  /// No description provided for @portMissing.
  ///
  /// In en, this message translates to:
  /// **'The port is missing. Add the colon and the number after it. Every device has its own.'**
  String get portMissing;

  /// No description provided for @sixDigits.
  ///
  /// In en, this message translates to:
  /// **'Six digits'**
  String get sixDigits;

  /// No description provided for @digitsMissing.
  ///
  /// In en, this message translates to:
  /// **'Type all six digits'**
  String get digitsMissing;

  /// No description provided for @connected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connected;

  /// No description provided for @connecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get connecting;

  /// No description provided for @nearby.
  ///
  /// In en, this message translates to:
  /// **'Nearby, not connected'**
  String get nearby;

  /// No description provided for @notFound.
  ///
  /// In en, this message translates to:
  /// **'Not found on this network'**
  String get notFound;

  /// No description provided for @connectsToUs.
  ///
  /// In en, this message translates to:
  /// **'Not connected. That device connects to this one.'**
  String get connectsToUs;

  /// No description provided for @measuring.
  ///
  /// In en, this message translates to:
  /// **'Measuring…'**
  String get measuring;

  /// No description provided for @roundTrip.
  ///
  /// In en, this message translates to:
  /// **'round trip'**
  String get roundTrip;

  /// No description provided for @roundTripSpoken.
  ///
  /// In en, this message translates to:
  /// **'Round trip {time} milliseconds'**
  String roundTripSpoken(String time);

  /// No description provided for @connect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// No description provided for @disconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// No description provided for @forget.
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get forget;

  /// No description provided for @forgetTitle.
  ///
  /// In en, this message translates to:
  /// **'Forget {name}?'**
  String forgetTitle(String name);

  /// No description provided for @forgetBody.
  ///
  /// In en, this message translates to:
  /// **'It will be disconnected. To connect again, pair with a new code.'**
  String get forgetBody;

  /// No description provided for @forgetFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t forget this device'**
  String get forgetFailed;

  /// No description provided for @wrongDigits.
  ///
  /// In en, this message translates to:
  /// **'Those digits are wrong. Check the other screen and type them again.'**
  String get wrongDigits;

  /// No description provided for @lockedThere.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong tries. Choose New code on the other device, then type the new digits.'**
  String get lockedThere;

  /// No description provided for @codeRefused.
  ///
  /// In en, this message translates to:
  /// **'This code was already used or has expired. Make a new code on the other device, then try again.'**
  String get codeRefused;

  /// No description provided for @unpairedThere.
  ///
  /// In en, this message translates to:
  /// **'The other device no longer knows this one. Pair them again with a new code.'**
  String get unpairedThere;

  /// No description provided for @versionMismatch.
  ///
  /// In en, this message translates to:
  /// **'The two devices run versions that can\'t work together. Update Zero-Link on both.'**
  String get versionMismatch;

  /// No description provided for @wrongDevice.
  ///
  /// In en, this message translates to:
  /// **'A different device answered at that address. Pair again with a new code.'**
  String get wrongDevice;

  /// No description provided for @unreachable.
  ///
  /// In en, this message translates to:
  /// **'The other device can\'t be reached from this network. Check these:'**
  String get unreachable;

  /// No description provided for @ownDevice.
  ///
  /// In en, this message translates to:
  /// **'That is this device. Use the code or address of the other one.'**
  String get ownDevice;

  /// No description provided for @noAddress.
  ///
  /// In en, this message translates to:
  /// **'This device doesn\'t know the other one\'s address. Open Zero-Link there so it can be found, or pair again.'**
  String get noAddress;

  /// No description provided for @notOpen.
  ///
  /// In en, this message translates to:
  /// **'Zero-Link is not open on the other device. Open it there, then try again.'**
  String get notOpen;

  /// No description provided for @cannotConnect.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect to the other device.'**
  String get cannotConnect;

  /// No description provided for @closedThere.
  ///
  /// In en, this message translates to:
  /// **'The other device closed the connection.'**
  String get closedThere;

  /// No description provided for @refusedThere.
  ///
  /// In en, this message translates to:
  /// **'The other device couldn\'t accept the connection. Try again.'**
  String get refusedThere;

  /// No description provided for @unpairedHere.
  ///
  /// In en, this message translates to:
  /// **'This device is no longer paired. Pair it again with a new code.'**
  String get unpairedHere;

  /// No description provided for @cannotHost.
  ///
  /// In en, this message translates to:
  /// **'This device couldn\'t start listening for connections.'**
  String get cannotHost;

  /// No description provided for @dataError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read or save Zero-Link\'s data on this device.'**
  String get dataError;

  /// No description provided for @linkFailed.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong: {reason}'**
  String linkFailed(String reason);

  /// No description provided for @noAnswer.
  ///
  /// In en, this message translates to:
  /// **'No answer from the other device. Check these:'**
  String get noAnswer;

  /// No description provided for @noAnswerOpen.
  ///
  /// In en, this message translates to:
  /// **'Zero-Link is open there, and on screen if it is a phone or tablet.'**
  String get noAnswerOpen;

  /// No description provided for @noAnswerFirewall.
  ///
  /// In en, this message translates to:
  /// **'If it runs Windows, its firewall allows Zero-Link. If not, the app there shows an Allow button.'**
  String get noAnswerFirewall;

  /// No description provided for @noAnswerWifi.
  ///
  /// In en, this message translates to:
  /// **'Both are on the same network, not a guest Wi-Fi.'**
  String get noAnswerWifi;

  /// No description provided for @localNetworkSetting.
  ///
  /// In en, this message translates to:
  /// **'In Settings, Privacy & Security, Local Network, Zero-Link is turned on.'**
  String get localNetworkSetting;

  /// No description provided for @notStarted.
  ///
  /// In en, this message translates to:
  /// **'Zero-Link is not running properly. Close it and open it again.'**
  String get notStarted;

  /// No description provided for @noAnswerVpn.
  ///
  /// In en, this message translates to:
  /// **'VPN is off on both.'**
  String get noAnswerVpn;

  /// No description provided for @scanHow.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at the code on the other device\'s screen.'**
  String get scanHow;

  /// No description provided for @notOurCode.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a Zero-Link code.'**
  String get notOurCode;

  /// No description provided for @enterInstead.
  ///
  /// In en, this message translates to:
  /// **'Enter the six digits instead'**
  String get enterInstead;

  /// No description provided for @scanInstead.
  ///
  /// In en, this message translates to:
  /// **'Scan with the camera'**
  String get scanInstead;

  /// No description provided for @pairing.
  ///
  /// In en, this message translates to:
  /// **'Pairing…'**
  String get pairing;

  /// No description provided for @pairFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t pair'**
  String get pairFailed;

  /// No description provided for @cameraDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera access is off'**
  String get cameraDenied;

  /// No description provided for @cameraDeniedBody.
  ///
  /// In en, this message translates to:
  /// **'Allow the camera for Zero-Link in this device\'s settings, or enter the six digits.'**
  String get cameraDeniedBody;

  /// No description provided for @cameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No camera available'**
  String get cameraUnavailable;

  /// No description provided for @cameraUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the six digits instead.'**
  String get cameraUnavailableBody;

  /// No description provided for @firewallBlocked.
  ///
  /// In en, this message translates to:
  /// **'Windows Firewall may block other devices from reaching this PC.'**
  String get firewallBlocked;

  /// No description provided for @firewallWhat.
  ///
  /// In en, this message translates to:
  /// **'Allow opens the firewall for this app only, on your local network only.'**
  String get firewallWhat;

  /// No description provided for @firewallAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get firewallAllow;

  /// No description provided for @firewallAsking.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Windows…'**
  String get firewallAsking;

  /// No description provided for @firewallAllowed.
  ///
  /// In en, this message translates to:
  /// **'Windows Firewall now allows Zero-Link. Other devices can reach this PC.'**
  String get firewallAllowed;

  /// No description provided for @firewallRefused.
  ///
  /// In en, this message translates to:
  /// **'Nothing was changed, so the firewall may still block this PC. Windows needs an administrator to approve it.'**
  String get firewallRefused;

  /// No description provided for @versionBeta.
  ///
  /// In en, this message translates to:
  /// **'Version {version} Beta'**
  String versionBeta(String version);

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String version(String version);

  /// No description provided for @versionDev.
  ///
  /// In en, this message translates to:
  /// **'Development build'**
  String get versionDev;

  /// No description provided for @checkUpdate.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkUpdate;

  /// No description provided for @checkingUpdate.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get checkingUpdate;

  /// No description provided for @upToDate.
  ///
  /// In en, this message translates to:
  /// **'You have the latest version'**
  String get upToDate;

  /// No description provided for @updateFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check for updates'**
  String get updateFailed;

  /// No description provided for @updateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Zero-Link {version} is available'**
  String updateAvailable(String version);

  /// No description provided for @viewRelease.
  ///
  /// In en, this message translates to:
  /// **'View release'**
  String get viewRelease;

  /// No description provided for @openFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the browser'**
  String get openFailed;

  /// No description provided for @licences.
  ///
  /// In en, this message translates to:
  /// **'Licences'**
  String get licences;

  /// No description provided for @devices.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get devices;

  /// No description provided for @hosts.
  ///
  /// In en, this message translates to:
  /// **'Hosts'**
  String get hosts;

  /// No description provided for @files.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get files;

  /// No description provided for @forwarding.
  ///
  /// In en, this message translates to:
  /// **'Port forwarding'**
  String get forwarding;

  /// No description provided for @snippets.
  ///
  /// In en, this message translates to:
  /// **'Snippets'**
  String get snippets;

  /// No description provided for @keychain.
  ///
  /// In en, this message translates to:
  /// **'Keychain'**
  String get keychain;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @more.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @paletteHint.
  ///
  /// In en, this message translates to:
  /// **'Search devices, settings and actions'**
  String get paletteHint;

  /// No description provided for @paletteHintSsh.
  ///
  /// In en, this message translates to:
  /// **'Search, or type user@host to connect'**
  String get paletteHintSsh;

  /// No description provided for @nothingFound.
  ///
  /// In en, this message translates to:
  /// **'Nothing found'**
  String get nothingFound;

  /// No description provided for @goTo.
  ///
  /// In en, this message translates to:
  /// **'Go to'**
  String get goTo;

  /// No description provided for @connectTo.
  ///
  /// In en, this message translates to:
  /// **'Connect to {target}'**
  String connectTo(String target);

  /// No description provided for @closeSession.
  ///
  /// In en, this message translates to:
  /// **'Close {name}'**
  String closeSession(String name);

  /// No description provided for @notConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get notConnected;

  /// No description provided for @connectFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect'**
  String get connectFailed;

  /// No description provided for @hostSearch.
  ///
  /// In en, this message translates to:
  /// **'Find a host or type user@host'**
  String get hostSearch;

  /// No description provided for @hostPressEnter.
  ///
  /// In en, this message translates to:
  /// **'Press Enter to connect.'**
  String get hostPressEnter;

  /// No description provided for @newHost.
  ///
  /// In en, this message translates to:
  /// **'New host'**
  String get newHost;

  /// No description provided for @groups.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get groups;

  /// No description provided for @hostCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 host} other{{count} hosts}}'**
  String hostCount(int count);

  /// No description provided for @sessionCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 session} other{{count} sessions}}'**
  String sessionCount(int count);

  /// No description provided for @hostsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No hosts yet. A host is any server you reach over SSH. Save it once, then open it with one tap.'**
  String get hostsEmpty;

  /// No description provided for @filesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Open a host to browse its files and copy them to and from this device.'**
  String get filesEmpty;

  /// No description provided for @forwardingEmpty.
  ///
  /// In en, this message translates to:
  /// **'No forwards yet. A forward makes a port on one machine reachable from the other, through SSH.'**
  String get forwardingEmpty;

  /// No description provided for @snippetsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No snippets yet. Save a command you use often, then run it on any host.'**
  String get snippetsEmpty;

  /// No description provided for @keychainEmpty.
  ///
  /// In en, this message translates to:
  /// **'No keys yet. Keys and passwords you save here are encrypted and never shown again.'**
  String get keychainEmpty;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @likeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get likeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @permissionsTitle.
  ///
  /// In en, this message translates to:
  /// **'What {name} may do here'**
  String permissionsTitle(String name);

  /// No description provided for @permissionsHow.
  ///
  /// In en, this message translates to:
  /// **'Turn on only what you need. Turning one off stops it at once.'**
  String get permissionsHow;

  /// No description provided for @permissionNotSaved.
  ///
  /// In en, this message translates to:
  /// **'This works now, but couldn\'t be saved. It will be back as it was after a restart.'**
  String get permissionNotSaved;

  /// No description provided for @viewTitle.
  ///
  /// In en, this message translates to:
  /// **'See this screen'**
  String get viewTitle;

  /// No description provided for @viewWhat.
  ///
  /// In en, this message translates to:
  /// **'Everything on it, including messages and passwords that appear.'**
  String get viewWhat;

  /// No description provided for @controlTitle.
  ///
  /// In en, this message translates to:
  /// **'Control this device'**
  String get controlTitle;

  /// No description provided for @controlWhat.
  ///
  /// In en, this message translates to:
  /// **'Move the mouse and type, as if sitting in front of it.'**
  String get controlWhat;

  /// No description provided for @terminalTitle.
  ///
  /// In en, this message translates to:
  /// **'Open a terminal'**
  String get terminalTitle;

  /// No description provided for @terminalWhat.
  ///
  /// In en, this message translates to:
  /// **'Run any command with your account, without asking you.'**
  String get terminalWhat;

  /// No description provided for @filesTitle.
  ///
  /// In en, this message translates to:
  /// **'Use files'**
  String get filesTitle;

  /// No description provided for @filesWhat.
  ///
  /// In en, this message translates to:
  /// **'Read, change and delete any file your account can.'**
  String get filesWhat;

  /// No description provided for @forwardTitle.
  ///
  /// In en, this message translates to:
  /// **'Reach the network from here'**
  String get forwardTitle;

  /// No description provided for @forwardWhat.
  ///
  /// In en, this message translates to:
  /// **'Connect to services on this device and on networks it can reach.'**
  String get forwardWhat;

  /// No description provided for @allowsYou.
  ///
  /// In en, this message translates to:
  /// **'{name} lets this device: {what}'**
  String allowsYou(String name, String what);

  /// No description provided for @allowsNothing.
  ///
  /// In en, this message translates to:
  /// **'{name} has not turned on anything for this device yet.'**
  String allowsNothing(String name);

  /// No description provided for @mayView.
  ///
  /// In en, this message translates to:
  /// **'see its screen'**
  String get mayView;

  /// No description provided for @mayControl.
  ///
  /// In en, this message translates to:
  /// **'control it'**
  String get mayControl;

  /// No description provided for @mayTerminal.
  ///
  /// In en, this message translates to:
  /// **'open a terminal'**
  String get mayTerminal;

  /// No description provided for @mayFiles.
  ///
  /// In en, this message translates to:
  /// **'use its files'**
  String get mayFiles;

  /// No description provided for @mayForward.
  ///
  /// In en, this message translates to:
  /// **'reach its network'**
  String get mayForward;
}

class _L10nDelegate extends LocalizationsDelegate<L10n> {
  const _L10nDelegate();

  @override
  Future<L10n> load(Locale locale) {
    return SynchronousFuture<L10n>(lookupL10n(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'th'].contains(locale.languageCode);

  @override
  bool shouldReload(_L10nDelegate old) => false;
}

L10n lookupL10n(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return L10nEn();
    case 'th':
      return L10nTh();
  }

  throw FlutterError(
    'L10n.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
