import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_tr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('tr'),
  ];

  /// No description provided for @soon.
  ///
  /// In en, this message translates to:
  /// **'Soon'**
  String get soon;

  /// No description provided for @connect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Try Again'**
  String get retry;

  /// No description provided for @disconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// No description provided for @connected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connected;

  /// No description provided for @tabDiscover.
  ///
  /// In en, this message translates to:
  /// **'Discover'**
  String get tabDiscover;

  /// No description provided for @tabHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get tabHistory;

  /// No description provided for @tabPerformance.
  ///
  /// In en, this message translates to:
  /// **'Performance'**
  String get tabPerformance;

  /// No description provided for @tabSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get tabSettings;

  /// No description provided for @historyBody.
  ///
  /// In en, this message translates to:
  /// **'Computers you have connected to will be listed here for one-tap reconnect.'**
  String get historyBody;

  /// No description provided for @performanceBody.
  ///
  /// In en, this message translates to:
  /// **'Latency, frame rate and bitrate graphs will appear here once screen streaming is available.'**
  String get performanceBody;

  /// No description provided for @clientVersionLine.
  ///
  /// In en, this message translates to:
  /// **'v{version} Client'**
  String clientVersionLine(String version);

  /// No description provided for @scanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning network…'**
  String get scanning;

  /// No description provided for @scanUnsupported.
  ///
  /// In en, this message translates to:
  /// **'No auto search'**
  String get scanUnsupported;

  /// No description provided for @scanFailed.
  ///
  /// In en, this message translates to:
  /// **'Search failed'**
  String get scanFailed;

  /// No description provided for @usbTitle.
  ///
  /// In en, this message translates to:
  /// **'Direct cable link'**
  String get usbTitle;

  /// No description provided for @usbBody.
  ///
  /// In en, this message translates to:
  /// **'Connecting over a USB cable is not supported yet. Use Wi-Fi or the local network.'**
  String get usbBody;

  /// No description provided for @qrTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan QR Code'**
  String get qrTitle;

  /// No description provided for @qrSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pair quickly from the monitor'**
  String get qrSubtitle;

  /// No description provided for @qrAction.
  ///
  /// In en, this message translates to:
  /// **'Open Camera'**
  String get qrAction;

  /// No description provided for @manualCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Manual IP'**
  String get manualCardTitle;

  /// No description provided for @manualCardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Address / Port'**
  String get manualCardSubtitle;

  /// No description provided for @manualCardAction.
  ///
  /// In en, this message translates to:
  /// **'Enter Address'**
  String get manualCardAction;

  /// No description provided for @manualTitle.
  ///
  /// In en, this message translates to:
  /// **'Find a Computer on the Network or Enter Its IP'**
  String get manualTitle;

  /// No description provided for @manualHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter the address shown in SpaceLink Host on the computer.'**
  String get manualHelp;

  /// No description provided for @manualHostLabel.
  ///
  /// In en, this message translates to:
  /// **'Host IP / Computer Name'**
  String get manualHostLabel;

  /// No description provided for @manualPortLabel.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get manualPortLabel;

  /// No description provided for @manualInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter an address like 192.168.1.20'**
  String get manualInvalid;

  /// No description provided for @pinLabel.
  ///
  /// In en, this message translates to:
  /// **'Pairing PIN (shown on the host)'**
  String get pinLabel;

  /// No description provided for @hostsTitle.
  ///
  /// In en, this message translates to:
  /// **'Discovered Windows Computers'**
  String get hostsTitle;

  /// No description provided for @hostsReadyCount.
  ///
  /// In en, this message translates to:
  /// **'{count} Ready'**
  String hostsReadyCount(int count);

  /// No description provided for @hostsSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching for computers running SpaceLink Host…'**
  String get hostsSearching;

  /// No description provided for @hostsUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Automatic search is not available in a browser. Enter the address shown in SpaceLink Host.'**
  String get hostsUnsupported;

  /// No description provided for @hostsSearchFailed.
  ///
  /// In en, this message translates to:
  /// **'The network could not be searched. You can still connect by address.'**
  String get hostsSearchFailed;

  /// No description provided for @hostSubtitle.
  ///
  /// In en, this message translates to:
  /// **'SpaceLink Host'**
  String get hostSubtitle;

  /// No description provided for @hostReady.
  ///
  /// In en, this message translates to:
  /// **'Ready & Listening'**
  String get hostReady;

  /// No description provided for @tipsTitle.
  ///
  /// In en, this message translates to:
  /// **'Second Screen Tips'**
  String get tipsTitle;

  /// No description provided for @tipsBody.
  ///
  /// In en, this message translates to:
  /// **'Once connected, this device is linked to your Windows computer. Showing the desktop here as a second monitor arrives in a later version.'**
  String get tipsBody;

  /// No description provided for @wideEyebrow.
  ///
  /// In en, this message translates to:
  /// **'Connection hub'**
  String get wideEyebrow;

  /// No description provided for @wideHeadline.
  ///
  /// In en, this message translates to:
  /// **'Connect to Your Windows Computer'**
  String get wideHeadline;

  /// No description provided for @capabilitiesTitle.
  ///
  /// In en, this message translates to:
  /// **'Client Capabilities & Compatibility'**
  String get capabilitiesTitle;

  /// No description provided for @capabilityDecoder.
  ///
  /// In en, this message translates to:
  /// **'H.264 hardware decoder'**
  String get capabilityDecoder;

  /// No description provided for @capabilityInput.
  ///
  /// In en, this message translates to:
  /// **'Mouse & keyboard input'**
  String get capabilityInput;

  /// No description provided for @recentTitle.
  ///
  /// In en, this message translates to:
  /// **'Recently Connected Computers'**
  String get recentTitle;

  /// No description provided for @recentBody.
  ///
  /// In en, this message translates to:
  /// **'Computers you have connected to will be listed here.'**
  String get recentBody;

  /// No description provided for @notVisibleTitle.
  ///
  /// In en, this message translates to:
  /// **'Host not showing up?'**
  String get notVisibleTitle;

  /// No description provided for @notVisibleBody.
  ///
  /// In en, this message translates to:
  /// **'Make sure the computer is on and SpaceLink Host is running. Check that its firewall allows TCP port {port} on the local network.'**
  String notVisibleBody(int port);

  /// No description provided for @connectingTitle.
  ///
  /// In en, this message translates to:
  /// **'Connecting to {host}…'**
  String connectingTitle(String host);

  /// No description provided for @connectingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Opening the link to the host'**
  String get connectingSubtitle;

  /// No description provided for @stepHandshake.
  ///
  /// In en, this message translates to:
  /// **'Connection and handshake'**
  String get stepHandshake;

  /// No description provided for @stepInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get stepInProgress;

  /// No description provided for @stepEncryption.
  ///
  /// In en, this message translates to:
  /// **'End-to-end encryption'**
  String get stepEncryption;

  /// No description provided for @stepVideo.
  ///
  /// In en, this message translates to:
  /// **'Screen stream'**
  String get stepVideo;

  /// No description provided for @cancelConnect.
  ///
  /// In en, this message translates to:
  /// **'Stop Connecting'**
  String get cancelConnect;

  /// No description provided for @problemOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'Could Not Connect / Host Offline'**
  String get problemOfflineTitle;

  /// No description provided for @problemTimeoutBody.
  ///
  /// In en, this message translates to:
  /// **'No answer from {address}. Check the address and that SpaceLink Host is running.'**
  String problemTimeoutBody(String address);

  /// No description provided for @problemUnreachableBody.
  ///
  /// In en, this message translates to:
  /// **'{address} cannot be reached. The computer may be off, on another network, or its firewall may be blocking port {port}.'**
  String problemUnreachableBody(String address, int port);

  /// No description provided for @problemNotSpaceLinkTitle.
  ///
  /// In en, this message translates to:
  /// **'Not a SpaceLink Host'**
  String get problemNotSpaceLinkTitle;

  /// No description provided for @problemNotSpaceLinkBody.
  ///
  /// In en, this message translates to:
  /// **'Something answered at {address}, but it is not SpaceLink Host. Check the address and port.'**
  String problemNotSpaceLinkBody(String address);

  /// No description provided for @problemRejectedTitle.
  ///
  /// In en, this message translates to:
  /// **'Connection Refused'**
  String get problemRejectedTitle;

  /// No description provided for @problemVersionBody.
  ///
  /// In en, this message translates to:
  /// **'The host uses protocol v{hostVersion} and this app uses v{clientVersion}. Update SpaceLink on both devices to the same version.'**
  String problemVersionBody(int hostVersion, int clientVersion);

  /// No description provided for @problemEndedTitle.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get problemEndedTitle;

  /// No description provided for @problemHostEndedBody.
  ///
  /// In en, this message translates to:
  /// **'The host ended the session.'**
  String get problemHostEndedBody;

  /// No description provided for @problemProtocolBody.
  ///
  /// In en, this message translates to:
  /// **'The host sent data this app does not understand. Both devices may need an update.'**
  String get problemProtocolBody;

  /// No description provided for @problemLostBody.
  ///
  /// In en, this message translates to:
  /// **'The connection to the host was lost. Check the network and that the computer is still on.'**
  String get problemLostBody;

  /// No description provided for @errorCode.
  ///
  /// In en, this message translates to:
  /// **'ERROR_CODE'**
  String get errorCode;

  /// No description provided for @diagnose.
  ///
  /// In en, this message translates to:
  /// **'Run Network Diagnosis'**
  String get diagnose;

  /// No description provided for @chooseOther.
  ///
  /// In en, this message translates to:
  /// **'Choose Another Computer'**
  String get chooseOther;

  /// No description provided for @latencyMeasuring.
  ///
  /// In en, this message translates to:
  /// **'Measuring latency…'**
  String get latencyMeasuring;

  /// No description provided for @latencyValue.
  ///
  /// In en, this message translates to:
  /// **'{value} Latency'**
  String latencyValue(String value);

  /// No description provided for @connectedTo.
  ///
  /// In en, this message translates to:
  /// **'Connected to {host}'**
  String connectedTo(String host);

  /// No description provided for @noVideoYet.
  ///
  /// In en, this message translates to:
  /// **'Showing the screen in a browser arrives in a later version.'**
  String get noVideoYet;

  /// No description provided for @inputMouse.
  ///
  /// In en, this message translates to:
  /// **'Mouse'**
  String get inputMouse;

  /// No description provided for @inputPen.
  ///
  /// In en, this message translates to:
  /// **'Pen'**
  String get inputPen;

  /// No description provided for @pairingTitle.
  ///
  /// In en, this message translates to:
  /// **'Device Pairing'**
  String get pairingTitle;

  /// No description provided for @pairingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Host search channel'**
  String get pairingSubtitle;

  /// No description provided for @pairingSoonBody.
  ///
  /// In en, this message translates to:
  /// **'Pairing by QR code is not available yet. When you connect to a new computer from the list or by address, it asks for the PIN shown on that computer.'**
  String get pairingSoonBody;

  /// No description provided for @pairingAlign.
  ///
  /// In en, this message translates to:
  /// **'Align the SpaceLink QR code on your monitor inside the frame'**
  String get pairingAlign;

  /// No description provided for @pairingOrPin.
  ///
  /// In en, this message translates to:
  /// **'Or connect with a 6-digit PIN'**
  String get pairingOrPin;

  /// No description provided for @pairingCode.
  ///
  /// In en, this message translates to:
  /// **'Session verification code'**
  String get pairingCode;

  /// No description provided for @pairingConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect with PIN'**
  String get pairingConnect;

  /// No description provided for @pairingManual.
  ///
  /// In en, this message translates to:
  /// **'Connect by Manual IP'**
  String get pairingManual;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsApp.
  ///
  /// In en, this message translates to:
  /// **'Application'**
  String get settingsApp;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsLanguageHelp.
  ///
  /// In en, this message translates to:
  /// **'Applies until the app is closed; the system language is used at start.'**
  String get settingsLanguageHelp;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// No description provided for @settingsDeviceName.
  ///
  /// In en, this message translates to:
  /// **'Device name'**
  String get settingsDeviceName;

  /// No description provided for @settingsDeviceNameHelp.
  ///
  /// In en, this message translates to:
  /// **'Shown on the host when connected.'**
  String get settingsDeviceNameHelp;

  /// No description provided for @settingsVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get settingsVersion;

  /// No description provided for @settingsProtocol.
  ///
  /// In en, this message translates to:
  /// **'Protocol'**
  String get settingsProtocol;

  /// No description provided for @settingsQuality.
  ///
  /// In en, this message translates to:
  /// **'Display & Stream Quality'**
  String get settingsQuality;

  /// No description provided for @settingsResolution.
  ///
  /// In en, this message translates to:
  /// **'Resolution scale'**
  String get settingsResolution;

  /// No description provided for @settingsResolutionHelp.
  ///
  /// In en, this message translates to:
  /// **'Resolution the host renders for this device.'**
  String get settingsResolutionHelp;

  /// No description provided for @settingsFrameRate.
  ///
  /// In en, this message translates to:
  /// **'Target frame rate'**
  String get settingsFrameRate;

  /// No description provided for @settingsFrameRateHelp.
  ///
  /// In en, this message translates to:
  /// **'Frames per second of the stream.'**
  String get settingsFrameRateHelp;

  /// No description provided for @settingsLowLatency.
  ///
  /// In en, this message translates to:
  /// **'Low latency mode'**
  String get settingsLowLatency;

  /// No description provided for @settingsLowLatencyHelp.
  ///
  /// In en, this message translates to:
  /// **'Prefers responsiveness over image quality.'**
  String get settingsLowLatencyHelp;

  /// No description provided for @settingsBattery.
  ///
  /// In en, this message translates to:
  /// **'Battery saver'**
  String get settingsBattery;

  /// No description provided for @settingsBatteryHelp.
  ///
  /// In en, this message translates to:
  /// **'Lowers frame rate to reduce heat and power use.'**
  String get settingsBatteryHelp;

  /// No description provided for @settingsInput.
  ///
  /// In en, this message translates to:
  /// **'Input & Interaction'**
  String get settingsInput;

  /// No description provided for @settingsTouch.
  ///
  /// In en, this message translates to:
  /// **'Touch screen (direct touch)'**
  String get settingsTouch;

  /// No description provided for @settingsTouchHelp.
  ///
  /// In en, this message translates to:
  /// **'A tap clicks at the point you touch.'**
  String get settingsTouchHelp;

  /// No description provided for @settingsTrackpad.
  ///
  /// In en, this message translates to:
  /// **'Virtual trackpad'**
  String get settingsTrackpad;

  /// No description provided for @settingsTrackpadHelp.
  ///
  /// In en, this message translates to:
  /// **'Move the pointer with relative motion.'**
  String get settingsTrackpadHelp;

  /// No description provided for @settingsStylus.
  ///
  /// In en, this message translates to:
  /// **'Stylus pressure'**
  String get settingsStylus;

  /// No description provided for @settingsStylusHelp.
  ///
  /// In en, this message translates to:
  /// **'Send pen pressure to the host.'**
  String get settingsStylusHelp;

  /// No description provided for @settingsWakelock.
  ///
  /// In en, this message translates to:
  /// **'Keep screen on'**
  String get settingsWakelock;

  /// No description provided for @settingsWakelockHelp.
  ///
  /// In en, this message translates to:
  /// **'Prevents sleep while connected.'**
  String get settingsWakelockHelp;

  /// No description provided for @settingsUsb.
  ///
  /// In en, this message translates to:
  /// **'USB Direct Connection Guide'**
  String get settingsUsb;

  /// No description provided for @pinScreenSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code shown in SpaceLink Host on {host}.'**
  String pinScreenSubtitle(String host);

  /// No description provided for @pinWrong.
  ///
  /// In en, this message translates to:
  /// **'Wrong code. {count} attempts left.'**
  String pinWrong(int count);

  /// No description provided for @pinOrApprove.
  ///
  /// In en, this message translates to:
  /// **'Or approve this device on the computer, in SpaceLink Host > Connections.'**
  String get pinOrApprove;

  /// No description provided for @pairHostRejectedBody.
  ///
  /// In en, this message translates to:
  /// **'The computer turned this device down.'**
  String get pairHostRejectedBody;

  /// No description provided for @pairTooManyBody.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong codes. Pairing is off on the computer for a minute; try again after that.'**
  String get pairTooManyBody;

  /// No description provided for @pairTimeoutBody.
  ///
  /// In en, this message translates to:
  /// **'Pairing timed out. Try again and enter the code within two minutes.'**
  String get pairTimeoutBody;

  /// No description provided for @pairCooldownBody.
  ///
  /// In en, this message translates to:
  /// **'Pairing is off on the computer for a moment after too many wrong codes. Try again in a minute.'**
  String get pairCooldownBody;

  /// No description provided for @videoWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the host\'s screen…'**
  String get videoWaiting;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'tr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'tr':
      return AppLocalizationsTr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
