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

  /// No description provided for @thisComputer.
  ///
  /// In en, this message translates to:
  /// **'This computer'**
  String get thisComputer;

  /// No description provided for @listening.
  ///
  /// In en, this message translates to:
  /// **'Listening on'**
  String get listening;

  /// No description provided for @noNetwork.
  ///
  /// In en, this message translates to:
  /// **'Not connected to a network'**
  String get noNetwork;

  /// No description provided for @codeNeedsNetwork.
  ///
  /// In en, this message translates to:
  /// **'The code appears once this computer is on a network.'**
  String get codeNeedsNetwork;

  /// No description provided for @pairedDevices.
  ///
  /// In en, this message translates to:
  /// **'Paired devices'**
  String get pairedDevices;

  /// No description provided for @noPairedDevices.
  ///
  /// In en, this message translates to:
  /// **'No paired devices yet. A phone appears here after it scans the code.'**
  String get noPairedDevices;

  /// No description provided for @pairPhone.
  ///
  /// In en, this message translates to:
  /// **'Pair a phone'**
  String get pairPhone;

  /// No description provided for @pairPhoneHow.
  ///
  /// In en, this message translates to:
  /// **'Open Zero-Link on the phone, tap Add computer, then scan this code.'**
  String get pairPhoneHow;

  /// No description provided for @pairingCode.
  ///
  /// In en, this message translates to:
  /// **'Pairing QR code'**
  String get pairingCode;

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

  /// No description provided for @newCode.
  ///
  /// In en, this message translates to:
  /// **'New code'**
  String get newCode;

  /// No description provided for @copyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get copyLink;

  /// No description provided for @linkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get linkCopied;

  /// No description provided for @pairingLink.
  ///
  /// In en, this message translates to:
  /// **'Pairing link'**
  String get pairingLink;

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

  /// No description provided for @notConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get notConnected;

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

  /// No description provided for @codeRefused.
  ///
  /// In en, this message translates to:
  /// **'This code was already used or has expired. Make a new code on the computer, then try again.'**
  String get codeRefused;

  /// No description provided for @unpairedThere.
  ///
  /// In en, this message translates to:
  /// **'The computer no longer knows this phone. Pair again with a new code.'**
  String get unpairedThere;

  /// No description provided for @versionMismatch.
  ///
  /// In en, this message translates to:
  /// **'The two devices run versions that can\'t work together. Update Zero-Link on both.'**
  String get versionMismatch;

  /// No description provided for @noAnswer.
  ///
  /// In en, this message translates to:
  /// **'No answer from the computer. Check that Zero-Link is open there and both are on the same network.'**
  String get noAnswer;

  /// No description provided for @linkFailed.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong: {reason}'**
  String linkFailed(String reason);

  /// No description provided for @computers.
  ///
  /// In en, this message translates to:
  /// **'Computers'**
  String get computers;

  /// No description provided for @addComputer.
  ///
  /// In en, this message translates to:
  /// **'Add computer'**
  String get addComputer;

  /// No description provided for @emptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Link your first computer'**
  String get emptyTitle;

  /// No description provided for @emptyStep1.
  ///
  /// In en, this message translates to:
  /// **'Open Zero-Link on the computer.'**
  String get emptyStep1;

  /// No description provided for @emptyStep2.
  ///
  /// In en, this message translates to:
  /// **'Keep both on the same network.'**
  String get emptyStep2;

  /// No description provided for @emptyStep3.
  ///
  /// In en, this message translates to:
  /// **'Tap Add computer and scan the code on its screen.'**
  String get emptyStep3;

  /// No description provided for @foundNearby.
  ///
  /// In en, this message translates to:
  /// **'Found nearby'**
  String get foundNearby;

  /// No description provided for @searching.
  ///
  /// In en, this message translates to:
  /// **'Looking for computers on this network…'**
  String get searching;

  /// No description provided for @searchNone.
  ///
  /// In en, this message translates to:
  /// **'Other computers running Zero-Link on this network show up here.'**
  String get searchNone;

  /// No description provided for @searchFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t search this network. You can still add a computer with its code.'**
  String get searchFailed;

  /// No description provided for @nearbyUnpaired.
  ///
  /// In en, this message translates to:
  /// **'Not paired. Scan the code on its screen to pair.'**
  String get nearbyUnpaired;

  /// No description provided for @scanHow.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at the code on the computer\'s screen.'**
  String get scanHow;

  /// No description provided for @notOurCode.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a Zero-Link code.'**
  String get notOurCode;

  /// No description provided for @pasteInstead.
  ///
  /// In en, this message translates to:
  /// **'Paste a link instead'**
  String get pasteInstead;

  /// No description provided for @scanInstead.
  ///
  /// In en, this message translates to:
  /// **'Scan with the camera'**
  String get scanInstead;

  /// No description provided for @pasteHow.
  ///
  /// In en, this message translates to:
  /// **'On the computer, choose Copy link, send it to this phone, then paste it here.'**
  String get pasteHow;

  /// No description provided for @paste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get paste;

  /// No description provided for @pair.
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get pair;

  /// No description provided for @linkInvalid.
  ///
  /// In en, this message translates to:
  /// **'Paste the whole link. It starts with zerolink://'**
  String get linkInvalid;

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
  /// **'Allow the camera for Zero-Link in the phone\'s settings, or paste the link from the computer.'**
  String get cameraDeniedBody;

  /// No description provided for @cameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No camera available'**
  String get cameraUnavailable;

  /// No description provided for @cameraUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'Paste the link from the computer instead.'**
  String get cameraUnavailableBody;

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
