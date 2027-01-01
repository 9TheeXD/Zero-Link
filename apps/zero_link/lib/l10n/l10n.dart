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
  /// **'Zero Link couldn\'t start'**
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

  /// No description provided for @renameDevice.
  ///
  /// In en, this message translates to:
  /// **'Name this device'**
  String get renameDevice;

  /// No description provided for @renameDeviceHow.
  ///
  /// In en, this message translates to:
  /// **'Your other devices see this name. Leave it empty to use the system\'s.'**
  String get renameDeviceHow;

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
  /// **'Looking for devices with Zero Link open on this network…'**
  String get searching;

  /// No description provided for @searchNone.
  ///
  /// In en, this message translates to:
  /// **'Other devices with Zero Link open on this network show up here.'**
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

  /// No description provided for @pairLink.
  ///
  /// In en, this message translates to:
  /// **'Pair with {name}?'**
  String pairLink(String name);

  /// No description provided for @pairLinkOnly.
  ///
  /// In en, this message translates to:
  /// **'Only go on if you just scanned the code on that device yourself.'**
  String get pairLinkOnly;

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
  /// **'Keep Zero Link on screen here. Other devices can reach this one only while it is open.'**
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
  /// **'The two devices run versions that can\'t work together. Update Zero Link on both.'**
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
  /// **'This device doesn\'t know the other one\'s address. Open Zero Link there so it can be found, or pair again.'**
  String get noAddress;

  /// No description provided for @notOpen.
  ///
  /// In en, this message translates to:
  /// **'Zero Link is not open on the other device. Open it there, then try again.'**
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
  /// **'Couldn\'t read or save Zero Link\'s data on this device.'**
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
  /// **'Zero Link is open there, and on screen if it is a phone or tablet.'**
  String get noAnswerOpen;

  /// No description provided for @noAnswerFirewall.
  ///
  /// In en, this message translates to:
  /// **'If it runs Windows, its firewall allows Zero Link. If not, the app there shows an Allow button.'**
  String get noAnswerFirewall;

  /// No description provided for @noAnswerWifi.
  ///
  /// In en, this message translates to:
  /// **'Both are on the same network, not a guest Wi-Fi.'**
  String get noAnswerWifi;

  /// No description provided for @localNetworkSetting.
  ///
  /// In en, this message translates to:
  /// **'In Settings, Privacy & Security, Local Network, Zero Link is turned on.'**
  String get localNetworkSetting;

  /// No description provided for @notStarted.
  ///
  /// In en, this message translates to:
  /// **'Zero Link is not running properly. Close it and open it again.'**
  String get notStarted;

  /// No description provided for @noAnswerVpn.
  ///
  /// In en, this message translates to:
  /// **'VPN is off on both.'**
  String get noAnswerVpn;

  /// No description provided for @noAnswerOutside.
  ///
  /// In en, this message translates to:
  /// **'The other device does not answer over the internet. It may be off, or the address of its home has changed. Then link once more at home, or use a VPN such as Tailscale or WireGuard.'**
  String get noAnswerOutside;

  /// No description provided for @wayCable.
  ///
  /// In en, this message translates to:
  /// **'USB cable'**
  String get wayCable;

  /// No description provided for @wayNetwork.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi / LAN'**
  String get wayNetwork;

  /// No description provided for @wayInternet.
  ///
  /// In en, this message translates to:
  /// **'Internet'**
  String get wayInternet;

  /// No description provided for @cableGuide.
  ///
  /// In en, this message translates to:
  /// **'Guide, also for an iPad without mobile data'**
  String get cableGuide;

  /// No description provided for @cableHow.
  ///
  /// In en, this message translates to:
  /// **'Links a computer and a phone or tablet by cable, faster and steadier than Wi-Fi.\n\n1. Plug in the cable and unlock the phone.\n2. Android: look for “USB tethering” in its settings and turn it on.\niPhone and iPad: turn on Personal Hotspot and tap Trust for this computer. Windows needs the Apple Devices app or iTunes.\n3. Open Zero Link on both and connect. If they are linked over Wi-Fi, disconnect first.\n\nThe computer may use the phone\'s internet meanwhile. To avoid the cost, keep Android on Wi-Fi or turn its mobile data off.'**
  String get cableHow;

  /// No description provided for @outsideTitle.
  ///
  /// In en, this message translates to:
  /// **'Links from outside'**
  String get outsideTitle;

  /// No description provided for @outsideHow.
  ///
  /// In en, this message translates to:
  /// **'Lets paired devices link to this one over the internet while Zero Link is open. It asks the router to open one port, and closes it afterwards. After turning this on, link once at home, so that the other device knows the way back.'**
  String get outsideHow;

  /// No description provided for @outsideLooking.
  ///
  /// In en, this message translates to:
  /// **'Asking the router…'**
  String get outsideLooking;

  /// No description provided for @outsideOpen.
  ///
  /// In en, this message translates to:
  /// **'Ready. If the address of this home changes, link once more at home.'**
  String get outsideOpen;

  /// No description provided for @outsideOnlyIpv6.
  ///
  /// In en, this message translates to:
  /// **'Works only from places with IPv6, and if the router lets it in. If it does not, use a VPN such as Tailscale or WireGuard.'**
  String get outsideOnlyIpv6;

  /// No description provided for @outsideShared.
  ///
  /// In en, this message translates to:
  /// **'Direct links from outside cannot work: this connection has no address of its own on the internet (CGNAT, or a second router). Use a VPN such as Tailscale or WireGuard on both devices, then link once at home.'**
  String get outsideShared;

  /// No description provided for @outsideClosed.
  ///
  /// In en, this message translates to:
  /// **'The router opens no port. Try turning on UPnP in its settings, or use a VPN such as Tailscale or WireGuard on both devices, then link once at home.'**
  String get outsideClosed;

  /// No description provided for @outsideFirewall.
  ///
  /// In en, this message translates to:
  /// **'Windows Firewall still keeps devices from outside away.'**
  String get outsideFirewall;

  /// No description provided for @outsideFirewallLeft.
  ///
  /// In en, this message translates to:
  /// **'Windows Firewall still lets devices from outside in.'**
  String get outsideFirewallLeft;

  /// No description provided for @outsideFirewallFix.
  ///
  /// In en, this message translates to:
  /// **'Change it in Windows'**
  String get outsideFirewallFix;

  /// No description provided for @checkOutsideWhat.
  ///
  /// In en, this message translates to:
  /// **'Paired devices link to this one from other networks.'**
  String get checkOutsideWhat;

  /// No description provided for @scanHow.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at the code on the other device\'s screen.'**
  String get scanHow;

  /// No description provided for @notOurCode.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a Zero Link code.'**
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
  /// **'Allow the camera for Zero Link in this device\'s settings, or enter the six digits.'**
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
  /// **'Windows Firewall now allows Zero Link. Other devices can reach this PC.'**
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

  /// No description provided for @updateNow.
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get updateNow;

  /// No description provided for @updateDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading {percent}%'**
  String updateDownloading(int percent);

  /// No description provided for @updateInstallFailed.
  ///
  /// In en, this message translates to:
  /// **'The update couldn\'t be installed. You can download it from the release page.'**
  String get updateInstallFailed;

  /// No description provided for @updateDeclined.
  ///
  /// In en, this message translates to:
  /// **'Setup did not start. Windows needs your permission to install the update.'**
  String get updateDeclined;

  /// No description provided for @updateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Zero Link {version} is available'**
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
  /// **'Servers'**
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
  /// **'Saved commands'**
  String get snippets;

  /// No description provided for @keychain.
  ///
  /// In en, this message translates to:
  /// **'Keys'**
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
  /// **'Find a server or type user@host'**
  String get hostSearch;

  /// No description provided for @hostPressEnter.
  ///
  /// In en, this message translates to:
  /// **'Press Enter to connect.'**
  String get hostPressEnter;

  /// No description provided for @newHost.
  ///
  /// In en, this message translates to:
  /// **'New server'**
  String get newHost;

  /// No description provided for @groups.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get groups;

  /// No description provided for @hostCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 server} other{{count} servers}}'**
  String hostCount(int count);

  /// No description provided for @sessionCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 session} other{{count} sessions}}'**
  String sessionCount(int count);

  /// No description provided for @hostsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No servers yet. Save one, and the next time a tap opens it.'**
  String get hostsEmpty;

  /// No description provided for @filesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Browse and copy files on a server or a linked device.'**
  String get filesEmpty;

  /// No description provided for @forwardingEmpty.
  ///
  /// In en, this message translates to:
  /// **'Reach a database, a web page or anything else behind a server as if it ran on this device.'**
  String get forwardingEmpty;

  /// No description provided for @snippetsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Save a command you use often, then send it to any open terminal.'**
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

  /// No description provided for @checkDevice.
  ///
  /// In en, this message translates to:
  /// **'Check this device'**
  String get checkDevice;

  /// No description provided for @checkDeviceHow.
  ///
  /// In en, this message translates to:
  /// **'What the features need from this device\'s system, and whether it is there.'**
  String get checkDeviceHow;

  /// No description provided for @checkNow.
  ///
  /// In en, this message translates to:
  /// **'Check now'**
  String get checkNow;

  /// No description provided for @checkLooking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get checkLooking;

  /// No description provided for @checkReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get checkReady;

  /// No description provided for @checkMissing.
  ///
  /// In en, this message translates to:
  /// **'Not ready'**
  String get checkMissing;

  /// No description provided for @checkUnknown.
  ///
  /// In en, this message translates to:
  /// **'The system does not say'**
  String get checkUnknown;

  /// No description provided for @checkPage.
  ///
  /// In en, this message translates to:
  /// **'Open official page'**
  String get checkPage;

  /// No description provided for @checkSystemBrings.
  ///
  /// In en, this message translates to:
  /// **'It has to fit your system, so it comes from there, where its name can differ. Still not ready? Sign in to this PC again.'**
  String get checkSystemBrings;

  /// No description provided for @checkOpen.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get checkOpen;

  /// No description provided for @checkInstall.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get checkInstall;

  /// No description provided for @checkFailed.
  ///
  /// In en, this message translates to:
  /// **'That did not work: {error}'**
  String checkFailed(String error);

  /// No description provided for @checkNeeds.
  ///
  /// In en, this message translates to:
  /// **'Needs: {names}'**
  String checkNeeds(String names);

  /// No description provided for @checkFirewall.
  ///
  /// In en, this message translates to:
  /// **'Firewall'**
  String get checkFirewall;

  /// No description provided for @checkFirewallWhat.
  ///
  /// In en, this message translates to:
  /// **'Lets your other devices on this network reach this PC.'**
  String get checkFirewallWhat;

  /// No description provided for @checkExtraWhat.
  ///
  /// In en, this message translates to:
  /// **'The driver that gives this PC more displays. Only needed when you want one.'**
  String get checkExtraWhat;

  /// No description provided for @checkScreen.
  ///
  /// In en, this message translates to:
  /// **'Share this screen'**
  String get checkScreen;

  /// No description provided for @checkScreenWhat.
  ///
  /// In en, this message translates to:
  /// **'The screen sharing of your desktop (its portal) and PipeWire, which bring the picture.'**
  String get checkScreenWhat;

  /// No description provided for @checkScreenWayland.
  ///
  /// In en, this message translates to:
  /// **'Works on a Wayland desktop only, and this is another one.'**
  String get checkScreenWayland;

  /// No description provided for @checkControl.
  ///
  /// In en, this message translates to:
  /// **'Be controlled'**
  String get checkControl;

  /// No description provided for @checkInputWhat.
  ///
  /// In en, this message translates to:
  /// **'Access to uinput, the virtual keyboard and mouse that devices you allow use here.'**
  String get checkInputWhat;

  /// No description provided for @checkServiceWhat.
  ///
  /// In en, this message translates to:
  /// **'The accessibility service of Zero Link, which taps and types for devices you allow.'**
  String get checkServiceWhat;

  /// No description provided for @checkCodecs.
  ///
  /// In en, this message translates to:
  /// **'Video codecs'**
  String get checkCodecs;

  /// No description provided for @checkCodecsWhat.
  ///
  /// In en, this message translates to:
  /// **'The H.264 plugins of GStreamer, to see other screens and to share this one.'**
  String get checkCodecsWhat;

  /// No description provided for @checkSecrets.
  ///
  /// In en, this message translates to:
  /// **'Keyring'**
  String get checkSecrets;

  /// No description provided for @checkSecretsWhat.
  ///
  /// In en, this message translates to:
  /// **'A program such as GNOME Keyring or KWallet, which keeps SSH passwords and keys safe.'**
  String get checkSecretsWhat;

  /// No description provided for @checkNotices.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get checkNotices;

  /// No description provided for @checkNoticesWhat.
  ///
  /// In en, this message translates to:
  /// **'Say that links go on in the background, and that files wait for your answer.'**
  String get checkNoticesWhat;

  /// No description provided for @checkBattery.
  ///
  /// In en, this message translates to:
  /// **'Keep running in the background'**
  String get checkBattery;

  /// No description provided for @checkBatteryWhat.
  ///
  /// In en, this message translates to:
  /// **'Optional: so that Android does not end the links once Zero Link has been in the background for long.'**
  String get checkBatteryWhat;

  /// No description provided for @checkBatteryHow.
  ///
  /// In en, this message translates to:
  /// **'On the page that opens, tap “Battery” and choose “Unrestricted”. If your phone has a list for auto-start or for sleeping apps, allow Zero Link there, too. It uses a little more battery.'**
  String get checkBatteryHow;

  /// No description provided for @checkCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get checkCamera;

  /// No description provided for @checkCameraWhat.
  ///
  /// In en, this message translates to:
  /// **'Scans the code to pair, and is the camera of a computer that you allow.'**
  String get checkCameraWhat;

  /// No description provided for @checkSound.
  ///
  /// In en, this message translates to:
  /// **'Sound of this device'**
  String get checkSound;

  /// No description provided for @checkSoundWhat.
  ///
  /// In en, this message translates to:
  /// **'For devices that view this screen. Android calls it the microphone, which is on only for a computer that you allow to use it.'**
  String get checkSoundWhat;

  /// No description provided for @checkLocal.
  ///
  /// In en, this message translates to:
  /// **'Local network'**
  String get checkLocal;

  /// No description provided for @checkLocalWhat.
  ///
  /// In en, this message translates to:
  /// **'Finds and reaches your other devices.'**
  String get checkLocalWhat;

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

  /// No description provided for @themeBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get themeBlack;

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
  /// **'Everything on it, even messages and passwords, and its sound.'**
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

  /// No description provided for @viewWhatPhone.
  ///
  /// In en, this message translates to:
  /// **'Everything on it, including messages and passwords that appear, and what apps play (Android 10 and later). Android asks you when someone starts to look, and only while Zero Link is open here. It also asks to record audio: that is for this sound, the microphone stays off.'**
  String get viewWhatPhone;

  /// No description provided for @controlWhatPhone.
  ///
  /// In en, this message translates to:
  /// **'Tap, swipe and type, as if holding it.'**
  String get controlWhatPhone;

  /// No description provided for @controlSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'One more step: Android has to allow it'**
  String get controlSetupTitle;

  /// No description provided for @controlSetupWhat.
  ///
  /// In en, this message translates to:
  /// **'Android calls this an accessibility service. It is a broad permission: an app that has it can read the screen, tap and type anywhere. Zero Link uses it only for the taps, swipes and text of devices you allow to control this one, and reads only the text field it types into. Without it, they can still see the screen but not touch it.\n\nIn the settings, choose Zero Link (it may be under “Downloaded apps”) and turn it on.'**
  String get controlSetupWhat;

  /// No description provided for @controlSetupOpen.
  ///
  /// In en, this message translates to:
  /// **'Open Android\'s settings'**
  String get controlSetupOpen;

  /// No description provided for @controlRestricted.
  ///
  /// In en, this message translates to:
  /// **'Does Android say “Restricted setting”? It does that with apps from outside the Play Store. Open App info, tap ⋮ in the corner, choose “Allow restricted settings”, then turn Zero Link on again.'**
  String get controlRestricted;

  /// No description provided for @openAppInfo.
  ///
  /// In en, this message translates to:
  /// **'Open App info'**
  String get openAppInfo;

  /// No description provided for @stayConnected.
  ///
  /// In en, this message translates to:
  /// **'Stay connected in the background'**
  String get stayConnected;

  /// No description provided for @stayConnectedHow.
  ///
  /// In en, this message translates to:
  /// **'Links go on when you leave the app or turn off the screen, and a silent notification says so. This uses some battery. Swiping the app away ends them.'**
  String get stayConnectedHow;

  /// No description provided for @inTray.
  ///
  /// In en, this message translates to:
  /// **'Stays open in the tray'**
  String get inTray;

  /// No description provided for @inTrayHow.
  ///
  /// In en, this message translates to:
  /// **'Closing the window leaves Zero Link running next to the clock, so links stay up. To end it, choose “Quit” from the menu of its icon there.'**
  String get inTrayHow;

  /// No description provided for @quit.
  ///
  /// In en, this message translates to:
  /// **'Quit'**
  String get quit;

  /// No description provided for @linksChannel.
  ///
  /// In en, this message translates to:
  /// **'Links'**
  String get linksChannel;

  /// No description provided for @linkedTo.
  ///
  /// In en, this message translates to:
  /// **'Linked to {names}'**
  String linkedTo(String names);

  /// No description provided for @linkedToHow.
  ///
  /// In en, this message translates to:
  /// **'The link goes on in the background.'**
  String get linkedToHow;

  /// No description provided for @seenBy.
  ///
  /// In en, this message translates to:
  /// **'{name} sees this screen'**
  String seenBy(String name);

  /// No description provided for @controlledBy.
  ///
  /// In en, this message translates to:
  /// **'{name} sees this screen and may control it'**
  String controlledBy(String name);

  /// No description provided for @lookingFor.
  ///
  /// In en, this message translates to:
  /// **'Looking for {names}'**
  String lookingFor(String names);

  /// No description provided for @lookingForHow.
  ///
  /// In en, this message translates to:
  /// **'The link was lost. Zero Link keeps trying for 5 minutes.'**
  String get lookingForHow;

  /// No description provided for @stopSharing.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing'**
  String get stopSharing;

  /// No description provided for @terminalTitle.
  ///
  /// In en, this message translates to:
  /// **'Open a terminal'**
  String get terminalTitle;

  /// No description provided for @terminalWhat.
  ///
  /// In en, this message translates to:
  /// **'Run any command and open any program with your account, without asking you.'**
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

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @paste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get paste;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get next;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @saveAndConnect.
  ///
  /// In en, this message translates to:
  /// **'Save and connect'**
  String get saveAndConnect;

  /// No description provided for @saveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save this on the device. Nothing was changed.'**
  String get saveFailed;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @moveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get moveUp;

  /// No description provided for @none.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get none;

  /// No description provided for @name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get name;

  /// No description provided for @nameOptional.
  ///
  /// In en, this message translates to:
  /// **'Name (optional)'**
  String get nameOptional;

  /// No description provided for @nameMissing.
  ///
  /// In en, this message translates to:
  /// **'Type a name'**
  String get nameMissing;

  /// No description provided for @newGroup.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get newGroup;

  /// No description provided for @editHost.
  ///
  /// In en, this message translates to:
  /// **'Edit server'**
  String get editHost;

  /// No description provided for @editGroup.
  ///
  /// In en, this message translates to:
  /// **'Edit group'**
  String get editGroup;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit {name}'**
  String edit(String name);

  /// No description provided for @group.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get group;

  /// No description provided for @groupHow.
  ///
  /// In en, this message translates to:
  /// **'Set something here once, and every server in the group uses it unless it has its own.'**
  String get groupHow;

  /// No description provided for @hostAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get hostAddress;

  /// No description provided for @hostAddressNext.
  ///
  /// In en, this message translates to:
  /// **'Address {number}'**
  String hostAddressNext(String number);

  /// No description provided for @hostAddressHint.
  ///
  /// In en, this message translates to:
  /// **'A name or IP address. Add :port if it is not 22.'**
  String get hostAddressHint;

  /// No description provided for @hostAddressInvalid.
  ///
  /// In en, this message translates to:
  /// **'Type an address like server.example.com or 10.0.0.5:2222'**
  String get hostAddressInvalid;

  /// No description provided for @addAddress.
  ///
  /// In en, this message translates to:
  /// **'Add another address to try'**
  String get addAddress;

  /// No description provided for @userName.
  ///
  /// In en, this message translates to:
  /// **'User name'**
  String get userName;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @passwordSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved. Type to replace it.'**
  String get passwordSaved;

  /// No description provided for @passwordGoes.
  ///
  /// In en, this message translates to:
  /// **'Will be removed when you save.'**
  String get passwordGoes;

  /// No description provided for @passwordRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove the saved password'**
  String get passwordRemove;

  /// No description provided for @passwordHidden.
  ///
  /// In en, this message translates to:
  /// **'saved'**
  String get passwordHidden;

  /// No description provided for @passwordAsked.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to be asked when connecting.'**
  String get passwordAsked;

  /// No description provided for @inheritedFrom.
  ///
  /// In en, this message translates to:
  /// **'From {group}: {value}'**
  String inheritedFrom(String group, String value);

  /// No description provided for @key.
  ///
  /// In en, this message translates to:
  /// **'Key'**
  String get key;

  /// No description provided for @tags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tags;

  /// No description provided for @tagsHow.
  ///
  /// In en, this message translates to:
  /// **'Separate them with commas'**
  String get tagsHow;

  /// No description provided for @moreSettings.
  ///
  /// In en, this message translates to:
  /// **'More settings'**
  String get moreSettings;

  /// No description provided for @jump.
  ///
  /// In en, this message translates to:
  /// **'Go through another server'**
  String get jump;

  /// No description provided for @jumpHow.
  ///
  /// In en, this message translates to:
  /// **'For servers you can only reach from another one.'**
  String get jumpHow;

  /// No description provided for @jumpNext.
  ///
  /// In en, this message translates to:
  /// **'And then through'**
  String get jumpNext;

  /// No description provided for @jumpStep.
  ///
  /// In en, this message translates to:
  /// **'{number}. {name}'**
  String jumpStep(String number, String name);

  /// No description provided for @proxy.
  ///
  /// In en, this message translates to:
  /// **'Proxy'**
  String get proxy;

  /// No description provided for @proxyAddress.
  ///
  /// In en, this message translates to:
  /// **'Proxy address (host:port)'**
  String get proxyAddress;

  /// No description provided for @startup.
  ///
  /// In en, this message translates to:
  /// **'Run after connecting'**
  String get startup;

  /// No description provided for @startupHow.
  ///
  /// In en, this message translates to:
  /// **'For example: cd /srv/app'**
  String get startupHow;

  /// No description provided for @keeper.
  ///
  /// In en, this message translates to:
  /// **'Keep programs running'**
  String get keeper;

  /// No description provided for @keeperHow.
  ///
  /// In en, this message translates to:
  /// **'If the connection drops, tmux or screen on the server keeps your programs alive. Zero Link uses them only if they are already there.'**
  String get keeperHow;

  /// No description provided for @keeperAuto.
  ///
  /// In en, this message translates to:
  /// **'Whichever is there'**
  String get keeperAuto;

  /// No description provided for @deleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String deleteTitle(String name);

  /// No description provided for @deleteHostBody.
  ///
  /// In en, this message translates to:
  /// **'Its saved password goes too. Nothing changes on the server.'**
  String get deleteHostBody;

  /// No description provided for @deleteGroupBody.
  ///
  /// In en, this message translates to:
  /// **'The servers in it stay and move one level up. They lose what this group set for them.'**
  String get deleteGroupBody;

  /// No description provided for @sessions.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get sessions;

  /// No description provided for @newSession.
  ///
  /// In en, this message translates to:
  /// **'New session'**
  String get newSession;

  /// No description provided for @split.
  ///
  /// In en, this message translates to:
  /// **'Split the view'**
  String get split;

  /// No description provided for @splitNew.
  ///
  /// In en, this message translates to:
  /// **'New session on {name}'**
  String splitNew(String name);

  /// No description provided for @needsYou.
  ///
  /// In en, this message translates to:
  /// **'Waiting for you'**
  String get needsYou;

  /// No description provided for @reconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get reconnect;

  /// No description provided for @reconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting'**
  String get reconnecting;

  /// No description provided for @tryNow.
  ///
  /// In en, this message translates to:
  /// **'Try now'**
  String get tryNow;

  /// No description provided for @sshConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to {address}…'**
  String sshConnecting(String address);

  /// No description provided for @sshConnectingVia.
  ///
  /// In en, this message translates to:
  /// **'Connecting to {address} through {hosts}…'**
  String sshConnectingVia(String address, String hosts);

  /// No description provided for @sshReconnectingNow.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting, try {count}…'**
  String sshReconnectingNow(int count);

  /// No description provided for @sshReconnectingIn.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting, try {count}, in {seconds} s'**
  String sshReconnectingIn(int count, int seconds);

  /// No description provided for @sshEnded.
  ///
  /// In en, this message translates to:
  /// **'Session ended'**
  String get sshEnded;

  /// No description provided for @sshEndedCode.
  ///
  /// In en, this message translates to:
  /// **'Session ended with code {code}'**
  String sshEndedCode(String code);

  /// No description provided for @sshAsks.
  ///
  /// In en, this message translates to:
  /// **'The server asks'**
  String get sshAsks;

  /// No description provided for @sshWrong.
  ///
  /// In en, this message translates to:
  /// **'The server did not accept that password or answer. Try again.'**
  String get sshWrong;

  /// No description provided for @sshNoAddress.
  ///
  /// In en, this message translates to:
  /// **'No address was found for this name. Check the spelling and your network.'**
  String get sshNoAddress;

  /// No description provided for @sshNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'The server does not answer. It may be off, or a firewall may be in the way.'**
  String get sshNoAnswer;

  /// No description provided for @sshNotListening.
  ///
  /// In en, this message translates to:
  /// **'That machine answers, but nothing listens for SSH at this port.'**
  String get sshNotListening;

  /// No description provided for @sshCannotConnect.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect to the server.'**
  String get sshCannotConnect;

  /// No description provided for @sshLoginRefused.
  ///
  /// In en, this message translates to:
  /// **'The server refused the login. Check the user name and the password or key.'**
  String get sshLoginRefused;

  /// No description provided for @sshClosed.
  ///
  /// In en, this message translates to:
  /// **'The server closed the connection.'**
  String get sshClosed;

  /// No description provided for @sshBadKey.
  ///
  /// In en, this message translates to:
  /// **'This file isn\'t a private key Zero Link can read.'**
  String get sshBadKey;

  /// No description provided for @sshKeyLocked.
  ///
  /// In en, this message translates to:
  /// **'This key needs its passphrase.'**
  String get sshKeyLocked;

  /// No description provided for @sshBadPassphrase.
  ///
  /// In en, this message translates to:
  /// **'The passphrase of this key is wrong.'**
  String get sshBadPassphrase;

  /// No description provided for @trustNew.
  ///
  /// In en, this message translates to:
  /// **'First connection to {address}'**
  String trustNew(String address);

  /// No description provided for @trustNewWhy.
  ///
  /// In en, this message translates to:
  /// **'Compare this fingerprint with the one from whoever runs the server. If they match, you are talking to the right machine.'**
  String get trustNewWhy;

  /// No description provided for @trustKey.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint'**
  String get trustKey;

  /// No description provided for @trustAccept.
  ///
  /// In en, this message translates to:
  /// **'Trust and connect'**
  String get trustAccept;

  /// No description provided for @trustChanged.
  ///
  /// In en, this message translates to:
  /// **'The key of {address} has changed'**
  String trustChanged(String address);

  /// No description provided for @trustChangedWhy.
  ///
  /// In en, this message translates to:
  /// **'This happens when a server is reinstalled. It also happens when someone is in between, reading what you type. Ask whoever runs the server before you go on.'**
  String get trustChangedWhy;

  /// No description provided for @trustBefore.
  ///
  /// In en, this message translates to:
  /// **'Known until now'**
  String get trustBefore;

  /// No description provided for @trustNow.
  ///
  /// In en, this message translates to:
  /// **'Shown now'**
  String get trustNow;

  /// No description provided for @trustRefuse.
  ///
  /// In en, this message translates to:
  /// **'Don\'t connect'**
  String get trustRefuse;

  /// No description provided for @trustReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace the key and connect'**
  String get trustReplace;

  /// No description provided for @resumedPartial.
  ///
  /// In en, this message translates to:
  /// **'Reconnected. Programs kept running, but some output in between is missing.'**
  String get resumedPartial;

  /// No description provided for @resumedIn.
  ///
  /// In en, this message translates to:
  /// **'Reconnected. {keeper} kept your programs running.'**
  String resumedIn(String keeper);

  /// No description provided for @resumedNone.
  ///
  /// In en, this message translates to:
  /// **'Reconnected with a new shell. Programs that were running have ended.'**
  String get resumedNone;

  /// No description provided for @pasteTitle.
  ///
  /// In en, this message translates to:
  /// **'Paste this?'**
  String get pasteTitle;

  /// No description provided for @pasteLines.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{Paste {count} lines?}}'**
  String pasteLines(int count);

  /// No description provided for @pasteBody.
  ///
  /// In en, this message translates to:
  /// **'Every line may run as a command the moment it is pasted.'**
  String get pasteBody;

  /// No description provided for @pasteHidden.
  ///
  /// In en, this message translates to:
  /// **'It has hidden control characters, marked below. They will be left out.'**
  String get pasteHidden;

  /// No description provided for @selectAllText.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAllText;

  /// No description provided for @selectText.
  ///
  /// In en, this message translates to:
  /// **'Select text'**
  String get selectText;

  /// No description provided for @selectHow.
  ///
  /// In en, this message translates to:
  /// **'Drag over the text to select it'**
  String get selectHow;

  /// No description provided for @textSize.
  ///
  /// In en, this message translates to:
  /// **'Text size'**
  String get textSize;

  /// No description provided for @smaller.
  ///
  /// In en, this message translates to:
  /// **'Smaller'**
  String get smaller;

  /// No description provided for @larger.
  ///
  /// In en, this message translates to:
  /// **'Larger'**
  String get larger;

  /// No description provided for @gestures.
  ///
  /// In en, this message translates to:
  /// **'Gestures'**
  String get gestures;

  /// No description provided for @gestureArrows.
  ///
  /// In en, this message translates to:
  /// **'Hold, then drag: arrow keys'**
  String get gestureArrows;

  /// No description provided for @gestureTab.
  ///
  /// In en, this message translates to:
  /// **'Double tap: Tab'**
  String get gestureTab;

  /// No description provided for @gestureHold.
  ///
  /// In en, this message translates to:
  /// **'Hold and let go: select, copy, paste'**
  String get gestureHold;

  /// No description provided for @gesturePinch.
  ///
  /// In en, this message translates to:
  /// **'Pinch: text size'**
  String get gesturePinch;

  /// No description provided for @keyLeft.
  ///
  /// In en, this message translates to:
  /// **'Left arrow'**
  String get keyLeft;

  /// No description provided for @keyRight.
  ///
  /// In en, this message translates to:
  /// **'Right arrow'**
  String get keyRight;

  /// No description provided for @keyUp.
  ///
  /// In en, this message translates to:
  /// **'Up arrow'**
  String get keyUp;

  /// No description provided for @keyDown.
  ///
  /// In en, this message translates to:
  /// **'Down arrow'**
  String get keyDown;

  /// No description provided for @keyLocked.
  ///
  /// In en, this message translates to:
  /// **'locked'**
  String get keyLocked;

  /// No description provided for @sshNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'The other device does not allow this. Its owner can turn it on for this device.'**
  String get sshNotAllowed;

  /// No description provided for @sshProxyRefused.
  ///
  /// In en, this message translates to:
  /// **'The proxy could not reach the server. Check the proxy and the address.'**
  String get sshProxyRefused;

  /// No description provided for @sshWrongSettings.
  ///
  /// In en, this message translates to:
  /// **'These settings do not work together. Edit the server and check them.'**
  String get sshWrongSettings;

  /// No description provided for @discardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard your changes?'**
  String get discardTitle;

  /// No description provided for @discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// No description provided for @keepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get keepEditing;

  /// No description provided for @viewScreen.
  ///
  /// In en, this message translates to:
  /// **'View screen'**
  String get viewScreen;

  /// No description provided for @viewScreenOf.
  ///
  /// In en, this message translates to:
  /// **'View the screen of {name}'**
  String viewScreenOf(String name);

  /// No description provided for @screenOf.
  ///
  /// In en, this message translates to:
  /// **'Screen of {name}'**
  String screenOf(String name);

  /// No description provided for @screenOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening the screen of {name}…'**
  String screenOpening(String name);

  /// No description provided for @screenLost.
  ///
  /// In en, this message translates to:
  /// **'The link to {name} is gone'**
  String screenLost(String name);

  /// No description provided for @screenRelinking.
  ///
  /// In en, this message translates to:
  /// **'It reconnects by itself as soon as both devices reach each other.'**
  String get screenRelinking;

  /// No description provided for @screenNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'{name} does not let this device see its screen'**
  String screenNotAllowed(String name);

  /// No description provided for @screenAllowHow.
  ///
  /// In en, this message translates to:
  /// **'To see its screen here, open Zero Link on {name}, choose this device and turn on “{setting}”.'**
  String screenAllowHow(String name, String setting);

  /// No description provided for @screenBusy.
  ///
  /// In en, this message translates to:
  /// **'Another device is viewing {name}'**
  String screenBusy(String name);

  /// No description provided for @screenBusyHow.
  ///
  /// In en, this message translates to:
  /// **'One device at a time can see a display. Close it on that device, or add an extra display in Settings there if it is a PC. Then try again.'**
  String get screenBusyHow;

  /// No description provided for @screenUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{name} cannot show its screen to other devices yet.'**
  String screenUnsupported(String name);

  /// No description provided for @screenNotInFront.
  ///
  /// In en, this message translates to:
  /// **'{name} has to ask its owner first'**
  String screenNotInFront(String name);

  /// No description provided for @screenNotInFrontHow.
  ///
  /// In en, this message translates to:
  /// **'Its system only asks while Zero Link is open there. Open it on {name}, then try again.'**
  String screenNotInFrontHow(String name);

  /// No description provided for @screenStopped.
  ///
  /// In en, this message translates to:
  /// **'{name} stopped showing its screen'**
  String screenStopped(String name);

  /// No description provided for @screenFailed.
  ///
  /// In en, this message translates to:
  /// **'The screen of {name} could not be shown'**
  String screenFailed(String name);

  /// No description provided for @inputBlockedLinux.
  ///
  /// In en, this message translates to:
  /// **'{name} does not take taps and keys, because Zero Link may not control its mouse and keyboard. The Arch package allows it once that PC has restarted.'**
  String inputBlockedLinux(String name);

  /// No description provided for @inputBlockedAndroid.
  ///
  /// In en, this message translates to:
  /// **'{name} only shows its screen. To control it, open Zero Link there, choose this device and follow the step below “{setting}”.'**
  String inputBlockedAndroid(String name, String setting);

  /// No description provided for @androidBack.
  ///
  /// In en, this message translates to:
  /// **'Back on {name}'**
  String androidBack(String name);

  /// No description provided for @androidHome.
  ///
  /// In en, this message translates to:
  /// **'Home on {name}'**
  String androidHome(String name);

  /// No description provided for @androidRecents.
  ///
  /// In en, this message translates to:
  /// **'Recent apps on {name}'**
  String androidRecents(String name);

  /// No description provided for @inputBlocked.
  ///
  /// In en, this message translates to:
  /// **'{name} does not take taps and keys for what is in front there now. That happens with the lock screen, and with programs that run as administrator. The settings of Zero Link there can allow it: “{setting}”.'**
  String inputBlocked(String setting, String name);

  /// No description provided for @viewOnly.
  ///
  /// In en, this message translates to:
  /// **'View only'**
  String get viewOnly;

  /// No description provided for @viewOnlyHow.
  ///
  /// In en, this message translates to:
  /// **'To use mouse and keyboard from here, open Zero Link on {name}, choose this device and turn on “{setting}”.'**
  String viewOnlyHow(String name, String setting);

  /// No description provided for @keyboard.
  ///
  /// In en, this message translates to:
  /// **'Keyboard'**
  String get keyboard;

  /// No description provided for @modeMouse.
  ///
  /// In en, this message translates to:
  /// **'Mouse'**
  String get modeMouse;

  /// No description provided for @modeTouch.
  ///
  /// In en, this message translates to:
  /// **'Touch'**
  String get modeTouch;

  /// No description provided for @modeController.
  ///
  /// In en, this message translates to:
  /// **'Controller'**
  String get modeController;

  /// No description provided for @modeLook.
  ///
  /// In en, this message translates to:
  /// **'View only'**
  String get modeLook;

  /// No description provided for @modeNow.
  ///
  /// In en, this message translates to:
  /// **'{mode} mode'**
  String modeNow(String mode);

  /// No description provided for @fullScreen.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get fullScreen;

  /// No description provided for @leaveFullScreen.
  ///
  /// In en, this message translates to:
  /// **'Leave full screen'**
  String get leaveFullScreen;

  /// No description provided for @sendSystemKeys.
  ///
  /// In en, this message translates to:
  /// **'Send Alt+Tab and the Windows key too'**
  String get sendSystemKeys;

  /// No description provided for @keepSystemKeys.
  ///
  /// In en, this message translates to:
  /// **'Keep Alt+Tab and the Windows key here'**
  String get keepSystemKeys;

  /// No description provided for @mouseAndKeys.
  ///
  /// In en, this message translates to:
  /// **'Mouse and keyboard'**
  String get mouseAndKeys;

  /// No description provided for @screenGesturesMouse.
  ///
  /// In en, this message translates to:
  /// **'The mouse and its wheel work there while the pointer is on the picture\nThe keyboard goes there after a click on the picture\nPinch on a touchpad, or Ctrl+Alt+Shift with the wheel, +, - or 0: zoom the picture, only here\nCtrl+Alt+Shift+Q: get the keyboard back, also from full screen'**
  String get screenGesturesMouse;

  /// No description provided for @keysGoThere.
  ///
  /// In en, this message translates to:
  /// **'Keys go to {name}. Ctrl+Alt+Shift+Q brings them back.'**
  String keysGoThere(String name);

  /// No description provided for @turnSoundOff.
  ///
  /// In en, this message translates to:
  /// **'Turn sound off'**
  String get turnSoundOff;

  /// No description provided for @turnSoundOn.
  ///
  /// In en, this message translates to:
  /// **'Turn sound on'**
  String get turnSoundOn;

  /// No description provided for @chooseDisplay.
  ///
  /// In en, this message translates to:
  /// **'Choose a display'**
  String get chooseDisplay;

  /// No description provided for @showSpeed.
  ///
  /// In en, this message translates to:
  /// **'Show speed'**
  String get showSpeed;

  /// No description provided for @statsWorst.
  ///
  /// In en, this message translates to:
  /// **'round trip up to {millis} ms'**
  String statsWorst(String millis);

  /// No description provided for @statsSound.
  ///
  /// In en, this message translates to:
  /// **'sound lost {percent}%'**
  String statsSound(String percent);

  /// No description provided for @statsLine.
  ///
  /// In en, this message translates to:
  /// **'{fps} pictures/s · {megabits} Mbit/s · network {network} ms · decoding {decoding} ms'**
  String statsLine(
    String fps,
    String megabits,
    String network,
    String decoding,
  );

  /// No description provided for @screenGesturesTouchpad.
  ///
  /// In en, this message translates to:
  /// **'Slide: move the pointer\nTap: click\nTap with two fingers: right click\nHold, then slide: drag\nSlide with two fingers: scroll\nPinch: zoom'**
  String get screenGesturesTouchpad;

  /// No description provided for @screenGesturesTouch.
  ///
  /// In en, this message translates to:
  /// **'Tap: click there\nTap with two fingers: right click\nHold, then slide: drag\nSlide: move the zoomed picture\nSlide with two fingers: scroll\nPinch: zoom'**
  String get screenGesturesTouch;

  /// No description provided for @screenGesturesAndroid.
  ///
  /// In en, this message translates to:
  /// **'Tap: tap there\nTap with two fingers: Back\nHold: long press\nHold, then slide: drag\nSlide with two fingers: scroll\nSlide: move the zoomed picture\nPinch: zoom'**
  String get screenGesturesAndroid;

  /// No description provided for @screenGesturesView.
  ///
  /// In en, this message translates to:
  /// **'Pinch: zoom\nSlide: move the zoomed picture'**
  String get screenGesturesView;

  /// No description provided for @screenGesturesKeys.
  ///
  /// In en, this message translates to:
  /// **'Tap Ctrl, Alt or Shift once: hold it for the next key\nTap it twice: hold it until you tap it again\nTap Win twice: open the Start menu'**
  String get screenGesturesKeys;

  /// No description provided for @closeTitle.
  ///
  /// In en, this message translates to:
  /// **'Close {name}?'**
  String closeTitle(String name);

  /// No description provided for @closeManyTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{Close {count} sessions?}}'**
  String closeManyTitle(int count);

  /// No description provided for @closeBody.
  ///
  /// In en, this message translates to:
  /// **'Programs still running there will end.'**
  String get closeBody;

  /// No description provided for @unsteady.
  ///
  /// In en, this message translates to:
  /// **'The server has not answered for a while. Still waiting…'**
  String get unsteady;

  /// No description provided for @keeperNone.
  ///
  /// In en, this message translates to:
  /// **'Do not use them'**
  String get keeperNone;

  /// No description provided for @keyThisDevice.
  ///
  /// In en, this message translates to:
  /// **'This device\'s own key'**
  String get keyThisDevice;

  /// No description provided for @keepSession.
  ///
  /// In en, this message translates to:
  /// **'Keep open'**
  String get keepSession;

  /// No description provided for @sshCannotListen.
  ///
  /// In en, this message translates to:
  /// **'This device couldn\'t open a port for it.'**
  String get sshCannotListen;

  /// No description provided for @fileNotFound.
  ///
  /// In en, this message translates to:
  /// **'This file or folder is not there any more.'**
  String get fileNotFound;

  /// No description provided for @fileDenied.
  ///
  /// In en, this message translates to:
  /// **'You are not allowed to open or change this.'**
  String get fileDenied;

  /// No description provided for @fileExists.
  ///
  /// In en, this message translates to:
  /// **'Something with this name is already there.'**
  String get fileExists;

  /// No description provided for @fileBadName.
  ///
  /// In en, this message translates to:
  /// **'This device can\'t use that name.'**
  String get fileBadName;

  /// No description provided for @fileChanged.
  ///
  /// In en, this message translates to:
  /// **'The file changed while it was copied. Try again to copy it from the start.'**
  String get fileChanged;

  /// No description provided for @filesOther.
  ///
  /// In en, this message translates to:
  /// **'The other side couldn\'t do this. Its disk may be full.'**
  String get filesOther;

  /// No description provided for @filesHere.
  ///
  /// In en, this message translates to:
  /// **'This device couldn\'t read or write the file. The disk may be full.'**
  String get filesHere;

  /// No description provided for @upload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get upload;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @transfers.
  ///
  /// In en, this message translates to:
  /// **'Transfers'**
  String get transfers;

  /// No description provided for @transfersDone.
  ///
  /// In en, this message translates to:
  /// **'All transfers are done'**
  String get transfersDone;

  /// No description provided for @transfersAsk.
  ///
  /// In en, this message translates to:
  /// **'A transfer needs you'**
  String get transfersAsk;

  /// No description provided for @transfersLeft.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 transfer left} other{{count} transfers left}}'**
  String transfersLeft(int count);

  /// No description provided for @filesWhere.
  ///
  /// In en, this message translates to:
  /// **'Open files on'**
  String get filesWhere;

  /// No description provided for @linkedDevice.
  ///
  /// In en, this message translates to:
  /// **'Linked device'**
  String get linkedDevice;

  /// No description provided for @newFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get newFolder;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @folder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get folder;

  /// No description provided for @folderUp.
  ///
  /// In en, this message translates to:
  /// **'Folder above'**
  String get folderUp;

  /// No description provided for @goToFolder.
  ///
  /// In en, this message translates to:
  /// **'Go to a folder'**
  String get goToFolder;

  /// No description provided for @clearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get clearSelection;

  /// No description provided for @selectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectedCount(int count);

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @folderEmpty.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty.'**
  String get folderEmpty;

  /// No description provided for @folderEmptyIos.
  ///
  /// In en, this message translates to:
  /// **'Files that other devices send are kept here. Once there is one, the Files app shows them too: On My iPad (or iPhone), then Zero Link. The button “{folders}” opens other folders.'**
  String folderEmptyIos(String folders);

  /// No description provided for @folderEmptyAndroid.
  ///
  /// In en, this message translates to:
  /// **'Android shows an app only the files that this app saved itself. To send others, choose them with “{upload}” beside the name of the server.'**
  String folderEmptyAndroid(String upload);

  /// No description provided for @foldersOther.
  ///
  /// In en, this message translates to:
  /// **'Other folders'**
  String get foldersOther;

  /// No description provided for @folderAdd.
  ///
  /// In en, this message translates to:
  /// **'Open another folder…'**
  String get folderAdd;

  /// No description provided for @folderForget.
  ///
  /// In en, this message translates to:
  /// **'Take “{name}” off this list'**
  String folderForget(String name);

  /// No description provided for @fileNotHere.
  ///
  /// In en, this message translates to:
  /// **'This is only in the cloud and could not be fetched. Check the internet, or open it in the Files app first.'**
  String get fileNotHere;

  /// No description provided for @hideHidden.
  ///
  /// In en, this message translates to:
  /// **'Hide hidden files'**
  String get hideHidden;

  /// No description provided for @showHidden.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Show 1 hidden file} other{Show {count} hidden files}}'**
  String showHidden(int count);

  /// No description provided for @fileLink.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get fileLink;

  /// No description provided for @deleteCount.
  ///
  /// In en, this message translates to:
  /// **'Delete {count} items?'**
  String deleteCount(int count);

  /// No description provided for @deleteFiles.
  ///
  /// In en, this message translates to:
  /// **'They are removed from {name}. This can\'t be undone.'**
  String deleteFiles(String name);

  /// No description provided for @deleteFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders go with everything in them. This is on {name} and can\'t be undone.'**
  String deleteFolders(String name);

  /// No description provided for @nameInvalid.
  ///
  /// In en, this message translates to:
  /// **'Type a name without /'**
  String get nameInvalid;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open;

  /// No description provided for @show.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get show;

  /// No description provided for @replace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get replace;

  /// No description provided for @clearDone.
  ///
  /// In en, this message translates to:
  /// **'Clear finished'**
  String get clearDone;

  /// No description provided for @cancelCopy.
  ///
  /// In en, this message translates to:
  /// **'Cancel {name}'**
  String cancelCopy(String name);

  /// No description provided for @removeFromList.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from the list'**
  String removeFromList(String name);

  /// No description provided for @pauseCopy.
  ///
  /// In en, this message translates to:
  /// **'Pause {name}'**
  String pauseCopy(String name);

  /// No description provided for @resumeCopy.
  ///
  /// In en, this message translates to:
  /// **'Continue {name}'**
  String resumeCopy(String name);

  /// No description provided for @bytesOf.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total}'**
  String bytesOf(String done, String total);

  /// No description provided for @copyWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for its turn'**
  String get copyWaiting;

  /// No description provided for @copyStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting…'**
  String get copyStarting;

  /// No description provided for @copyPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused at {progress}'**
  String copyPaused(String progress);

  /// No description provided for @copyExists.
  ///
  /// In en, this message translates to:
  /// **'Files with this name are already there. Replace them?'**
  String get copyExists;

  /// No description provided for @copyLeftover.
  ///
  /// In en, this message translates to:
  /// **'Stopped, but the unfinished part couldn\'t be removed.'**
  String get copyLeftover;

  /// No description provided for @copyDone.
  ///
  /// In en, this message translates to:
  /// **'Done, {size}'**
  String copyDone(String size);

  /// No description provided for @copySkipped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Done, but 1 item was left out} other{Done, but {count} items were left out}}'**
  String copySkipped(int count);

  /// No description provided for @skippedTitle.
  ///
  /// In en, this message translates to:
  /// **'Left out'**
  String get skippedTitle;

  /// No description provided for @skippedWhy.
  ///
  /// In en, this message translates to:
  /// **'Links, special files, and names this device can\'t use are not copied.'**
  String get skippedWhy;

  /// No description provided for @openTerminal.
  ///
  /// In en, this message translates to:
  /// **'Open a terminal'**
  String get openTerminal;

  /// No description provided for @openFiles.
  ///
  /// In en, this message translates to:
  /// **'Open files'**
  String get openFiles;

  /// No description provided for @forwardingNoHost.
  ///
  /// In en, this message translates to:
  /// **'Reach a database, a web page or anything else behind a server as if it ran on this device. Add a server first.'**
  String get forwardingNoHost;

  /// No description provided for @newForward.
  ///
  /// In en, this message translates to:
  /// **'New forward'**
  String get newForward;

  /// No description provided for @editForward.
  ///
  /// In en, this message translates to:
  /// **'Edit forward'**
  String get editForward;

  /// No description provided for @forwards.
  ///
  /// In en, this message translates to:
  /// **'Forwards'**
  String get forwards;

  /// No description provided for @forwardLocal.
  ///
  /// In en, this message translates to:
  /// **'{to} on {place}'**
  String forwardLocal(String to, String place);

  /// No description provided for @forwardDynamic.
  ///
  /// In en, this message translates to:
  /// **'Proxy through {place}'**
  String forwardDynamic(String place);

  /// No description provided for @forwardRemote.
  ///
  /// In en, this message translates to:
  /// **'{to} here, for {place}'**
  String forwardRemote(String to, String place);

  /// No description provided for @forwardGone.
  ///
  /// In en, this message translates to:
  /// **'a missing server'**
  String get forwardGone;

  /// No description provided for @forwardNotNow.
  ///
  /// In en, this message translates to:
  /// **'Its server or device is not available now'**
  String get forwardNotNow;

  /// No description provided for @off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// No description provided for @forwardOpen.
  ///
  /// In en, this message translates to:
  /// **'Open at {address}'**
  String forwardOpen(String address);

  /// No description provided for @forwardOpenThere.
  ///
  /// In en, this message translates to:
  /// **'Open on {place} at {address}'**
  String forwardOpenThere(String place, String address);

  /// No description provided for @copyAddress.
  ///
  /// In en, this message translates to:
  /// **'Copy the address'**
  String get copyAddress;

  /// No description provided for @forwardKind.
  ///
  /// In en, this message translates to:
  /// **'What to do'**
  String get forwardKind;

  /// No description provided for @forwardLocalKind.
  ///
  /// In en, this message translates to:
  /// **'Reach something behind a server'**
  String get forwardLocalKind;

  /// No description provided for @forwardLocalHow.
  ///
  /// In en, this message translates to:
  /// **'Opens a port on this device that leads to one address there.'**
  String get forwardLocalHow;

  /// No description provided for @forwardDynamicKind.
  ///
  /// In en, this message translates to:
  /// **'Browse through a server'**
  String get forwardDynamicKind;

  /// No description provided for @forwardDynamicHow.
  ///
  /// In en, this message translates to:
  /// **'Opens a SOCKS5 proxy on this device. Set it in a browser, and its pages load from there.'**
  String get forwardDynamicHow;

  /// No description provided for @forwardRemoteKind.
  ///
  /// In en, this message translates to:
  /// **'Let a server reach something here'**
  String get forwardRemoteKind;

  /// No description provided for @forwardRemoteHow.
  ///
  /// In en, this message translates to:
  /// **'Opens a port on the server that leads to one address here. Programs on that server can use it.'**
  String get forwardRemoteHow;

  /// No description provided for @forwardThrough.
  ///
  /// In en, this message translates to:
  /// **'Through'**
  String get forwardThrough;

  /// No description provided for @forwardThroughMissing.
  ///
  /// In en, this message translates to:
  /// **'Choose a server'**
  String get forwardThroughMissing;

  /// No description provided for @choose.
  ///
  /// In en, this message translates to:
  /// **'Choose…'**
  String get choose;

  /// No description provided for @forwardTo.
  ///
  /// In en, this message translates to:
  /// **'Leads to'**
  String get forwardTo;

  /// No description provided for @forwardToThere.
  ///
  /// In en, this message translates to:
  /// **'As seen from the server, for example localhost:5432'**
  String get forwardToThere;

  /// No description provided for @forwardToHere.
  ///
  /// In en, this message translates to:
  /// **'As seen from this device, for example localhost:3000'**
  String get forwardToHere;

  /// No description provided for @forwardToInvalid.
  ///
  /// In en, this message translates to:
  /// **'Type an address with its port, like localhost:5432'**
  String get forwardToInvalid;

  /// No description provided for @forwardDeviceOnly.
  ///
  /// In en, this message translates to:
  /// **'A linked device only leads to itself. Use localhost and a port.'**
  String get forwardDeviceOnly;

  /// No description provided for @portHere.
  ///
  /// In en, this message translates to:
  /// **'Port on this device (optional)'**
  String get portHere;

  /// No description provided for @portHereHow.
  ///
  /// In en, this message translates to:
  /// **'If it is in use, another one is opened and shown.'**
  String get portHereHow;

  /// No description provided for @portThere.
  ///
  /// In en, this message translates to:
  /// **'Port on the server (optional)'**
  String get portThere;

  /// No description provided for @portThereHow.
  ///
  /// In en, this message translates to:
  /// **'Leave it empty and the server picks a free one.'**
  String get portThereHow;

  /// No description provided for @portInvalid.
  ///
  /// In en, this message translates to:
  /// **'Type a number from 1 to 65535'**
  String get portInvalid;

  /// No description provided for @deleteForwardTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this forward?'**
  String get deleteForwardTitle;

  /// No description provided for @deleteForwardBody.
  ///
  /// In en, this message translates to:
  /// **'If it is on, it stops now.'**
  String get deleteForwardBody;

  /// No description provided for @hideTransfers.
  ///
  /// In en, this message translates to:
  /// **'Hide transfers'**
  String get hideTransfers;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @snippetsHow.
  ///
  /// In en, this message translates to:
  /// **'Open them in a terminal with the saved commands button.'**
  String get snippetsHow;

  /// No description provided for @newSnippet.
  ///
  /// In en, this message translates to:
  /// **'New command'**
  String get newSnippet;

  /// No description provided for @editSnippet.
  ///
  /// In en, this message translates to:
  /// **'Edit command'**
  String get editSnippet;

  /// No description provided for @snippetTo.
  ///
  /// In en, this message translates to:
  /// **'Send to {name}'**
  String snippetTo(String name);

  /// No description provided for @snippetText.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get snippetText;

  /// No description provided for @snippetMissing.
  ///
  /// In en, this message translates to:
  /// **'Type a command'**
  String get snippetMissing;

  /// No description provided for @snippetRun.
  ///
  /// In en, this message translates to:
  /// **'Run it right away'**
  String get snippetRun;

  /// No description provided for @snippetRunHow.
  ///
  /// In en, this message translates to:
  /// **'Off: it is typed, and you press Enter.'**
  String get snippetRunHow;

  /// No description provided for @deleteSnippetBody.
  ///
  /// In en, this message translates to:
  /// **'This can\'t be undone.'**
  String get deleteSnippetBody;

  /// No description provided for @keychainHow.
  ///
  /// In en, this message translates to:
  /// **'Private keys are encrypted on this device and never shown. Servers only need the public key.'**
  String get keychainHow;

  /// No description provided for @keys.
  ///
  /// In en, this message translates to:
  /// **'Keys'**
  String get keys;

  /// No description provided for @newKey.
  ///
  /// In en, this message translates to:
  /// **'New key'**
  String get newKey;

  /// No description provided for @newKeyHow.
  ///
  /// In en, this message translates to:
  /// **'Makes an Ed25519 key.'**
  String get newKeyHow;

  /// No description provided for @importKey.
  ///
  /// In en, this message translates to:
  /// **'Import a key'**
  String get importKey;

  /// No description provided for @importKeyHow.
  ///
  /// In en, this message translates to:
  /// **'Choose the private key file, or paste its text. The file itself is left as it is.'**
  String get importKeyHow;

  /// No description provided for @privateKey.
  ///
  /// In en, this message translates to:
  /// **'Private key'**
  String get privateKey;

  /// No description provided for @privateKeyPaste.
  ///
  /// In en, this message translates to:
  /// **'Private key text'**
  String get privateKeyPaste;

  /// No description provided for @keyMissing.
  ///
  /// In en, this message translates to:
  /// **'Choose a file or paste the key'**
  String get keyMissing;

  /// No description provided for @passphrase.
  ///
  /// In en, this message translates to:
  /// **'Passphrase'**
  String get passphrase;

  /// No description provided for @passphraseHow.
  ///
  /// In en, this message translates to:
  /// **'Only if the key has one. It is used once and not kept.'**
  String get passphraseHow;

  /// No description provided for @import.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get import;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @chooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose a file'**
  String get chooseFile;

  /// No description provided for @chooseOtherFile.
  ///
  /// In en, this message translates to:
  /// **'Choose another file'**
  String get chooseOtherFile;

  /// No description provided for @copyPublicKey.
  ///
  /// In en, this message translates to:
  /// **'Copy the public key'**
  String get copyPublicKey;

  /// No description provided for @publicKey.
  ///
  /// In en, this message translates to:
  /// **'Public key'**
  String get publicKey;

  /// No description provided for @publicKeyHow.
  ///
  /// In en, this message translates to:
  /// **'To log in with it, add this line to ~/.ssh/authorized_keys on the server.'**
  String get publicKeyHow;

  /// No description provided for @fingerprint.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint'**
  String get fingerprint;

  /// No description provided for @keyThisDeviceBroken.
  ///
  /// In en, this message translates to:
  /// **'This device\'s own key could not be read.'**
  String get keyThisDeviceBroken;

  /// No description provided for @keyUsedBy.
  ///
  /// In en, this message translates to:
  /// **'Used by {names}'**
  String keyUsedBy(String names);

  /// No description provided for @deleteKeyBody.
  ///
  /// In en, this message translates to:
  /// **'This key can\'t be brought back. What used it is left without a chosen key.'**
  String get deleteKeyBody;

  /// No description provided for @knownHosts.
  ///
  /// In en, this message translates to:
  /// **'Trusted servers'**
  String get knownHosts;

  /// No description provided for @knownHostsHow.
  ///
  /// In en, this message translates to:
  /// **'Servers you trusted, by the fingerprint of their key.'**
  String get knownHostsHow;

  /// No description provided for @knownHostsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No server is trusted yet. You are asked on the first connection.'**
  String get knownHostsEmpty;

  /// No description provided for @knownHostsOpen.
  ///
  /// In en, this message translates to:
  /// **'Show trusted servers'**
  String get knownHostsOpen;

  /// No description provided for @forgetHostTitle.
  ///
  /// In en, this message translates to:
  /// **'Forget {name}?'**
  String forgetHostTitle(String name);

  /// No description provided for @forgetHostBody.
  ///
  /// In en, this message translates to:
  /// **'The next connection asks whether to trust its key again.'**
  String get forgetHostBody;

  /// No description provided for @importHosts.
  ///
  /// In en, this message translates to:
  /// **'Import from SSH'**
  String get importHosts;

  /// No description provided for @importHostsHow.
  ///
  /// In en, this message translates to:
  /// **'Choose an SSH config file, usually ~/.ssh/config. You see what is in it before anything is saved.'**
  String get importHostsHow;

  /// No description provided for @importNone.
  ///
  /// In en, this message translates to:
  /// **'No servers in {path}.'**
  String importNone(String path);

  /// No description provided for @importFound.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 server in {path}} other{{count} servers in {path}}}'**
  String importFound(int count, String path);

  /// No description provided for @importThrough.
  ///
  /// In en, this message translates to:
  /// **'through {names}'**
  String importThrough(String names);

  /// No description provided for @importSaved.
  ///
  /// In en, this message translates to:
  /// **'already saved'**
  String get importSaved;

  /// No description provided for @importNeeded.
  ///
  /// In en, this message translates to:
  /// **'needed by another'**
  String get importNeeded;

  /// No description provided for @importKeys.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Also copy 1 private key} other{Also copy {count} private keys}}'**
  String importKeys(int count);

  /// No description provided for @importKeysHow.
  ///
  /// In en, this message translates to:
  /// **'They are kept encrypted under Keys. Without them these servers have no key chosen.'**
  String get importKeysHow;

  /// No description provided for @importLeftOut.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 line is left out} other{{count} lines are left out}}'**
  String importLeftOut(int count);

  /// No description provided for @leftOutMatch.
  ///
  /// In en, this message translates to:
  /// **'Match rules are not supported. What is under them doesn\'t apply.'**
  String get leftOutMatch;

  /// No description provided for @leftOutInclude.
  ///
  /// In en, this message translates to:
  /// **'These other files were not read. Choose them here to import from them.'**
  String get leftOutInclude;

  /// No description provided for @leftOutUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Zero Link has no such setting.'**
  String get leftOutUnsupported;

  /// No description provided for @importCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Import 1 server} other{Import {count} servers}}'**
  String importCount(int count);

  /// No description provided for @importedWithout.
  ///
  /// In en, this message translates to:
  /// **'The servers are imported, but these private keys were not copied. Import them under Keys, then choose them for the server.'**
  String get importedWithout;

  /// No description provided for @terminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get terminal;

  /// No description provided for @terminalLook.
  ///
  /// In en, this message translates to:
  /// **'Terminal look'**
  String get terminalLook;

  /// No description provided for @resetTerminalLook.
  ///
  /// In en, this message translates to:
  /// **'Reset the terminal look'**
  String get resetTerminalLook;

  /// No description provided for @lookOf.
  ///
  /// In en, this message translates to:
  /// **'Look of {name}'**
  String lookOf(String name);

  /// No description provided for @hostLookHow.
  ///
  /// In en, this message translates to:
  /// **'Only for this server. What you leave alone follows the look of all terminals.'**
  String get hostLookHow;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @resetLookTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset the look?'**
  String get resetLookTitle;

  /// No description provided for @resetLookBody.
  ///
  /// In en, this message translates to:
  /// **'Theme, font and the rest go back to how they came. The themes you made stay.'**
  String get resetLookBody;

  /// No description provided for @resetHostLookBody.
  ///
  /// In en, this message translates to:
  /// **'This server then looks like all other terminals.'**
  String get resetHostLookBody;

  /// No description provided for @colours.
  ///
  /// In en, this message translates to:
  /// **'Colours'**
  String get colours;

  /// No description provided for @font.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get font;

  /// No description provided for @moreLook.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get moreLook;

  /// No description provided for @duplicateTheme.
  ///
  /// In en, this message translates to:
  /// **'Duplicate and edit'**
  String get duplicateTheme;

  /// No description provided for @editTheme.
  ///
  /// In en, this message translates to:
  /// **'Edit theme'**
  String get editTheme;

  /// No description provided for @ownThemes.
  ///
  /// In en, this message translates to:
  /// **'Yours and the app\'s'**
  String get ownThemes;

  /// No description provided for @darkThemes.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get darkThemes;

  /// No description provided for @lightThemes.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get lightThemes;

  /// No description provided for @themeLikeApp.
  ///
  /// In en, this message translates to:
  /// **'Like the app'**
  String get themeLikeApp;

  /// No description provided for @copyOf.
  ///
  /// In en, this message translates to:
  /// **'{name} (copy)'**
  String copyOf(String name);

  /// No description provided for @deleteThemeBody.
  ///
  /// In en, this message translates to:
  /// **'Terminals that use it go back to the theme of the app.'**
  String get deleteThemeBody;

  /// No description provided for @hardToRead.
  ///
  /// In en, this message translates to:
  /// **'The text is hard to read on this background.'**
  String get hardToRead;

  /// No description provided for @faintColours.
  ///
  /// In en, this message translates to:
  /// **'Hard to see on this background: {names}'**
  String faintColours(String names);

  /// No description provided for @colourBackground.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get colourBackground;

  /// No description provided for @colourText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get colourText;

  /// No description provided for @colourCursor.
  ///
  /// In en, this message translates to:
  /// **'Cursor'**
  String get colourCursor;

  /// No description provided for @colourSelection.
  ///
  /// In en, this message translates to:
  /// **'Selection'**
  String get colourSelection;

  /// No description provided for @black.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get black;

  /// No description provided for @red.
  ///
  /// In en, this message translates to:
  /// **'Red'**
  String get red;

  /// No description provided for @green.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get green;

  /// No description provided for @yellow.
  ///
  /// In en, this message translates to:
  /// **'Yellow'**
  String get yellow;

  /// No description provided for @blue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get blue;

  /// No description provided for @magenta.
  ///
  /// In en, this message translates to:
  /// **'Magenta'**
  String get magenta;

  /// No description provided for @cyan.
  ///
  /// In en, this message translates to:
  /// **'Cyan'**
  String get cyan;

  /// No description provided for @white.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get white;

  /// No description provided for @brightColour.
  ///
  /// In en, this message translates to:
  /// **'Bright {name}'**
  String brightColour(String name);

  /// No description provided for @colourCode.
  ///
  /// In en, this message translates to:
  /// **'Colour code'**
  String get colourCode;

  /// No description provided for @colourCodeWrong.
  ///
  /// In en, this message translates to:
  /// **'Six digits from 0 to f'**
  String get colourCodeWrong;

  /// No description provided for @hue.
  ///
  /// In en, this message translates to:
  /// **'Hue'**
  String get hue;

  /// No description provided for @saturation.
  ///
  /// In en, this message translates to:
  /// **'Saturation'**
  String get saturation;

  /// No description provided for @lightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get lightness;

  /// No description provided for @openFont.
  ///
  /// In en, this message translates to:
  /// **'Use your own font'**
  String get openFont;

  /// No description provided for @openFontHow.
  ///
  /// In en, this message translates to:
  /// **'A .ttf or .otf file of up to 20 MB. It is copied into the app.'**
  String get openFontHow;

  /// No description provided for @fontUnreadable.
  ///
  /// In en, this message translates to:
  /// **'This file is not a font the app can use.'**
  String get fontUnreadable;

  /// No description provided for @fontUneven.
  ///
  /// In en, this message translates to:
  /// **'The letters of this font have different widths, so they will not sit well in columns.'**
  String get fontUneven;

  /// No description provided for @lineHeight.
  ///
  /// In en, this message translates to:
  /// **'Line height'**
  String get lineHeight;

  /// No description provided for @letterSpacing.
  ///
  /// In en, this message translates to:
  /// **'Letter spacing'**
  String get letterSpacing;

  /// No description provided for @cursorShape.
  ///
  /// In en, this message translates to:
  /// **'Cursor shape'**
  String get cursorShape;

  /// No description provided for @cursorBlock.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get cursorBlock;

  /// No description provided for @cursorUnderline.
  ///
  /// In en, this message translates to:
  /// **'Underline'**
  String get cursorUnderline;

  /// No description provided for @cursorBar.
  ///
  /// In en, this message translates to:
  /// **'Bar'**
  String get cursorBar;

  /// No description provided for @cursorBlinks.
  ///
  /// In en, this message translates to:
  /// **'Blinking cursor'**
  String get cursorBlinks;

  /// No description provided for @terminalPadding.
  ///
  /// In en, this message translates to:
  /// **'Space around the text'**
  String get terminalPadding;

  /// No description provided for @bell.
  ///
  /// In en, this message translates to:
  /// **'When a program rings the bell'**
  String get bell;

  /// No description provided for @bellOff.
  ///
  /// In en, this message translates to:
  /// **'Nothing'**
  String get bellOff;

  /// No description provided for @bellFlash.
  ///
  /// In en, this message translates to:
  /// **'Flash'**
  String get bellFlash;

  /// No description provided for @bellSound.
  ///
  /// In en, this message translates to:
  /// **'Sound'**
  String get bellSound;

  /// No description provided for @bellVibrate.
  ///
  /// In en, this message translates to:
  /// **'Vibrate'**
  String get bellVibrate;

  /// No description provided for @scrollback.
  ///
  /// In en, this message translates to:
  /// **'Lines kept to scroll back'**
  String get scrollback;

  /// No description provided for @scrollbackHow.
  ///
  /// In en, this message translates to:
  /// **'Used by terminals you open from now on.'**
  String get scrollbackHow;

  /// No description provided for @lineCount.
  ///
  /// In en, this message translates to:
  /// **'{lines} lines'**
  String lineCount(String lines);

  /// No description provided for @editKeys.
  ///
  /// In en, this message translates to:
  /// **'Keys on screen'**
  String get editKeys;

  /// No description provided for @editKeysHow.
  ///
  /// In en, this message translates to:
  /// **'Bars sit above the keyboard of a terminal: swipe between them. The button at their right opens the key panel, which shows a group for each page in the keyboard\'s place.'**
  String get editKeysHow;

  /// No description provided for @addPage.
  ///
  /// In en, this message translates to:
  /// **'Add a page'**
  String get addPage;

  /// No description provided for @emptyPage.
  ///
  /// In en, this message translates to:
  /// **'Empty page'**
  String get emptyPage;

  /// No description provided for @newPage.
  ///
  /// In en, this message translates to:
  /// **'New page'**
  String get newPage;

  /// No description provided for @deletePage.
  ///
  /// In en, this message translates to:
  /// **'Delete this page'**
  String get deletePage;

  /// No description provided for @pageNumber.
  ///
  /// In en, this message translates to:
  /// **'Page {count}'**
  String pageNumber(int count);

  /// No description provided for @keyCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 key} other{{count} keys}}'**
  String keyCount(int count);

  /// No description provided for @pageBar.
  ///
  /// In en, this message translates to:
  /// **'Bar'**
  String get pageBar;

  /// No description provided for @pageGrid.
  ///
  /// In en, this message translates to:
  /// **'Key panel'**
  String get pageGrid;

  /// No description provided for @pageBasic.
  ///
  /// In en, this message translates to:
  /// **'Basic'**
  String get pageBasic;

  /// No description provided for @pageSymbols.
  ///
  /// In en, this message translates to:
  /// **'Symbols'**
  String get pageSymbols;

  /// No description provided for @pageFunctionKeys.
  ///
  /// In en, this message translates to:
  /// **'F keys'**
  String get pageFunctionKeys;

  /// No description provided for @resetKeysTitle.
  ///
  /// In en, this message translates to:
  /// **'Bring the first pages back?'**
  String get resetKeysTitle;

  /// No description provided for @resetKeysBody.
  ///
  /// In en, this message translates to:
  /// **'The pages you made or changed are lost.'**
  String get resetKeysBody;

  /// No description provided for @keysPerRow.
  ///
  /// In en, this message translates to:
  /// **'Keys in a row'**
  String get keysPerRow;

  /// No description provided for @keyHeight.
  ///
  /// In en, this message translates to:
  /// **'Height of a key'**
  String get keyHeight;

  /// No description provided for @addKey.
  ///
  /// In en, this message translates to:
  /// **'Add a key'**
  String get addKey;

  /// No description provided for @editKey.
  ///
  /// In en, this message translates to:
  /// **'Edit key'**
  String get editKey;

  /// No description provided for @removeNamed.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String removeNamed(String name);

  /// No description provided for @moveNamed.
  ///
  /// In en, this message translates to:
  /// **'Move {name}'**
  String moveNamed(String name);

  /// No description provided for @keyDoes.
  ///
  /// In en, this message translates to:
  /// **'What it does'**
  String get keyDoes;

  /// No description provided for @doKeys.
  ///
  /// In en, this message translates to:
  /// **'Presses keys'**
  String get doKeys;

  /// No description provided for @doText.
  ///
  /// In en, this message translates to:
  /// **'Types text'**
  String get doText;

  /// No description provided for @doRun.
  ///
  /// In en, this message translates to:
  /// **'Runs a command'**
  String get doRun;

  /// No description provided for @doSaved.
  ///
  /// In en, this message translates to:
  /// **'Uses a saved command'**
  String get doSaved;

  /// No description provided for @doApp.
  ///
  /// In en, this message translates to:
  /// **'Something in the app'**
  String get doApp;

  /// No description provided for @keyPresses.
  ///
  /// In en, this message translates to:
  /// **'Presses {keys}'**
  String keyPresses(String keys);

  /// No description provided for @keyTypes.
  ///
  /// In en, this message translates to:
  /// **'Types {text}'**
  String keyTypes(String text);

  /// No description provided for @keyRuns.
  ///
  /// In en, this message translates to:
  /// **'Runs {text}'**
  String keyRuns(String text);

  /// No description provided for @keySaved.
  ///
  /// In en, this message translates to:
  /// **'A saved command'**
  String get keySaved;

  /// No description provided for @keyApp.
  ///
  /// In en, this message translates to:
  /// **'Works in the app'**
  String get keyApp;

  /// No description provided for @keyHeld.
  ///
  /// In en, this message translates to:
  /// **'Held for the next key'**
  String get keyHeld;

  /// No description provided for @commandGone.
  ///
  /// In en, this message translates to:
  /// **'Deleted command'**
  String get commandGone;

  /// No description provided for @keyLabel.
  ///
  /// In en, this message translates to:
  /// **'Label (optional)'**
  String get keyLabel;

  /// No description provided for @chooseKey.
  ///
  /// In en, this message translates to:
  /// **'Choose a key'**
  String get chooseKey;

  /// No description provided for @chooseNextKey.
  ///
  /// In en, this message translates to:
  /// **'Then another key'**
  String get chooseNextKey;

  /// No description provided for @chooseKeyHow.
  ///
  /// In en, this message translates to:
  /// **'Turn on Ctrl, Alt or Shift first to combine them with the key.'**
  String get chooseKeyHow;

  /// No description provided for @keySearch.
  ///
  /// In en, this message translates to:
  /// **'Search for a key, or type a character'**
  String get keySearch;

  /// No description provided for @keyNotSecret.
  ///
  /// In en, this message translates to:
  /// **'Saved without encryption. For anything secret, use a saved command.'**
  String get keyNotSecret;

  /// No description provided for @keyboardShowHide.
  ///
  /// In en, this message translates to:
  /// **'Show or hide the keyboard'**
  String get keyboardShowHide;

  /// No description provided for @nextPage.
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get nextPage;

  /// No description provided for @previousPage.
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get previousPage;

  /// No description provided for @fillIn.
  ///
  /// In en, this message translates to:
  /// **'Fill in {command}'**
  String fillIn(String command);

  /// No description provided for @suggestCommands.
  ///
  /// In en, this message translates to:
  /// **'Suggest commands'**
  String get suggestCommands;

  /// No description provided for @suggestCommandsHow.
  ///
  /// In en, this message translates to:
  /// **'While you type, shows commands you ran before. They are kept encrypted on this device. Passwords typed when a program asks are never read.'**
  String get suggestCommandsHow;

  /// No description provided for @forgetCommand.
  ///
  /// In en, this message translates to:
  /// **'Forget \"{command}\"?'**
  String forgetCommand(String command);

  /// No description provided for @forgetCommandBody.
  ///
  /// In en, this message translates to:
  /// **'It is no longer suggested, for any server.'**
  String get forgetCommandBody;

  /// No description provided for @forgetCommands.
  ///
  /// In en, this message translates to:
  /// **'Forget all commands'**
  String get forgetCommands;

  /// No description provided for @forgetCommandsTitle.
  ///
  /// In en, this message translates to:
  /// **'Forget all commands you ran?'**
  String get forgetCommandsTitle;

  /// No description provided for @forgetCommandsBody.
  ///
  /// In en, this message translates to:
  /// **'Suggestions start from nothing. Saved commands stay.'**
  String get forgetCommandsBody;

  /// No description provided for @commandsForgotten.
  ///
  /// In en, this message translates to:
  /// **'All commands are forgotten'**
  String get commandsForgotten;

  /// No description provided for @shortcuts.
  ///
  /// In en, this message translates to:
  /// **'Shortcuts'**
  String get shortcuts;

  /// No description provided for @shortcutsHow.
  ///
  /// In en, this message translates to:
  /// **'The app keeps these keys for itself. Everything else goes to the terminal.'**
  String get shortcutsHow;

  /// No description provided for @resetShortcutsTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset all shortcuts?'**
  String get resetShortcutsTitle;

  /// No description provided for @resetShortcutsBody.
  ///
  /// In en, this message translates to:
  /// **'The ones you changed are lost.'**
  String get resetShortcutsBody;

  /// No description provided for @noShortcut.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get noShortcut;

  /// No description provided for @removeShortcut.
  ///
  /// In en, this message translates to:
  /// **'Use none'**
  String get removeShortcut;

  /// No description provided for @pressShortcut.
  ///
  /// In en, this message translates to:
  /// **'Press the new keys. Hold Ctrl or Alt, or use an F key.'**
  String get pressShortcut;

  /// No description provided for @shortcutClash.
  ///
  /// In en, this message translates to:
  /// **'Also used for: {names}'**
  String shortcutClash(String names);

  /// No description provided for @shortcutForPrograms.
  ///
  /// In en, this message translates to:
  /// **'Programs in the terminal no longer get these keys'**
  String get shortcutForPrograms;

  /// No description provided for @closeTab.
  ///
  /// In en, this message translates to:
  /// **'Close session'**
  String get closeTab;

  /// No description provided for @nextTab.
  ///
  /// In en, this message translates to:
  /// **'Next tab'**
  String get nextTab;

  /// No description provided for @previousTab.
  ///
  /// In en, this message translates to:
  /// **'Previous tab'**
  String get previousTab;

  /// No description provided for @largerText.
  ///
  /// In en, this message translates to:
  /// **'Larger text'**
  String get largerText;

  /// No description provided for @smallerText.
  ///
  /// In en, this message translates to:
  /// **'Smaller text'**
  String get smallerText;

  /// No description provided for @acceptSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Fill in the suggestion'**
  String get acceptSuggestion;

  /// No description provided for @nextSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Next suggestion'**
  String get nextSuggestion;

  /// No description provided for @pageControl.
  ///
  /// In en, this message translates to:
  /// **'Ctrl keys'**
  String get pageControl;

  /// No description provided for @pageBoth.
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get pageBoth;

  /// No description provided for @pageBothHow.
  ///
  /// In en, this message translates to:
  /// **'Sits above the keyboard, and in the key panel.'**
  String get pageBothHow;

  /// No description provided for @showKeys.
  ///
  /// In en, this message translates to:
  /// **'Show the keys'**
  String get showKeys;

  /// No description provided for @showKeyboard.
  ///
  /// In en, this message translates to:
  /// **'Show the keyboard'**
  String get showKeyboard;

  /// No description provided for @hideKeyboard.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get hideKeyboard;

  /// No description provided for @panelKeys.
  ///
  /// In en, this message translates to:
  /// **'Keys'**
  String get panelKeys;

  /// No description provided for @panelCommands.
  ///
  /// In en, this message translates to:
  /// **'Commands'**
  String get panelCommands;

  /// No description provided for @editCommands.
  ///
  /// In en, this message translates to:
  /// **'Edit saved commands'**
  String get editCommands;

  /// No description provided for @pageBarHow.
  ///
  /// In en, this message translates to:
  /// **'Sits above the keyboard.'**
  String get pageBarHow;

  /// No description provided for @pageGridHow.
  ///
  /// In en, this message translates to:
  /// **'A group in the panel that takes the keyboard\'s place.'**
  String get pageGridHow;

  /// No description provided for @sshNoUser.
  ///
  /// In en, this message translates to:
  /// **'This server needs a user name. Edit the server, or type name@address.'**
  String get sshNoUser;

  /// No description provided for @sshNoKeystore.
  ///
  /// In en, this message translates to:
  /// **'This device has no place to keep secrets, so servers and keys can\'t be saved. On Linux, start GNOME Keyring or KWallet, then open Zero Link again.'**
  String get sshNoKeystore;

  /// No description provided for @sshVaultLocked.
  ///
  /// In en, this message translates to:
  /// **'Your saved servers can\'t be opened, because the key this device kept for them is gone or the file is damaged. The file was left as it is.'**
  String get sshVaultLocked;

  /// No description provided for @variables.
  ///
  /// In en, this message translates to:
  /// **'Environment variables'**
  String get variables;

  /// No description provided for @variablesHow.
  ///
  /// In en, this message translates to:
  /// **'One per line, for example: LANG=en_US.UTF-8'**
  String get variablesHow;

  /// No description provided for @variablesInvalid.
  ///
  /// In en, this message translates to:
  /// **'\"{line}\" is not NAME=value.'**
  String variablesInvalid(String line);

  /// No description provided for @forwardMoved.
  ///
  /// In en, this message translates to:
  /// **'Open at {address}, because port {port} is in use here'**
  String forwardMoved(String address, String port);

  /// No description provided for @clipboardTitle.
  ///
  /// In en, this message translates to:
  /// **'Send the clipboard automatically'**
  String get clipboardTitle;

  /// No description provided for @clipboardWhat.
  ///
  /// In en, this message translates to:
  /// **'Copy text or a picture on one device and paste it on the other right away, once both have this on. What a password manager marks as secret is never sent.'**
  String get clipboardWhat;

  /// No description provided for @mayClipboard.
  ///
  /// In en, this message translates to:
  /// **'send it the clipboard'**
  String get mayClipboard;

  /// No description provided for @mediaTitle.
  ///
  /// In en, this message translates to:
  /// **'Music and volume'**
  String get mediaTitle;

  /// No description provided for @mediaWhat.
  ///
  /// In en, this message translates to:
  /// **'See and control what plays here, and set the volume of each program.'**
  String get mediaWhat;

  /// No description provided for @mayMedia.
  ///
  /// In en, this message translates to:
  /// **'control music and volume'**
  String get mayMedia;

  /// No description provided for @systemTitle.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get systemTitle;

  /// No description provided for @systemWhat.
  ///
  /// In en, this message translates to:
  /// **'See how busy this device is and which program is in front, and lock it, put it to sleep, restart it or shut it down.'**
  String get systemWhat;

  /// No description provided for @maySystem.
  ///
  /// In en, this message translates to:
  /// **'see how it runs, lock it and turn it off'**
  String get maySystem;

  /// No description provided for @computerOpen.
  ///
  /// In en, this message translates to:
  /// **'Control without the screen'**
  String get computerOpen;

  /// No description provided for @computerGone.
  ///
  /// In en, this message translates to:
  /// **'{name} is not connected, or no longer lets this device do this.'**
  String computerGone(String name);

  /// No description provided for @computerFailed.
  ///
  /// In en, this message translates to:
  /// **'{name} did not do it'**
  String computerFailed(String name);

  /// No description provided for @commandSent.
  ///
  /// In en, this message translates to:
  /// **'Sent to {name}'**
  String commandSent(String name);

  /// No description provided for @nothingPlays.
  ///
  /// In en, this message translates to:
  /// **'Nothing is playing.'**
  String get nothingPlays;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @nextTrack.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get nextTrack;

  /// No description provided for @previousTrack.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get previousTrack;

  /// No description provided for @playPosition.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get playPosition;

  /// No description provided for @volumeMain.
  ///
  /// In en, this message translates to:
  /// **'Main volume'**
  String get volumeMain;

  /// No description provided for @volumeSystem.
  ///
  /// In en, this message translates to:
  /// **'System sounds'**
  String get volumeSystem;

  /// No description provided for @volumeNone.
  ///
  /// In en, this message translates to:
  /// **'This computer has no sound output, or doesn\'t tell its volume.'**
  String get volumeNone;

  /// No description provided for @mute.
  ///
  /// In en, this message translates to:
  /// **'Mute {name}'**
  String mute(String name);

  /// No description provided for @unmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute {name}'**
  String unmute(String name);

  /// No description provided for @loadTitle.
  ///
  /// In en, this message translates to:
  /// **'How busy it is'**
  String get loadTitle;

  /// No description provided for @loadCpu.
  ///
  /// In en, this message translates to:
  /// **'Processor'**
  String get loadCpu;

  /// No description provided for @loadGpu.
  ///
  /// In en, this message translates to:
  /// **'Graphics card'**
  String get loadGpu;

  /// No description provided for @loadMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get loadMemory;

  /// No description provided for @loadHeat.
  ///
  /// In en, this message translates to:
  /// **'Temperature'**
  String get loadHeat;

  /// No description provided for @loadBoard.
  ///
  /// In en, this message translates to:
  /// **'Board'**
  String get loadBoard;

  /// No description provided for @loadNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get loadNetwork;

  /// No description provided for @loadDisk.
  ///
  /// In en, this message translates to:
  /// **'Disk'**
  String get loadDisk;

  /// No description provided for @loadRead.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get loadRead;

  /// No description provided for @loadWrite.
  ///
  /// In en, this message translates to:
  /// **'Write'**
  String get loadWrite;

  /// No description provided for @loadUnknown.
  ///
  /// In en, this message translates to:
  /// **'Its system doesn\'t tell'**
  String get loadUnknown;

  /// No description provided for @powerTitle.
  ///
  /// In en, this message translates to:
  /// **'Power'**
  String get powerTitle;

  /// No description provided for @powerNone.
  ///
  /// In en, this message translates to:
  /// **'This computer lets nothing be done here without a password.'**
  String get powerNone;

  /// No description provided for @powerLock.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get powerLock;

  /// No description provided for @powerSleep.
  ///
  /// In en, this message translates to:
  /// **'Sleep'**
  String get powerSleep;

  /// No description provided for @powerRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get powerRestart;

  /// No description provided for @powerOff.
  ///
  /// In en, this message translates to:
  /// **'Shut down'**
  String get powerOff;

  /// No description provided for @powerRestartAsk.
  ///
  /// In en, this message translates to:
  /// **'Restart {name}?'**
  String powerRestartAsk(String name);

  /// No description provided for @powerOffAsk.
  ///
  /// In en, this message translates to:
  /// **'Shut down {name}?'**
  String powerOffAsk(String name);

  /// No description provided for @powerAskHow.
  ///
  /// In en, this message translates to:
  /// **'Save what is open on it first.'**
  String get powerAskHow;

  /// No description provided for @wake.
  ///
  /// In en, this message translates to:
  /// **'Wake it up'**
  String get wake;

  /// No description provided for @wakeHow.
  ///
  /// In en, this message translates to:
  /// **'Works only with Wake-on-LAN turned on in its BIOS and network card settings.'**
  String get wakeHow;

  /// No description provided for @wakeSent.
  ///
  /// In en, this message translates to:
  /// **'Sent. {name} can take a minute to appear.'**
  String wakeSent(String name);

  /// No description provided for @wakeFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send it. Check that this device is on the same network.'**
  String get wakeFailed;

  /// No description provided for @noticesTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get noticesTitle;

  /// No description provided for @noticesWhat.
  ///
  /// In en, this message translates to:
  /// **'Read the notifications of this device, and answer messages in them.'**
  String get noticesWhat;

  /// No description provided for @mayNotices.
  ///
  /// In en, this message translates to:
  /// **'read its notifications'**
  String get mayNotices;

  /// No description provided for @cameraTitle.
  ///
  /// In en, this message translates to:
  /// **'Camera and microphone'**
  String get cameraTitle;

  /// No description provided for @cameraWhat.
  ///
  /// In en, this message translates to:
  /// **'Be the camera and microphone of this device, as if plugged in.'**
  String get cameraWhat;

  /// No description provided for @mayCamera.
  ///
  /// In en, this message translates to:
  /// **'be its camera and microphone'**
  String get mayCamera;

  /// No description provided for @sendClipboard.
  ///
  /// In en, this message translates to:
  /// **'Send clipboard'**
  String get sendClipboard;

  /// No description provided for @clipboardSent.
  ///
  /// In en, this message translates to:
  /// **'Sent. Paste it on {name}.'**
  String clipboardSent(String name);

  /// No description provided for @clipboardNotSent.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the clipboard to {name}. Try again.'**
  String clipboardNotSent(String name);

  /// No description provided for @clipboardEmpty.
  ///
  /// In en, this message translates to:
  /// **'There is no text or picture in the clipboard, or this system didn\'t let Zero Link read it.'**
  String get clipboardEmpty;

  /// No description provided for @clipboardSecret.
  ///
  /// In en, this message translates to:
  /// **'This is marked as secret, so Zero Link doesn\'t send it.'**
  String get clipboardSecret;

  /// No description provided for @clipboardTooLong.
  ///
  /// In en, this message translates to:
  /// **'This is too large. Zero Link sends text up to 1 MB and pictures up to 32 MB.'**
  String get clipboardTooLong;

  /// No description provided for @sendFiles.
  ///
  /// In en, this message translates to:
  /// **'Send files'**
  String get sendFiles;

  /// No description provided for @sharingNeedsUpdate.
  ///
  /// In en, this message translates to:
  /// **'{name} has an older Zero Link. Update it there to send files and share the clipboard.'**
  String sharingNeedsUpdate(String name);

  /// No description provided for @offerTitle.
  ///
  /// In en, this message translates to:
  /// **'{name} wants to send you files'**
  String offerTitle(String name);

  /// No description provided for @offerSize.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file} other{{count} files}}, {size}'**
  String offerSize(int count, String size);

  /// No description provided for @andMore.
  ///
  /// In en, this message translates to:
  /// **'and {count} more'**
  String andMore(int count);

  /// No description provided for @filesAndMore.
  ///
  /// In en, this message translates to:
  /// **'{name} and {count} more'**
  String filesAndMore(String name, int count);

  /// No description provided for @offerDownloads.
  ///
  /// In en, this message translates to:
  /// **'They will be in your Downloads. Nothing there is replaced.'**
  String get offerDownloads;

  /// No description provided for @offerFilesApp.
  ///
  /// In en, this message translates to:
  /// **'They will be in the folder of Zero Link in the Files app. Nothing there is replaced.'**
  String get offerFilesApp;

  /// No description provided for @offerFolder.
  ///
  /// In en, this message translates to:
  /// **'They will be in {folder}. Nothing there is replaced.'**
  String offerFolder(String folder);

  /// No description provided for @accept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get accept;

  /// No description provided for @refuse.
  ///
  /// In en, this message translates to:
  /// **'Refuse'**
  String get refuse;

  /// No description provided for @receiving.
  ///
  /// In en, this message translates to:
  /// **'Receiving'**
  String get receiving;

  /// No description provided for @sending.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get sending;

  /// No description provided for @sharePaused.
  ///
  /// In en, this message translates to:
  /// **'{done}. The link is lost. This goes on when the devices are linked again and Zero Link is open on both.'**
  String sharePaused(String done);

  /// No description provided for @shareAsked.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {name} to accept. If it doesn\'t ask, open Zero Link there.'**
  String shareAsked(String name);

  /// No description provided for @shareSent.
  ///
  /// In en, this message translates to:
  /// **'Sent to {name}'**
  String shareSent(String name);

  /// No description provided for @shareReceived.
  ///
  /// In en, this message translates to:
  /// **'Received from {name}'**
  String shareReceived(String name);

  /// No description provided for @shareRefused.
  ///
  /// In en, this message translates to:
  /// **'{name} refused'**
  String shareRefused(String name);

  /// No description provided for @shareCancelled.
  ///
  /// In en, this message translates to:
  /// **'{name} cancelled'**
  String shareCancelled(String name);

  /// No description provided for @shareNoSpace.
  ///
  /// In en, this message translates to:
  /// **'No space left on {name}'**
  String shareNoSpace(String name);

  /// No description provided for @shareNoSpaceHere.
  ///
  /// In en, this message translates to:
  /// **'No space left on this device'**
  String get shareNoSpaceHere;

  /// No description provided for @shareNotSaved.
  ///
  /// In en, this message translates to:
  /// **'{name} couldn\'t save it'**
  String shareNotSaved(String name);

  /// No description provided for @shareNotSavedHere.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save it on this device'**
  String get shareNotSavedHere;

  /// No description provided for @shareUnreadable.
  ///
  /// In en, this message translates to:
  /// **'A file could not be read, or was changed'**
  String get shareUnreadable;

  /// No description provided for @shareUnavailable.
  ///
  /// In en, this message translates to:
  /// **'{name} can\'t take files right now. Open Zero Link there, answer what it asks, and try again.'**
  String shareUnavailable(String name);

  /// No description provided for @tooManyFiles.
  ///
  /// In en, this message translates to:
  /// **'Too many files. Choose up to {count} at once.'**
  String tooManyFiles(int count);

  /// No description provided for @offersChannel.
  ///
  /// In en, this message translates to:
  /// **'Files to accept'**
  String get offersChannel;

  /// No description provided for @offerNotice.
  ///
  /// In en, this message translates to:
  /// **'{files}. Open Zero Link to accept or refuse.'**
  String offerNotice(String files);

  /// No description provided for @shareTo.
  ///
  /// In en, this message translates to:
  /// **'Send to'**
  String get shareTo;

  /// No description provided for @shareNobody.
  ///
  /// In en, this message translates to:
  /// **'No linked device can take files now. Open Zero Link on the other device.'**
  String get shareNobody;

  /// No description provided for @sharePreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing the files…'**
  String get sharePreparing;

  /// No description provided for @shareFailed.
  ///
  /// In en, this message translates to:
  /// **'The other app didn\'t hand over the files. There may be no space left here.'**
  String get shareFailed;

  /// No description provided for @shareOnlyFiles.
  ///
  /// In en, this message translates to:
  /// **'Zero Link takes files from other apps. To send text, copy it and use “{button}”.'**
  String shareOnlyFiles(String button);

  /// No description provided for @fileOtherDrive.
  ///
  /// In en, this message translates to:
  /// **'This is on another drive. Nothing was moved: copy it there instead.'**
  String get fileOtherDrive;

  /// No description provided for @fileImage.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get fileImage;

  /// No description provided for @fileVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get fileVideo;

  /// No description provided for @fileAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get fileAudio;

  /// No description provided for @fileDocument.
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get fileDocument;

  /// No description provided for @fileCode.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get fileCode;

  /// No description provided for @fileText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get fileText;

  /// No description provided for @fileArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get fileArchive;

  /// No description provided for @fileProgram.
  ///
  /// In en, this message translates to:
  /// **'Program'**
  String get fileProgram;

  /// No description provided for @fileOther.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get fileOther;

  /// No description provided for @filesView.
  ///
  /// In en, this message translates to:
  /// **'View and sort'**
  String get filesView;

  /// No description provided for @filesList.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get filesList;

  /// No description provided for @filesGrid.
  ///
  /// In en, this message translates to:
  /// **'Grid'**
  String get filesGrid;

  /// No description provided for @filesItemSize.
  ///
  /// In en, this message translates to:
  /// **'Item size'**
  String get filesItemSize;

  /// No description provided for @filesSortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get filesSortBy;

  /// No description provided for @filesSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get filesSize;

  /// No description provided for @filesDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get filesDate;

  /// No description provided for @filesType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get filesType;

  /// No description provided for @filesUp.
  ///
  /// In en, this message translates to:
  /// **'Ascending'**
  String get filesUp;

  /// No description provided for @filesDown.
  ///
  /// In en, this message translates to:
  /// **'Descending'**
  String get filesDown;

  /// No description provided for @filesMore.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get filesMore;

  /// No description provided for @filesMove.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get filesMove;

  /// No description provided for @filesMoveHere.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{Moving {count} items. Open the folder they go to.}}'**
  String filesMoveHere(int count);

  /// No description provided for @filesCopyHere.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item to copy here} other{{count} items to copy here}}'**
  String filesCopyHere(int count);

  /// No description provided for @filePreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get filePreview;

  /// No description provided for @fileNext.
  ///
  /// In en, this message translates to:
  /// **'Next file'**
  String get fileNext;

  /// No description provided for @filePrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous file'**
  String get filePrevious;

  /// No description provided for @previewNone.
  ///
  /// In en, this message translates to:
  /// **'There is no preview for this kind of file.'**
  String get previewNone;

  /// No description provided for @previewTooBig.
  ///
  /// In en, this message translates to:
  /// **'This file is too large for a preview.'**
  String get previewTooBig;

  /// No description provided for @previewAsk.
  ///
  /// In en, this message translates to:
  /// **'{size} must be loaded first to show it.'**
  String previewAsk(String size);

  /// No description provided for @previewLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get previewLoading;

  /// No description provided for @previewLoad.
  ///
  /// In en, this message translates to:
  /// **'Load'**
  String get previewLoad;

  /// No description provided for @previewCut.
  ///
  /// In en, this message translates to:
  /// **'Only the first {size} are shown.'**
  String previewCut(String size);

  /// No description provided for @previewBroken.
  ///
  /// In en, this message translates to:
  /// **'This picture can\'t be shown.'**
  String get previewBroken;

  /// No description provided for @screenGesturesEvery.
  ///
  /// In en, this message translates to:
  /// **'Every finger touches there as it does here, up to ten at once\nTo zoom the picture here, open More in the toolbar. Then drag the scrollbars to move it'**
  String get screenGesturesEvery;

  /// No description provided for @screenGesturesPen.
  ///
  /// In en, this message translates to:
  /// **'A pen draws there with its pressure, tilt and eraser'**
  String get screenGesturesPen;

  /// No description provided for @captureMouse.
  ///
  /// In en, this message translates to:
  /// **'Capture the mouse, for games'**
  String get captureMouse;

  /// No description provided for @mouseCaptured.
  ///
  /// In en, this message translates to:
  /// **'The mouse works only on {name} now. Ctrl+Alt+Shift+Q gives it back.'**
  String mouseCaptured(String name);

  /// No description provided for @captureFailed.
  ///
  /// In en, this message translates to:
  /// **'The desktop of this device does not let apps capture the mouse. On Linux it has to be a Wayland desktop.'**
  String get captureFailed;

  /// No description provided for @inputOptions.
  ///
  /// In en, this message translates to:
  /// **'Pointer, zoom and controller'**
  String get inputOptions;

  /// No description provided for @zoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get zoomIn;

  /// No description provided for @zoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get zoomOut;

  /// No description provided for @wholeScreen.
  ///
  /// In en, this message translates to:
  /// **'Whole screen'**
  String get wholeScreen;

  /// No description provided for @follow.
  ///
  /// In en, this message translates to:
  /// **'When zoomed in, the picture moves with the pointer'**
  String get follow;

  /// No description provided for @followEdge.
  ///
  /// In en, this message translates to:
  /// **'When the pointer gets to the edge of the picture'**
  String get followEdge;

  /// No description provided for @followCentre.
  ///
  /// In en, this message translates to:
  /// **'Always, so that the pointer stays in the middle'**
  String get followCentre;

  /// No description provided for @followOff.
  ///
  /// In en, this message translates to:
  /// **'Never. Move it yourself, also with the scrollbars'**
  String get followOff;

  /// No description provided for @screenGesturesViewMouse.
  ///
  /// In en, this message translates to:
  /// **'Ctrl+wheel, or pinch on a touchpad: zoom the picture, only here\nWheel, or slide with two fingers on a touchpad: move the zoomed picture'**
  String get screenGesturesViewMouse;

  /// No description provided for @pointerSpeed.
  ///
  /// In en, this message translates to:
  /// **'Pointer speed'**
  String get pointerSpeed;

  /// No description provided for @pointerAcceleration.
  ///
  /// In en, this message translates to:
  /// **'Faster when you move fast'**
  String get pointerAcceleration;

  /// No description provided for @pointerCurve.
  ///
  /// In en, this message translates to:
  /// **'To the right: how fast your hand moves. Up: how fast the pointer goes. For touchpad mode and a captured mouse.'**
  String get pointerCurve;

  /// No description provided for @controllerSize.
  ///
  /// In en, this message translates to:
  /// **'Size of the on-screen controller'**
  String get controllerSize;

  /// No description provided for @controllerHow.
  ///
  /// In en, this message translates to:
  /// **'A game controller connected to this device also works there'**
  String get controllerHow;

  /// No description provided for @controllerHowPhone.
  ///
  /// In en, this message translates to:
  /// **'A game controller connected to this device also works there, and so does the one on this screen\nTap a stick, then hold it: press the stick in'**
  String get controllerHowPhone;

  /// No description provided for @leftStick.
  ///
  /// In en, this message translates to:
  /// **'Left stick'**
  String get leftStick;

  /// No description provided for @rightStick.
  ///
  /// In en, this message translates to:
  /// **'Right stick'**
  String get rightStick;

  /// No description provided for @padUp.
  ///
  /// In en, this message translates to:
  /// **'Up'**
  String get padUp;

  /// No description provided for @padDown.
  ///
  /// In en, this message translates to:
  /// **'Down'**
  String get padDown;

  /// No description provided for @padLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get padLeft;

  /// No description provided for @padLayout.
  ///
  /// In en, this message translates to:
  /// **'Controller layout'**
  String get padLayout;

  /// No description provided for @padRetro.
  ///
  /// In en, this message translates to:
  /// **'Retro'**
  String get padRetro;

  /// No description provided for @padEdit.
  ///
  /// In en, this message translates to:
  /// **'Arrange the controller'**
  String get padEdit;

  /// No description provided for @padEditHow.
  ///
  /// In en, this message translates to:
  /// **'Drag a button to move it, or tap it to change its size. Sideways and upright are arranged separately.'**
  String get padEditHow;

  /// No description provided for @padHide.
  ///
  /// In en, this message translates to:
  /// **'Hide this one'**
  String get padHide;

  /// No description provided for @padAdd.
  ///
  /// In en, this message translates to:
  /// **'Add a button'**
  String get padAdd;

  /// No description provided for @padCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy as a new layout'**
  String get padCopy;

  /// No description provided for @padMovePanel.
  ///
  /// In en, this message translates to:
  /// **'Move this panel up or down'**
  String get padMovePanel;

  /// No description provided for @padFold.
  ///
  /// In en, this message translates to:
  /// **'Show only the first line of this panel'**
  String get padFold;

  /// No description provided for @padUnfold.
  ///
  /// In en, this message translates to:
  /// **'Show all of this panel'**
  String get padUnfold;

  /// No description provided for @controllerOpacity.
  ///
  /// In en, this message translates to:
  /// **'Visibility of the on-screen controller'**
  String get controllerOpacity;

  /// No description provided for @padCross.
  ///
  /// In en, this message translates to:
  /// **'Direction buttons'**
  String get padCross;

  /// No description provided for @padButtons.
  ///
  /// In en, this message translates to:
  /// **'Four buttons on the right'**
  String get padButtons;

  /// No description provided for @padRight.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get padRight;

  /// No description provided for @gyro.
  ///
  /// In en, this message translates to:
  /// **'Turn this device to steer, while a controller is in use'**
  String get gyro;

  /// No description provided for @gyroStick.
  ///
  /// In en, this message translates to:
  /// **'Right stick'**
  String get gyroStick;

  /// No description provided for @gyroMouse.
  ///
  /// In en, this message translates to:
  /// **'Mouse'**
  String get gyroMouse;

  /// No description provided for @gyroSpeed.
  ///
  /// In en, this message translates to:
  /// **'How much turning steers'**
  String get gyroSpeed;

  /// No description provided for @gyroMissing.
  ///
  /// In en, this message translates to:
  /// **'This device cannot tell how it is turned.'**
  String get gyroMissing;

  /// No description provided for @controllerMissing.
  ///
  /// In en, this message translates to:
  /// **'{name} needs a driver for controllers'**
  String controllerMissing(String name);

  /// No description provided for @controllerNeeds.
  ///
  /// In en, this message translates to:
  /// **'Zero Link can be a game controller for {name}, but Windows needs the ViGEmBus driver for that. Install it on {name}, then turn the controller on again here.'**
  String controllerNeeds(String name);

  /// No description provided for @controllerDriverWhy.
  ///
  /// In en, this message translates to:
  /// **'Its maker no longer looks after it, though it still works. So Zero Link does not bring it, and you decide.'**
  String get controllerDriverWhy;

  /// No description provided for @controllerCheck.
  ///
  /// In en, this message translates to:
  /// **'Game controllers'**
  String get controllerCheck;

  /// No description provided for @controllerDriverWhat.
  ///
  /// In en, this message translates to:
  /// **'Lets controllers of linked devices work in the games on this PC'**
  String get controllerDriverWhat;

  /// No description provided for @viewOptions.
  ///
  /// In en, this message translates to:
  /// **'Picture, sound and display'**
  String get viewOptions;

  /// No description provided for @hideToolbar.
  ///
  /// In en, this message translates to:
  /// **'Hide the toolbar'**
  String get hideToolbar;

  /// No description provided for @showToolbar.
  ///
  /// In en, this message translates to:
  /// **'Show the toolbar'**
  String get showToolbar;

  /// No description provided for @toolbarAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Toolbar where there is room'**
  String get toolbarAutomatic;

  /// No description provided for @toolbarLeft.
  ///
  /// In en, this message translates to:
  /// **'Toolbar on the left'**
  String get toolbarLeft;

  /// No description provided for @toolbarTop.
  ///
  /// In en, this message translates to:
  /// **'Toolbar at the top'**
  String get toolbarTop;

  /// No description provided for @toolbarRight.
  ///
  /// In en, this message translates to:
  /// **'Toolbar on the right'**
  String get toolbarRight;

  /// No description provided for @toolbarBottom.
  ///
  /// In en, this message translates to:
  /// **'Toolbar at the bottom'**
  String get toolbarBottom;

  /// No description provided for @receiveTitle.
  ///
  /// In en, this message translates to:
  /// **'What arrives here'**
  String get receiveTitle;

  /// No description provided for @receiveHow.
  ///
  /// In en, this message translates to:
  /// **'More looks better and needs a faster link. If the picture fails on this device, choose a smaller one.'**
  String get receiveHow;

  /// No description provided for @pictureSize.
  ///
  /// In en, this message translates to:
  /// **'Picture size'**
  String get pictureSize;

  /// No description provided for @pictureRate.
  ///
  /// In en, this message translates to:
  /// **'Pictures per second'**
  String get pictureRate;

  /// No description provided for @pictureQuality.
  ///
  /// In en, this message translates to:
  /// **'Picture quality'**
  String get pictureQuality;

  /// No description provided for @soundQuality.
  ///
  /// In en, this message translates to:
  /// **'Sound quality'**
  String get soundQuality;

  /// No description provided for @upToPixels.
  ///
  /// In en, this message translates to:
  /// **'Up to {pixels} pixels'**
  String upToPixels(String pixels);

  /// No description provided for @hertz.
  ///
  /// In en, this message translates to:
  /// **'{number} Hz'**
  String hertz(String number);

  /// No description provided for @qualityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get qualityLow;

  /// No description provided for @qualityMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get qualityMedium;

  /// No description provided for @qualityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get qualityHigh;

  /// No description provided for @qualityHighest.
  ///
  /// In en, this message translates to:
  /// **'Highest'**
  String get qualityHighest;

  /// No description provided for @displayOf.
  ///
  /// In en, this message translates to:
  /// **'The display of {name}'**
  String displayOf(String name);

  /// No description provided for @fitDisplay.
  ///
  /// In en, this message translates to:
  /// **'Fit it to this device'**
  String get fitDisplay;

  /// No description provided for @displaySize.
  ///
  /// In en, this message translates to:
  /// **'Display size'**
  String get displaySize;

  /// No description provided for @displayRate.
  ///
  /// In en, this message translates to:
  /// **'Refresh rate'**
  String get displayRate;

  /// No description provided for @displayComesBack.
  ///
  /// In en, this message translates to:
  /// **'It goes back to how it was when you stop viewing.'**
  String get displayComesBack;

  /// No description provided for @displayStays.
  ///
  /// In en, this message translates to:
  /// **'This is an extra display. It keeps this size until somebody changes it.'**
  String get displayStays;

  /// No description provided for @extraDisplay.
  ///
  /// In en, this message translates to:
  /// **'Extra display'**
  String get extraDisplay;

  /// No description provided for @extraDisplayHow.
  ///
  /// In en, this message translates to:
  /// **'Adds displays to this PC that linked devices can show, like more monitors. Add one for each device.'**
  String get extraDisplayHow;

  /// No description provided for @extraDisplayFirst.
  ///
  /// In en, this message translates to:
  /// **'Windows asks for permission each time a display is added or removed. The first time it also asks whether to trust the driver from SignPath Foundation.'**
  String get extraDisplayFirst;

  /// No description provided for @extraNotAdded.
  ///
  /// In en, this message translates to:
  /// **'The driver was not installed. Allow it in both Windows questions.'**
  String get extraNotAdded;

  /// No description provided for @extraNoMore.
  ///
  /// In en, this message translates to:
  /// **'There are no more displays to add. Allow it if Windows asks. There can be 16 at most.'**
  String get extraNoMore;

  /// No description provided for @addOneDisplay.
  ///
  /// In en, this message translates to:
  /// **'Add a display'**
  String get addOneDisplay;

  /// No description provided for @removeThisDisplay.
  ///
  /// In en, this message translates to:
  /// **'Remove this display'**
  String get removeThisDisplay;

  /// No description provided for @extraPlace.
  ///
  /// In en, this message translates to:
  /// **'They stay until you remove them, with their size and place, whoever looks at them. Move them in the display settings of this PC.'**
  String get extraPlace;

  /// No description provided for @extraSpare.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 more display is made but not used, which can slow this PC.} other{{count} more displays are made but not used, which can slow this PC.}}'**
  String extraSpare(int count);

  /// No description provided for @extraRemoveSpare.
  ///
  /// In en, this message translates to:
  /// **'Take them out'**
  String get extraRemoveSpare;

  /// No description provided for @extraUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This desktop cannot add displays. KDE Plasma 6, GNOME, Sway and Hyprland can.'**
  String get extraUnsupported;

  /// No description provided for @extraLacksSizes.
  ///
  /// In en, this message translates to:
  /// **'The driver on this PC only has the shapes of monitors, such as 16:9.'**
  String get extraLacksSizes;

  /// No description provided for @extraAddSizes.
  ///
  /// In en, this message translates to:
  /// **'Add the sizes of tablets'**
  String get extraAddSizes;

  /// No description provided for @displayNotChanged.
  ///
  /// In en, this message translates to:
  /// **'The display was not changed: {error}'**
  String displayNotChanged(String error);

  /// No description provided for @checkIphone.
  ///
  /// In en, this message translates to:
  /// **'Control an iPhone or iPad'**
  String get checkIphone;

  /// No description provided for @checkIphoneWhat.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth, over which this PC acts as their mouse and keyboard.'**
  String get checkIphoneWhat;

  /// No description provided for @checkExtensionWhat.
  ///
  /// In en, this message translates to:
  /// **'The part of the app that iOS sends the picture of the screen to.'**
  String get checkExtensionWhat;

  /// No description provided for @checkHevc.
  ///
  /// In en, this message translates to:
  /// **'HEVC video'**
  String get checkHevc;

  /// No description provided for @checkHevcWhat.
  ///
  /// In en, this message translates to:
  /// **'Sees other screens with less data. Without it H.264 is used, and everything works.'**
  String get checkHevcWhat;

  /// No description provided for @checkHevcWhy.
  ///
  /// In en, this message translates to:
  /// **'Microsoft sells it in its store, so this app cannot bring it. The graphics chip has to know HEVC too.'**
  String get checkHevcWhy;

  /// No description provided for @checkDeckWhat.
  ///
  /// In en, this message translates to:
  /// **'Another device opens files and websites here.'**
  String get checkDeckWhat;

  /// No description provided for @deckOpen.
  ///
  /// In en, this message translates to:
  /// **'Macro Deck (shortcut buttons)'**
  String get deckOpen;

  /// No description provided for @deckOf.
  ///
  /// In en, this message translates to:
  /// **'Buttons for {name}'**
  String deckOf(String name);

  /// No description provided for @deckEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit the buttons'**
  String get deckEdit;

  /// No description provided for @deckStop.
  ///
  /// In en, this message translates to:
  /// **'Stop what runs'**
  String get deckStop;

  /// No description provided for @deckMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get deckMore;

  /// No description provided for @deckGrid.
  ///
  /// In en, this message translates to:
  /// **'Size of the grid'**
  String get deckGrid;

  /// No description provided for @deckColumns.
  ///
  /// In en, this message translates to:
  /// **'Buttons across'**
  String get deckColumns;

  /// No description provided for @deckRows.
  ///
  /// In en, this message translates to:
  /// **'Rows on the screen'**
  String get deckRows;

  /// No description provided for @deckExport.
  ///
  /// In en, this message translates to:
  /// **'Save as a file'**
  String get deckExport;

  /// No description provided for @deckExportTo.
  ///
  /// In en, this message translates to:
  /// **'Send as a file to {name}'**
  String deckExportTo(String name);

  /// No description provided for @deckExported.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get deckExported;

  /// No description provided for @deckExportFailed.
  ///
  /// In en, this message translates to:
  /// **'The file could not be written'**
  String get deckExportFailed;

  /// No description provided for @deckImport.
  ///
  /// In en, this message translates to:
  /// **'Add from a file'**
  String get deckImport;

  /// No description provided for @deckImportHow.
  ///
  /// In en, this message translates to:
  /// **'Choose a file that Zero Link saved. You see what its buttons do before anything is kept.'**
  String get deckImportHow;

  /// No description provided for @deckImportRisky.
  ///
  /// In en, this message translates to:
  /// **'Its buttons press keys, type, or open programs, which can do anything on the computer. Keep it only if you trust where it is from.'**
  String get deckImportRisky;

  /// No description provided for @deckImportAdd.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Add this page} other{Add these {count} pages}}'**
  String deckImportAdd(int count);

  /// No description provided for @deckImportEmpty.
  ///
  /// In en, this message translates to:
  /// **'No button'**
  String get deckImportEmpty;

  /// No description provided for @deckNotOne.
  ///
  /// In en, this message translates to:
  /// **'This is not a deck that Zero Link saved, or the file is damaged.'**
  String get deckNotOne;

  /// No description provided for @deckTooBig.
  ///
  /// In en, this message translates to:
  /// **'This is larger than a deck can be.'**
  String get deckTooBig;

  /// No description provided for @deckUnknownAct.
  ///
  /// In en, this message translates to:
  /// **'This version does not know the action “{what}”. Nothing was added.'**
  String deckUnknownAct(String what);

  /// No description provided for @deckWrongAct.
  ///
  /// In en, this message translates to:
  /// **'An action “{what}” is not written right.'**
  String deckWrongAct(String what);

  /// No description provided for @deckSamePage.
  ///
  /// In en, this message translates to:
  /// **'Two pages are named “{what}”.'**
  String deckSamePage(String what);

  /// No description provided for @deckNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'{name} does not allow: {what}'**
  String deckNotAllowed(String name, String what);

  /// No description provided for @deckNoPage.
  ///
  /// In en, this message translates to:
  /// **'There is no page “{what}”.'**
  String deckNoPage(String what);

  /// No description provided for @deckAway.
  ///
  /// In en, this message translates to:
  /// **'{name} is not connected'**
  String deckAway(String name);

  /// No description provided for @deckEmpty.
  ///
  /// In en, this message translates to:
  /// **'No button here yet'**
  String get deckEmpty;

  /// No description provided for @deckMoveHow.
  ///
  /// In en, this message translates to:
  /// **'Tap a button to change it. Hold it and drag to move it.'**
  String get deckMoveHow;

  /// No description provided for @deckNewButton.
  ///
  /// In en, this message translates to:
  /// **'Add a button'**
  String get deckNewButton;

  /// No description provided for @deckNoName.
  ///
  /// In en, this message translates to:
  /// **'Button without a name'**
  String get deckNoName;

  /// No description provided for @deckEditButton.
  ///
  /// In en, this message translates to:
  /// **'Edit button'**
  String get deckEditButton;

  /// No description provided for @deckEditPage.
  ///
  /// In en, this message translates to:
  /// **'Name and program of this page'**
  String get deckEditPage;

  /// No description provided for @deckEarlier.
  ///
  /// In en, this message translates to:
  /// **'Move earlier'**
  String get deckEarlier;

  /// No description provided for @deckLater.
  ///
  /// In en, this message translates to:
  /// **'Move later'**
  String get deckLater;

  /// No description provided for @deckLabel.
  ///
  /// In en, this message translates to:
  /// **'Name on the button'**
  String get deckLabel;

  /// No description provided for @deckIcon.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get deckIcon;

  /// No description provided for @deckColor.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get deckColor;

  /// No description provided for @deckColorName.
  ///
  /// In en, this message translates to:
  /// **'{color, select, blue{Blue} teal{Teal} orange{Orange} pink{Pink} violet{Violet} other{Grey}}'**
  String deckColorName(String color);

  /// No description provided for @deckDoes.
  ///
  /// In en, this message translates to:
  /// **'What it does, in this order'**
  String get deckDoes;

  /// No description provided for @deckAddAct.
  ///
  /// In en, this message translates to:
  /// **'Add an action'**
  String get deckAddAct;

  /// No description provided for @deckAct.
  ///
  /// In en, this message translates to:
  /// **'Action'**
  String get deckAct;

  /// No description provided for @deckKind.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, keys{Press keys} text{Type text} player{Music and video} volume{Volume} power{Lock and power} open{Open a program, file or website} page{Go to a page} wait{Wait} other{Script}}'**
  String deckKind(String kind);

  /// No description provided for @deckKindTitle.
  ///
  /// In en, this message translates to:
  /// **'Action'**
  String get deckKindTitle;

  /// No description provided for @deckChoose.
  ///
  /// In en, this message translates to:
  /// **'What to do with it'**
  String get deckChoose;

  /// No description provided for @deckKey.
  ///
  /// In en, this message translates to:
  /// **'Key'**
  String get deckKey;

  /// No description provided for @deckKeyNone.
  ///
  /// In en, this message translates to:
  /// **'Only the ones above'**
  String get deckKeyNone;

  /// No description provided for @deckKeyMissing.
  ///
  /// In en, this message translates to:
  /// **'Choose at least one key'**
  String get deckKeyMissing;

  /// No description provided for @deckText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get deckText;

  /// No description provided for @deckMissing.
  ///
  /// In en, this message translates to:
  /// **'This is missing or too long'**
  String get deckMissing;

  /// No description provided for @deckLouder.
  ///
  /// In en, this message translates to:
  /// **'Louder'**
  String get deckLouder;

  /// No description provided for @deckQuieter.
  ///
  /// In en, this message translates to:
  /// **'Quieter'**
  String get deckQuieter;

  /// No description provided for @deckVolumeTo.
  ///
  /// In en, this message translates to:
  /// **'Set to'**
  String get deckVolumeTo;

  /// No description provided for @deckMute.
  ///
  /// In en, this message translates to:
  /// **'Mute or unmute'**
  String get deckMute;

  /// No description provided for @deckPercent.
  ///
  /// In en, this message translates to:
  /// **'Percent'**
  String get deckPercent;

  /// No description provided for @deckPercentWrong.
  ///
  /// In en, this message translates to:
  /// **'From 0 to 100'**
  String get deckPercentWrong;

  /// No description provided for @deckOfProgram.
  ///
  /// In en, this message translates to:
  /// **'Program (optional)'**
  String get deckOfProgram;

  /// No description provided for @deckOfProgramHow.
  ///
  /// In en, this message translates to:
  /// **'Empty for all sound, or a program such as spotify'**
  String get deckOfProgramHow;

  /// No description provided for @deckOpenWhat.
  ///
  /// In en, this message translates to:
  /// **'Program, file, folder or web address'**
  String get deckOpenWhat;

  /// No description provided for @deckOpenHow.
  ///
  /// In en, this message translates to:
  /// **'As it is named on that computer, such as notepad, firefox, /home/me/run.sh or https://example.com'**
  String get deckOpenHow;

  /// No description provided for @deckArguments.
  ///
  /// In en, this message translates to:
  /// **'Arguments of the program (optional)'**
  String get deckArguments;

  /// No description provided for @deckPage.
  ///
  /// In en, this message translates to:
  /// **'Page'**
  String get deckPage;

  /// No description provided for @deckSeconds.
  ///
  /// In en, this message translates to:
  /// **'Seconds'**
  String get deckSeconds;

  /// No description provided for @deckSecondsWrong.
  ///
  /// In en, this message translates to:
  /// **'From 0 to 600'**
  String get deckSecondsWrong;

  /// No description provided for @deckScript.
  ///
  /// In en, this message translates to:
  /// **'Script'**
  String get deckScript;

  /// No description provided for @deckScriptHow.
  ///
  /// In en, this message translates to:
  /// **'Runs on this device and can only do what buttons do. It ends by itself after 10 minutes.'**
  String get deckScriptHow;

  /// No description provided for @deckScriptFor.
  ///
  /// In en, this message translates to:
  /// **'Where a value can be unknown, it is ().'**
  String get deckScriptFor;

  /// No description provided for @scriptLine.
  ///
  /// In en, this message translates to:
  /// **'Line {line}: {why}'**
  String scriptLine(int line, String why);

  /// No description provided for @deckSaysOpen.
  ///
  /// In en, this message translates to:
  /// **'Opens {what}'**
  String deckSaysOpen(String what);

  /// No description provided for @deckSaysPage.
  ///
  /// In en, this message translates to:
  /// **'Goes to “{what}”'**
  String deckSaysPage(String what);

  /// No description provided for @deckSaysWait.
  ///
  /// In en, this message translates to:
  /// **'Waits {seconds} s'**
  String deckSaysWait(String seconds);

  /// No description provided for @deckSaysVolume.
  ///
  /// In en, this message translates to:
  /// **'Volume: {what}'**
  String deckSaysVolume(String what);

  /// No description provided for @deckPageName.
  ///
  /// In en, this message translates to:
  /// **'Name of the page'**
  String get deckPageName;

  /// No description provided for @deckPageNameWrong.
  ///
  /// In en, this message translates to:
  /// **'It needs a name that no other page has'**
  String get deckPageNameWrong;

  /// No description provided for @deckProgram.
  ///
  /// In en, this message translates to:
  /// **'Program (optional)'**
  String get deckProgram;

  /// No description provided for @deckProgramHow.
  ///
  /// In en, this message translates to:
  /// **'The page comes up by itself while this program is in front on the computer.'**
  String get deckProgramHow;

  /// No description provided for @deckSeen.
  ///
  /// In en, this message translates to:
  /// **'In front lately:'**
  String get deckSeen;

  /// No description provided for @deckDeletePageBody.
  ///
  /// In en, this message translates to:
  /// **'Its buttons go with it.'**
  String get deckDeletePageBody;

  /// No description provided for @videoFormat.
  ///
  /// In en, this message translates to:
  /// **'Video format'**
  String get videoFormat;

  /// No description provided for @videoAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get videoAutomatic;

  /// No description provided for @videoFormatHow.
  ///
  /// In en, this message translates to:
  /// **'HEVC gives the same picture with less data. Automatic uses it when the chips of both devices can, and H.264 otherwise.'**
  String get videoFormatHow;

  /// No description provided for @viewWhatIos.
  ///
  /// In en, this message translates to:
  /// **'Everything on it, including messages and passwords that appear, and what apps play. iOS asks you when someone starts to look, and only while Zero Link is open here. To stop, tap the red mark at the top of the screen.'**
  String get viewWhatIos;

  /// No description provided for @controlWhatIos.
  ///
  /// In en, this message translates to:
  /// **'Tap and type over Bluetooth, as iOS lets no app do that. The other device has to be close by, and you pair it in the Bluetooth settings of this one.'**
  String get controlWhatIos;

  /// No description provided for @iosExtensionMissing.
  ///
  /// In en, this message translates to:
  /// **'This copy of Zero Link can\'t show the screen: the tool that installed it left a part out. Install the .ipa again, and choose “Keep App Extensions” when SideStore or AltStore asks.'**
  String get iosExtensionMissing;

  /// No description provided for @iphoneControl.
  ///
  /// In en, this message translates to:
  /// **'Control {name} over Bluetooth'**
  String iphoneControl(String name);

  /// No description provided for @iphoneWhy.
  ///
  /// In en, this message translates to:
  /// **'iOS lets no app tap or type, but it accepts a Bluetooth touch screen, mouse and keyboard. This device acts as one.'**
  String get iphoneWhy;

  /// No description provided for @iphoneStarting.
  ///
  /// In en, this message translates to:
  /// **'Getting Bluetooth ready…'**
  String get iphoneStarting;

  /// No description provided for @iphoneWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {name}…'**
  String iphoneWaiting(String name);

  /// No description provided for @iphonePair.
  ///
  /// In en, this message translates to:
  /// **'On {name}, open Settings > Bluetooth and tap “{own}”.'**
  String iphonePair(String name, String own);

  /// No description provided for @iphoneZoom.
  ///
  /// In en, this message translates to:
  /// **'For taps, turn on Settings > Accessibility > Zoom there. If everything gets larger, double-tap with three fingers.'**
  String get iphoneZoom;

  /// No description provided for @iphonePointer.
  ///
  /// In en, this message translates to:
  /// **'If taps do nothing, turn on Settings > Accessibility > Touch > AssistiveTouch there, and choose “{mouse}” beside the picture.'**
  String iphonePointer(String mouse);

  /// No description provided for @iphoneAgain.
  ///
  /// In en, this message translates to:
  /// **'If “{own}” is in that list but does not connect, forget it there and pair again.'**
  String iphoneAgain(String own);

  /// No description provided for @iphoneAsks.
  ///
  /// In en, this message translates to:
  /// **'Does {name} show this number?'**
  String iphoneAsks(String name);

  /// No description provided for @iphoneAsksPlain.
  ///
  /// In en, this message translates to:
  /// **'A device wants to pair over Bluetooth. Is it {name}?'**
  String iphoneAsksPlain(String name);

  /// No description provided for @iphoneConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected to “{device}”. Taps and keys go there.'**
  String iphoneConnected(String device);

  /// No description provided for @iphoneOff.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth is off. Turn it on, then try again.'**
  String get iphoneOff;

  /// No description provided for @iphoneRefused.
  ///
  /// In en, this message translates to:
  /// **'Zero Link may not use Bluetooth. Allow “Nearby devices” for it in the settings of this device, then try again.'**
  String get iphoneRefused;

  /// No description provided for @iphoneUnsupported.
  ///
  /// In en, this message translates to:
  /// **'The Bluetooth of this device can\'t act as a keyboard. Use another computer or Android device to control {name}.'**
  String iphoneUnsupported(String name);

  /// No description provided for @iphoneFailed.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth did not start.'**
  String get iphoneFailed;

  /// No description provided for @iphoneNotFromHere.
  ///
  /// In en, this message translates to:
  /// **'iOS lets no app act as a Bluetooth mouse and keyboard. To control {name}, use Zero Link on Windows, Linux or Android.'**
  String iphoneNotFromHere(String name);

  /// No description provided for @iphoneAsMouse.
  ///
  /// In en, this message translates to:
  /// **'Use as a mouse'**
  String get iphoneAsMouse;

  /// No description provided for @iphoneAsFinger.
  ///
  /// In en, this message translates to:
  /// **'Use as a finger'**
  String get iphoneAsFinger;

  /// No description provided for @iphoneGestures.
  ///
  /// In en, this message translates to:
  /// **'Tap: tap there\nHold: long press\nHold, then slide: drag\nSlide with two fingers: scroll\nSlide: move the zoomed picture\nPinch: zoom'**
  String get iphoneGestures;

  /// No description provided for @iphoneKeys.
  ///
  /// In en, this message translates to:
  /// **'Win is Cmd there: Win+C copies, Win alone goes Home'**
  String get iphoneKeys;

  /// No description provided for @guardTitle.
  ///
  /// In en, this message translates to:
  /// **'Administrator questions and sign-in screen'**
  String get guardTitle;

  /// No description provided for @guardHow.
  ///
  /// In en, this message translates to:
  /// **'Lets the devices that control this PC also confirm Windows\' administrator questions, use programs that run as administrator, and use the lock and sign-in screen. Whoever holds such a device can then do everything here that an administrator can. Installs a small Windows service; turning this off removes it.'**
  String get guardHow;

  /// No description provided for @guardWhat.
  ///
  /// In en, this message translates to:
  /// **'For controlling administrator questions, programs that run as administrator, and the lock screen from another device. Leave it off if you do not need that.'**
  String get guardWhat;

  /// No description provided for @guardOn.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get guardOn;

  /// No description provided for @guardPlace.
  ///
  /// In en, this message translates to:
  /// **'Only possible when Zero Link is installed in Program Files, where other programs cannot change it. Run the installer again and keep the folder that it suggests.'**
  String get guardPlace;

  /// No description provided for @guardNobody.
  ///
  /// In en, this message translates to:
  /// **'First allow a linked device to see and control this PC.'**
  String get guardNobody;

  /// No description provided for @guardMay.
  ///
  /// In en, this message translates to:
  /// **'Allowed: {names}'**
  String guardMay(String names);

  /// No description provided for @guardAlso.
  ///
  /// In en, this message translates to:
  /// **'Also allow {names}'**
  String guardAlso(String names);

  /// No description provided for @guardNotChanged.
  ///
  /// In en, this message translates to:
  /// **'Nothing was changed. Windows, or Zero Link after it, was answered with No.'**
  String get guardNotChanged;

  /// No description provided for @protectedAsk.
  ///
  /// In en, this message translates to:
  /// **'{name} shows a protected screen: an administrator question, or the lock screen. A click there can give a program full rights on that PC. Go on only if you expected it.'**
  String protectedAsk(String name);

  /// No description provided for @protectedUse.
  ///
  /// In en, this message translates to:
  /// **'Use this screen'**
  String get protectedUse;

  /// No description provided for @protectedUsed.
  ///
  /// In en, this message translates to:
  /// **'You are using a protected screen of {name}'**
  String protectedUsed(String name);

  /// No description provided for @privacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get privacyPolicy;

  /// No description provided for @shellWhat.
  ///
  /// In en, this message translates to:
  /// **'The free app Shizuku lets Zero Link tap and type here, only while a device you allow controls this one. Android gives this right to no ordinary app. Shizuku passes it on, without root.'**
  String get shellWhat;

  /// No description provided for @shellStepGet.
  ///
  /// In en, this message translates to:
  /// **'Install Shizuku from Google Play.'**
  String get shellStepGet;

  /// No description provided for @shellStepDeveloper.
  ///
  /// In en, this message translates to:
  /// **'Open Android’s settings › About phone and tap “Build number” 7 times, until it says that you are a developer. Once is enough.'**
  String get shellStepDeveloper;

  /// No description provided for @shellStepWireless.
  ///
  /// In en, this message translates to:
  /// **'Be on Wi-Fi. In Android’s settings › System › Developer options turn on “Wireless debugging”.'**
  String get shellStepWireless;

  /// No description provided for @shellStepPair.
  ///
  /// In en, this message translates to:
  /// **'Open Shizuku, allow its notifications and choose “Pairing” under “Start via Wireless debugging”. Then tap “Wireless debugging” itself in Developer options › “Pair device with pairing code”, and type the 6 digits into Shizuku’s notification. Once is enough.'**
  String get shellStepPair;

  /// No description provided for @shellStepStart.
  ///
  /// In en, this message translates to:
  /// **'In Shizuku tap “Start” and wait until it says that Shizuku is running.'**
  String get shellStepStart;

  /// No description provided for @shellStepAllow.
  ///
  /// In en, this message translates to:
  /// **'Come back here and tap “Allow Zero Link”.'**
  String get shellStepAllow;

  /// No description provided for @shellAgain.
  ///
  /// In en, this message translates to:
  /// **'After each restart of this device: only turn on Wireless debugging and tap “Start” in Shizuku again.'**
  String get shellAgain;

  /// No description provided for @shellByComputer.
  ///
  /// In en, this message translates to:
  /// **'Android 10 or older, or no Wi-Fi: turn on “USB debugging” in Developer options, plug this device into a computer with adb, and run there the command that Shizuku shows under “Start by connecting to a computer”.'**
  String get shellByComputer;

  /// No description provided for @shellMakers.
  ///
  /// In en, this message translates to:
  /// **'If it runs but taps do nothing: on Xiaomi also turn on “USB debugging (Security settings)”, on OPPO, realme and OnePlus “Disable permission monitoring”, both in Developer options.'**
  String get shellMakers;

  /// No description provided for @shellRuns.
  ///
  /// In en, this message translates to:
  /// **'Shizuku is running. One step is left:'**
  String get shellRuns;

  /// No description provided for @shellDeveloper.
  ///
  /// In en, this message translates to:
  /// **'Open Developer options'**
  String get shellDeveloper;

  /// No description provided for @shellGet.
  ///
  /// In en, this message translates to:
  /// **'Get Shizuku'**
  String get shellGet;

  /// No description provided for @shellOpen.
  ///
  /// In en, this message translates to:
  /// **'Open Shizuku'**
  String get shellOpen;

  /// No description provided for @shellAsk.
  ///
  /// In en, this message translates to:
  /// **'Allow Zero Link'**
  String get shellAsk;

  /// No description provided for @shellSetUp.
  ///
  /// In en, this message translates to:
  /// **'Set up Shizuku'**
  String get shellSetUp;

  /// No description provided for @checkReadNotices.
  ///
  /// In en, this message translates to:
  /// **'Read notifications'**
  String get checkReadNotices;

  /// No description provided for @checkReadNoticesWhat.
  ///
  /// In en, this message translates to:
  /// **'Notification access, so that devices you allow see the notifications of this one.'**
  String get checkReadNoticesWhat;

  /// No description provided for @consentAgree.
  ///
  /// In en, this message translates to:
  /// **'Agree and open settings'**
  String get consentAgree;

  /// No description provided for @controlConsentTitle.
  ///
  /// In en, this message translates to:
  /// **'Let Zero Link tap and type here?'**
  String get controlConsentTitle;

  /// No description provided for @controlConsentBody.
  ///
  /// In en, this message translates to:
  /// **'Zero Link uses Android\'s accessibility service only so that the linked devices you allow to control this one can tap, swipe and type here. For typing, it reads the text field that has the cursor. Nothing it reads is saved, and none of it goes to us or to anyone else.\n\nWithout it, everything else still works. You can turn it off in Android\'s settings at any time.'**
  String get controlConsentBody;

  /// No description provided for @noticesSetupWhat.
  ///
  /// In en, this message translates to:
  /// **'Android calls this “notification access”. Until you allow it, no linked device sees anything.'**
  String get noticesSetupWhat;

  /// No description provided for @noticesConsentTitle.
  ///
  /// In en, this message translates to:
  /// **'Let Zero Link read your notifications?'**
  String get noticesConsentTitle;

  /// No description provided for @noticesConsentBody.
  ///
  /// In en, this message translates to:
  /// **'Zero Link reads the notifications of the apps on this device: the app\'s name, title, text and icon. It sends them, encrypted, only to the linked devices you allow this for, and only while they are linked. There they can be read, dismissed and answered.\n\nNothing is saved, and none of it goes to us or to anyone else. You choose which apps are left out, and you can turn it off in Android\'s settings at any time.'**
  String get noticesConsentBody;

  /// No description provided for @noticesApps.
  ///
  /// In en, this message translates to:
  /// **'Choose the apps'**
  String get noticesApps;

  /// No description provided for @noticesAppsHow.
  ///
  /// In en, this message translates to:
  /// **'Notifications of an app that is off never leave this device. Music, notifications that always stay, and those an app marks as secret are never sent.'**
  String get noticesAppsHow;

  /// No description provided for @noticesSmsOff.
  ///
  /// In en, this message translates to:
  /// **'This Android does not hide one-time codes from apps, so {name} is off until you turn it on.'**
  String noticesSmsOff(String name);

  /// No description provided for @noticesOf.
  ///
  /// In en, this message translates to:
  /// **'Notifications of {name}'**
  String noticesOf(String name);

  /// No description provided for @noticesNone.
  ///
  /// In en, this message translates to:
  /// **'No notifications there. New ones show up here.'**
  String get noticesNone;

  /// No description provided for @noticesHere.
  ///
  /// In en, this message translates to:
  /// **'This computer also shows new ones as its own while the two are linked.'**
  String get noticesHere;

  /// No description provided for @noticeDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss there'**
  String get noticeDismiss;

  /// No description provided for @noticeAnswer.
  ///
  /// In en, this message translates to:
  /// **'Answer'**
  String get noticeAnswer;

  /// No description provided for @noticeAnswerTo.
  ///
  /// In en, this message translates to:
  /// **'Answer {name}'**
  String noticeAnswerTo(String name);

  /// No description provided for @noticeSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get noticeSend;

  /// No description provided for @noticeFailed.
  ///
  /// In en, this message translates to:
  /// **'That did not work. It may be gone there already.'**
  String get noticeFailed;

  /// No description provided for @cameraOpen.
  ///
  /// In en, this message translates to:
  /// **'Use its camera and microphone'**
  String get cameraOpen;

  /// No description provided for @cameraBe.
  ///
  /// In en, this message translates to:
  /// **'Be the camera of {name}'**
  String cameraBe(String name);

  /// No description provided for @cameraBeHow.
  ///
  /// In en, this message translates to:
  /// **'This turns on “{setting}” for {name}. This device says so while it is used, and stops it at once.'**
  String cameraBeHow(String setting, String name);

  /// No description provided for @cameraAsked.
  ///
  /// In en, this message translates to:
  /// **'{name} was asked. Agree there.'**
  String cameraAsked(String name);

  /// No description provided for @cameraAskFailed.
  ///
  /// In en, this message translates to:
  /// **'{name} could not be asked. Try again, or open the camera there, on the page of this device.'**
  String cameraAskFailed(String name);

  /// No description provided for @cameraOffered.
  ///
  /// In en, this message translates to:
  /// **'{name} offers to be the camera of this computer'**
  String cameraOffered(String name);

  /// No description provided for @cameraOfferedHow.
  ///
  /// In en, this message translates to:
  /// **'Programs here, like those for meetings, can use its camera and microphone.'**
  String get cameraOfferedHow;

  /// No description provided for @cameraUse.
  ///
  /// In en, this message translates to:
  /// **'Use as camera'**
  String get cameraUse;

  /// No description provided for @cameraUsedBy.
  ///
  /// In en, this message translates to:
  /// **'{name} uses the camera or microphone of this device'**
  String cameraUsedBy(String name);

  /// No description provided for @cameraIs.
  ///
  /// In en, this message translates to:
  /// **'{name} is the camera of this computer'**
  String cameraIs(String name);

  /// No description provided for @cameraStop.
  ///
  /// In en, this message translates to:
  /// **'Stop camera and microphone'**
  String get cameraStop;

  /// No description provided for @cameraSwitch.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get cameraSwitch;

  /// No description provided for @microphoneSwitch.
  ///
  /// In en, this message translates to:
  /// **'Microphone'**
  String get microphoneSwitch;

  /// No description provided for @cameraChoose.
  ///
  /// In en, this message translates to:
  /// **'In your program, choose “{name}”'**
  String cameraChoose(String name);

  /// No description provided for @cameraNoOutlet.
  ///
  /// In en, this message translates to:
  /// **'Programs do not get it: {error}'**
  String cameraNoOutlet(String error);

  /// No description provided for @cameraFlip.
  ///
  /// In en, this message translates to:
  /// **'Front or back camera'**
  String get cameraFlip;

  /// No description provided for @cameraTurn.
  ///
  /// In en, this message translates to:
  /// **'Turn the picture'**
  String get cameraTurn;

  /// No description provided for @cameraTorch.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get cameraTorch;

  /// No description provided for @cameraSize.
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get cameraSize;

  /// No description provided for @cameraGoesOn.
  ///
  /// In en, this message translates to:
  /// **'You can close this page. Camera and microphone go on until you stop them.'**
  String get cameraGoesOn;

  /// No description provided for @cameraNeeds.
  ///
  /// In en, this message translates to:
  /// **'Some programs of this computer may need something installed before they see it.'**
  String get cameraNeeds;

  /// No description provided for @cameraWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {name}. If it asks to use the camera, allow it there.'**
  String cameraWaiting(String name);

  /// No description provided for @cameraLate.
  ///
  /// In en, this message translates to:
  /// **'No picture from {name} yet. Open Zero Link on its screen, on an iPad in full screen, allow the camera if it asks, and close other apps that use the camera.'**
  String cameraLate(String name);

  /// No description provided for @cameraFullScreen.
  ///
  /// In en, this message translates to:
  /// **'An iPad gives its camera only to an app in full screen. Make Zero Link fill the screen there, then try again.'**
  String get cameraFullScreen;

  /// No description provided for @cameraTaken.
  ///
  /// In en, this message translates to:
  /// **'Another app there uses the camera. Close it, then try again.'**
  String get cameraTaken;

  /// No description provided for @cameraHot.
  ///
  /// In en, this message translates to:
  /// **'It is too hot for its camera now. Let it cool down, then try again.'**
  String get cameraHot;

  /// No description provided for @cameraRefused.
  ///
  /// In en, this message translates to:
  /// **'Zero Link may not use the camera there. Allow it in the settings of that device, then try again.'**
  String get cameraRefused;

  /// No description provided for @cameraSilent.
  ///
  /// In en, this message translates to:
  /// **'No picture came from its camera. Open Zero Link there again, close other apps that use the camera, then try again.'**
  String get cameraSilent;

  /// No description provided for @cameraOff.
  ///
  /// In en, this message translates to:
  /// **'The camera is off'**
  String get cameraOff;

  /// No description provided for @cameraNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'{name} does not let this computer use its camera'**
  String cameraNotAllowed(String name);

  /// No description provided for @cameraAllowHow.
  ///
  /// In en, this message translates to:
  /// **'Open Zero Link on {name}, choose this computer, and turn on “{setting}”.'**
  String cameraAllowHow(String name, String setting);

  /// No description provided for @cameraBusy.
  ///
  /// In en, this message translates to:
  /// **'Another computer uses the camera of {name}'**
  String cameraBusy(String name);

  /// No description provided for @cameraNotInFront.
  ///
  /// In en, this message translates to:
  /// **'Open Zero Link on the screen of {name}, then try again'**
  String cameraNotInFront(String name);

  /// No description provided for @cameraStopped.
  ///
  /// In en, this message translates to:
  /// **'{name} stopped its camera and microphone'**
  String cameraStopped(String name);

  /// No description provided for @cameraFailed.
  ///
  /// In en, this message translates to:
  /// **'The camera of {name} does not work'**
  String cameraFailed(String name);

  /// No description provided for @checkPhoneCamera.
  ///
  /// In en, this message translates to:
  /// **'A phone as the camera'**
  String get checkPhoneCamera;

  /// No description provided for @checkPhoneCameraWhat.
  ///
  /// In en, this message translates to:
  /// **'For programs that take cameras from PipeWire, like OBS.'**
  String get checkPhoneCameraWhat;

  /// No description provided for @checkPhoneCameraWindows.
  ///
  /// In en, this message translates to:
  /// **'Needs Windows 11 and this app installed by its setup, not the zip.'**
  String get checkPhoneCameraWindows;

  /// No description provided for @checkLoopback.
  ///
  /// In en, this message translates to:
  /// **'A phone as the camera of every program'**
  String get checkLoopback;

  /// No description provided for @checkLoopbackWhat.
  ///
  /// In en, this message translates to:
  /// **'Programs like Zoom, Discord and Chrome see the phone only through it.'**
  String get checkLoopbackWhat;

  /// No description provided for @checkLoopbackWhy.
  ///
  /// In en, this message translates to:
  /// **'A module that has to fit your kernel, so this app does not bring it. Restart after installing it.'**
  String get checkLoopbackWhy;

  /// No description provided for @checkCable.
  ///
  /// In en, this message translates to:
  /// **'A phone as the microphone'**
  String get checkCable;

  /// No description provided for @checkCableWhat.
  ///
  /// In en, this message translates to:
  /// **'The virtual microphone that this app plays the phone into.'**
  String get checkCableWhat;

  /// No description provided for @checkCableWhy.
  ///
  /// In en, this message translates to:
  /// **'Windows brings none. This driver is by VB-Audio, who gives it out alone: free for your own use, see its terms for use at work.'**
  String get checkCableWhy;

  /// No description provided for @checkMicrophone.
  ///
  /// In en, this message translates to:
  /// **'Microphone'**
  String get checkMicrophone;

  /// No description provided for @checkMicrophoneWhat.
  ///
  /// In en, this message translates to:
  /// **'For when this device is the microphone of a computer that you allow.'**
  String get checkMicrophoneWhat;

  /// No description provided for @clipboardTitleIos.
  ///
  /// In en, this message translates to:
  /// **'Receive the clipboard automatically'**
  String get clipboardTitleIos;

  /// No description provided for @clipboardWhatAndroid.
  ///
  /// In en, this message translates to:
  /// **'Copy text or a picture on one device and paste it on the other, once both have this on. On Android 10 and newer, what you copy here goes when you open Zero Link, or at once from every app with the free app Shizuku.'**
  String get clipboardWhatAndroid;

  /// No description provided for @clipboardWhatIos.
  ///
  /// In en, this message translates to:
  /// **'What you copy on the other device arrives here while Zero Link is open, once both have this on. To send from here, tap “{button}”. To stop iOS from asking each time, open the page of Zero Link in Settings and set “Paste from Other Apps” to “Allow”.'**
  String clipboardWhatIos(String button);

  /// No description provided for @clipboardSetup.
  ///
  /// In en, this message translates to:
  /// **'For now it goes when you open Zero Link. To send at once from every app, use the free app Shizuku.'**
  String get clipboardSetup;

  /// No description provided for @clipboardNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'{name} doesn\'t take the clipboard of this device yet. Open Zero Link on {name}, choose this device and turn on “{setting}”.'**
  String clipboardNotAllowed(String name, String setting);

  /// No description provided for @clipboardNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing to send: the clipboard has no text or picture, or it is too large or marked as secret.'**
  String get clipboardNothing;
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
