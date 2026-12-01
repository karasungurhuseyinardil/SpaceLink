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
  /// **'Computers this device connected to. Tap Connect to reconnect.'**
  String get historyBody;

  /// No description provided for @performanceBody.
  ///
  /// In en, this message translates to:
  /// **'Connect to a computer to see live latency, frame rate and bitrate graphs.'**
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
  /// **'Connect over a USB cable with USB tethering or adb port forwarding.'**
  String get usbBody;

  /// No description provided for @qrTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan QR Code'**
  String get qrTitle;

  /// No description provided for @qrSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pair in one step from the monitor'**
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

  /// No description provided for @hostsTitle.
  ///
  /// In en, this message translates to:
  /// **'Discovered Computers and Phones'**
  String get hostsTitle;

  /// No description provided for @hostsReadyCount.
  ///
  /// In en, this message translates to:
  /// **'{count} Ready'**
  String hostsReadyCount(int count);

  /// No description provided for @hostsSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching for computers running SpaceLink Host and phones sharing their screen…'**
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
  /// **'Once connected, this device shows the screen of your Windows computer. Choose which monitor is streamed and the quality in SpaceLink Host.'**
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

  /// No description provided for @recentTitle.
  ///
  /// In en, this message translates to:
  /// **'Recently Connected Computers'**
  String get recentTitle;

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
  /// **'This browser cannot decode the screen. Open SpaceLink from the computer (https://<computer address>:47800) in a current Chrome, Edge or Safari, or use the Windows or Android app.'**
  String get noVideoYet;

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

  /// No description provided for @pairingAlign.
  ///
  /// In en, this message translates to:
  /// **'Align the SpaceLink QR code on your monitor inside the frame'**
  String get pairingAlign;

  /// No description provided for @pairingConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect and Pair'**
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
  /// **'Saved on this device. System follows the device language.'**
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

  /// No description provided for @settingsWakelock.
  ///
  /// In en, this message translates to:
  /// **'Keep screen on'**
  String get settingsWakelock;

  /// No description provided for @settingsWakelockHelp.
  ///
  /// In en, this message translates to:
  /// **'Keeps this display from sleeping while connected.'**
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

  /// No description provided for @historyEmpty.
  ///
  /// In en, this message translates to:
  /// **'No computers yet. Computers you connect to appear here.'**
  String get historyEmpty;

  /// No description provided for @historyRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from history'**
  String get historyRemove;

  /// No description provided for @agoNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get agoNow;

  /// No description provided for @agoMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count} min ago'**
  String agoMinutes(int count);

  /// No description provided for @agoHours.
  ///
  /// In en, this message translates to:
  /// **'{count} h ago'**
  String agoHours(int count);

  /// No description provided for @agoDays.
  ///
  /// In en, this message translates to:
  /// **'{count} d ago'**
  String agoDays(int count);

  /// No description provided for @perfLive.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get perfLive;

  /// No description provided for @perfLastSession.
  ///
  /// In en, this message translates to:
  /// **'Last session'**
  String get perfLastSession;

  /// No description provided for @perfNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get perfNotConnected;

  /// No description provided for @perfFindHost.
  ///
  /// In en, this message translates to:
  /// **'Find a Computer'**
  String get perfFindHost;

  /// No description provided for @perfLatency.
  ///
  /// In en, this message translates to:
  /// **'Latency (round trip)'**
  String get perfLatency;

  /// No description provided for @perfFrameRate.
  ///
  /// In en, this message translates to:
  /// **'Frame rate'**
  String get perfFrameRate;

  /// No description provided for @perfBitrate.
  ///
  /// In en, this message translates to:
  /// **'Video bitrate'**
  String get perfBitrate;

  /// No description provided for @perfHost.
  ///
  /// In en, this message translates to:
  /// **'Computer'**
  String get perfHost;

  /// No description provided for @perfResolution.
  ///
  /// In en, this message translates to:
  /// **'Stream'**
  String get perfResolution;

  /// No description provided for @perfTarget.
  ///
  /// In en, this message translates to:
  /// **'Target bitrate'**
  String get perfTarget;

  /// No description provided for @perfDuration.
  ///
  /// In en, this message translates to:
  /// **'Session time'**
  String get perfDuration;

  /// No description provided for @perfFrames.
  ///
  /// In en, this message translates to:
  /// **'Pictures shown'**
  String get perfFrames;

  /// No description provided for @perfData.
  ///
  /// In en, this message translates to:
  /// **'Video received'**
  String get perfData;

  /// No description provided for @perfDecoder.
  ///
  /// In en, this message translates to:
  /// **'Decoder'**
  String get perfDecoder;

  /// No description provided for @perfDecoderNone.
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get perfDecoderNone;

  /// No description provided for @usbGuideTitle.
  ///
  /// In en, this message translates to:
  /// **'USB Connection'**
  String get usbGuideTitle;

  /// No description provided for @usbGuideIntro.
  ///
  /// In en, this message translates to:
  /// **'SpaceLink Host listens on every network connection of the computer, so a USB cable works once it carries a network link. Pick one of the two ways below.'**
  String get usbGuideIntro;

  /// No description provided for @usbTetherTitle.
  ///
  /// In en, this message translates to:
  /// **'USB tethering'**
  String get usbTetherTitle;

  /// No description provided for @usbRecommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get usbRecommended;

  /// No description provided for @usbTetherBody.
  ///
  /// In en, this message translates to:
  /// **'The cable becomes a small private network between the phone and the computer. Works without Wi-Fi.'**
  String get usbTetherBody;

  /// No description provided for @usbTetherStep1.
  ///
  /// In en, this message translates to:
  /// **'Connect the device to the computer with a USB cable.'**
  String get usbTetherStep1;

  /// No description provided for @usbTetherStep2Android.
  ///
  /// In en, this message translates to:
  /// **'On the phone open Settings > Network & internet > Hotspot & tethering and turn on USB tethering.'**
  String get usbTetherStep2Android;

  /// No description provided for @usbTetherStep3.
  ///
  /// In en, this message translates to:
  /// **'Return to Discover: the computer appears in the list within a few seconds. Connect to it as usual.'**
  String get usbTetherStep3;

  /// No description provided for @usbAdbTitle.
  ///
  /// In en, this message translates to:
  /// **'adb port forwarding'**
  String get usbAdbTitle;

  /// No description provided for @usbAdbBody.
  ///
  /// In en, this message translates to:
  /// **'For Android devices with USB debugging on. The phone reaches the computer through the cable on 127.0.0.1.'**
  String get usbAdbBody;

  /// No description provided for @usbAdbStep1.
  ///
  /// In en, this message translates to:
  /// **'Turn on Developer options > USB debugging and allow the computer when the phone asks.'**
  String get usbAdbStep1;

  /// No description provided for @usbAdbStep2.
  ///
  /// In en, this message translates to:
  /// **'On the computer, with Android platform tools installed, run:'**
  String get usbAdbStep2;

  /// No description provided for @usbAdbStep3.
  ///
  /// In en, this message translates to:
  /// **'Then connect here. Run the command again after reconnecting the cable.'**
  String get usbAdbStep3;

  /// No description provided for @usbAdbConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect to 127.0.0.1:{port}'**
  String usbAdbConnect(int port);

  /// No description provided for @usbFirewallNote.
  ///
  /// In en, this message translates to:
  /// **'Windows may treat the USB network as a new public network. If the computer does not show up, open SpaceLink Host > Settings and add the firewall rule.'**
  String get usbFirewallNote;

  /// No description provided for @diagnosisTitle.
  ///
  /// In en, this message translates to:
  /// **'Network Diagnosis'**
  String get diagnosisTitle;

  /// No description provided for @diagnosisAgain.
  ///
  /// In en, this message translates to:
  /// **'Run Again'**
  String get diagnosisAgain;

  /// No description provided for @diagnosisSameNetwork.
  ///
  /// In en, this message translates to:
  /// **'Same local network'**
  String get diagnosisSameNetwork;

  /// No description provided for @diagnosisResolve.
  ///
  /// In en, this message translates to:
  /// **'Address found'**
  String get diagnosisResolve;

  /// No description provided for @diagnosisPort.
  ///
  /// In en, this message translates to:
  /// **'Port open'**
  String get diagnosisPort;

  /// No description provided for @diagnosisWebSocket.
  ///
  /// In en, this message translates to:
  /// **'SpaceLink answers'**
  String get diagnosisWebSocket;

  /// No description provided for @diagnosisOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get diagnosisOk;

  /// No description provided for @diagnosisFail.
  ///
  /// In en, this message translates to:
  /// **'FAIL'**
  String get diagnosisFail;

  /// No description provided for @diagnosisAdviceNetwork.
  ///
  /// In en, this message translates to:
  /// **'This device is not on the same network range as the computer. Connect both to the same Wi-Fi, or use USB.'**
  String get diagnosisAdviceNetwork;

  /// No description provided for @diagnosisAdviceResolve.
  ///
  /// In en, this message translates to:
  /// **'The computer name could not be resolved. Enter its IP address shown in SpaceLink Host instead.'**
  String get diagnosisAdviceResolve;

  /// No description provided for @diagnosisAdvicePort.
  ///
  /// In en, this message translates to:
  /// **'Nothing accepts connections on this port. Check that SpaceLink Host is running and that its firewall rule is added (SpaceLink Host > Settings).'**
  String get diagnosisAdvicePort;

  /// No description provided for @diagnosisAdviceWebSocket.
  ///
  /// In en, this message translates to:
  /// **'The port is open but SpaceLink did not answer. Another program may be using this port.'**
  String get diagnosisAdviceWebSocket;

  /// No description provided for @diagnosisAdviceOk.
  ///
  /// In en, this message translates to:
  /// **'Every check passed. Try connecting again.'**
  String get diagnosisAdviceOk;

  /// No description provided for @stepAuth.
  ///
  /// In en, this message translates to:
  /// **'Identity and pairing'**
  String get stepAuth;

  /// No description provided for @stepQueued.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get stepQueued;

  /// No description provided for @pinAfterConnect.
  ///
  /// In en, this message translates to:
  /// **'If this device is new to the computer, the PIN shown in SpaceLink Host is asked after you connect.'**
  String get pinAfterConnect;

  /// No description provided for @capabilityDecoderMissing.
  ///
  /// In en, this message translates to:
  /// **'Not available in this browser'**
  String get capabilityDecoderMissing;

  /// No description provided for @capabilityDiscovery.
  ///
  /// In en, this message translates to:
  /// **'Automatic computer search'**
  String get capabilityDiscovery;

  /// No description provided for @capabilityDiscoveryMissing.
  ///
  /// In en, this message translates to:
  /// **'Enter the address by hand'**
  String get capabilityDiscoveryMissing;

  /// No description provided for @capabilityAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get capabilityAvailable;

  /// No description provided for @capabilityWakelockMissing.
  ///
  /// In en, this message translates to:
  /// **'Not available on this platform'**
  String get capabilityWakelockMissing;

  /// No description provided for @orientationAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto rotate'**
  String get orientationAuto;

  /// No description provided for @orientationLandscape.
  ///
  /// In en, this message translates to:
  /// **'Landscape'**
  String get orientationLandscape;

  /// No description provided for @orientationPortrait.
  ///
  /// In en, this message translates to:
  /// **'Portrait'**
  String get orientationPortrait;

  /// No description provided for @pictureOptions.
  ///
  /// In en, this message translates to:
  /// **'Picture'**
  String get pictureOptions;

  /// No description provided for @pictureFitTitle.
  ///
  /// In en, this message translates to:
  /// **'Picture fit'**
  String get pictureFitTitle;

  /// No description provided for @pictureFitHelp.
  ///
  /// In en, this message translates to:
  /// **'Fit shows the whole screen; Fill uses the whole display and crops the edges.'**
  String get pictureFitHelp;

  /// No description provided for @pictureFitContain.
  ///
  /// In en, this message translates to:
  /// **'Fit'**
  String get pictureFitContain;

  /// No description provided for @pictureFitCover.
  ///
  /// In en, this message translates to:
  /// **'Fill'**
  String get pictureFitCover;

  /// No description provided for @settingsStreamOnHost.
  ///
  /// In en, this message translates to:
  /// **'Resolution, frame rate and bitrate'**
  String get settingsStreamOnHost;

  /// No description provided for @settingsStreamOnHostHelp.
  ///
  /// In en, this message translates to:
  /// **'Chosen on the computer in SpaceLink Host > Settings > Stream & Performance; one stream serves every device.'**
  String get settingsStreamOnHostHelp;

  /// No description provided for @settingsConnection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get settingsConnection;

  /// No description provided for @settingsClearHistory.
  ///
  /// In en, this message translates to:
  /// **'Connection history'**
  String get settingsClearHistory;

  /// No description provided for @settingsClearHistoryHelp.
  ///
  /// In en, this message translates to:
  /// **'{count} computers saved on this device.'**
  String settingsClearHistoryHelp(int count);

  /// No description provided for @settingsClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get settingsClear;

  /// No description provided for @touchModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Touch'**
  String get touchModeTitle;

  /// No description provided for @touchModeHelp.
  ///
  /// In en, this message translates to:
  /// **'Direct: your finger touches the computer screen where you tap. Trackpad: move the mouse pointer like on a laptop touchpad; tap to click, two-finger tap for right click, two fingers to scroll, tap then drag to drag.'**
  String get touchModeHelp;

  /// No description provided for @touchModeDirect.
  ///
  /// In en, this message translates to:
  /// **'Direct touch'**
  String get touchModeDirect;

  /// No description provided for @touchModeTrackpad.
  ///
  /// In en, this message translates to:
  /// **'Trackpad'**
  String get touchModeTrackpad;

  /// No description provided for @keyboard.
  ///
  /// In en, this message translates to:
  /// **'Keyboard'**
  String get keyboard;

  /// No description provided for @keyboardShowDevice.
  ///
  /// In en, this message translates to:
  /// **'Show this device\'s keyboard'**
  String get keyboardShowDevice;

  /// No description provided for @keyDelete.
  ///
  /// In en, this message translates to:
  /// **'Del'**
  String get keyDelete;

  /// No description provided for @viewOnly.
  ///
  /// In en, this message translates to:
  /// **'View only'**
  String get viewOnly;

  /// No description provided for @viewOnlyHelp.
  ///
  /// In en, this message translates to:
  /// **'The computer has not allowed this device to control it. Turn on Control for this device in SpaceLink Host > Devices.'**
  String get viewOnlyHelp;

  /// No description provided for @pairingLinkTitle.
  ///
  /// In en, this message translates to:
  /// **'Pairing link'**
  String get pairingLinkTitle;

  /// No description provided for @pairingLinkHelp.
  ///
  /// In en, this message translates to:
  /// **'No camera? In SpaceLink Host > Connections, choose \"Copy Pairing Link\" and paste it here.'**
  String get pairingLinkHelp;

  /// No description provided for @pairingLinkHelpNoCamera.
  ///
  /// In en, this message translates to:
  /// **'In SpaceLink Host > Connections, choose \"Copy Pairing Link\" and paste it here. It connects and enters the PIN for you.'**
  String get pairingLinkHelpNoCamera;

  /// No description provided for @pairingLinkInvalid.
  ///
  /// In en, this message translates to:
  /// **'This is not a SpaceLink pairing link.'**
  String get pairingLinkInvalid;

  /// No description provided for @pairingNotSpaceLink.
  ///
  /// In en, this message translates to:
  /// **'That code is not a SpaceLink pairing code. Scan the code in SpaceLink Host > Connections.'**
  String get pairingNotSpaceLink;

  /// No description provided for @pairingPinLater.
  ///
  /// In en, this message translates to:
  /// **'Connecting by address instead? If this device is new to the computer, you enter the 6-digit PIN shown in SpaceLink Host right after connecting.'**
  String get pairingPinLater;

  /// No description provided for @pairingWithLink.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code or paste a pairing link'**
  String get pairingWithLink;

  /// No description provided for @paste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get paste;

  /// No description provided for @cameraDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera access was not allowed. Allow it in the system settings, or paste the pairing link below.'**
  String get cameraDenied;

  /// No description provided for @cameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The camera cannot be used here. In a browser this needs https; paste the pairing link below instead.'**
  String get cameraUnavailable;

  /// No description provided for @pairingCode.
  ///
  /// In en, this message translates to:
  /// **'Session verification code'**
  String get pairingCode;

  /// No description provided for @fingerprintTitle.
  ///
  /// In en, this message translates to:
  /// **'Computer\'s certificate fingerprint'**
  String get fingerprintTitle;

  /// No description provided for @fingerprintHelp.
  ///
  /// In en, this message translates to:
  /// **'It should match the one in SpaceLink Host > Settings > Security. If it does not, do not pair.'**
  String get fingerprintHelp;

  /// No description provided for @problemCertificateTitle.
  ///
  /// In en, this message translates to:
  /// **'Computer\'s Identity Changed'**
  String get problemCertificateTitle;

  /// No description provided for @problemCertificateBody.
  ///
  /// In en, this message translates to:
  /// **'This computer presented a different certificate than when this device paired with it, so the connection was stopped. If SpaceLink Host was reinstalled or its certificate renewed, forget this computer here and pair again. Otherwise someone on the network may be impersonating it: do not continue.'**
  String get problemCertificateBody;

  /// No description provided for @forgetAndPair.
  ///
  /// In en, this message translates to:
  /// **'Forget and Pair Again'**
  String get forgetAndPair;

  /// No description provided for @trustCertificate.
  ///
  /// In en, this message translates to:
  /// **'Trust This Computer\'s Certificate'**
  String get trustCertificate;

  /// No description provided for @problemUnreachableWeb.
  ///
  /// In en, this message translates to:
  /// **'In a browser, open the computer once over https and accept its certificate (button below), then try again.'**
  String get problemUnreachableWeb;

  /// No description provided for @capabilityDiscoveryOrigin.
  ///
  /// In en, this message translates to:
  /// **'The computer that served this page'**
  String get capabilityDiscoveryOrigin;

  /// No description provided for @reconnectingTitle.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting to {host}…'**
  String reconnectingTitle(String host);

  /// No description provided for @reconnectingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The connection dropped. Attempt {count}; trying for up to five minutes.'**
  String reconnectingSubtitle(int count);

  /// No description provided for @settingsAutoReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect automatically'**
  String get settingsAutoReconnect;

  /// No description provided for @settingsAutoReconnectHelp.
  ///
  /// In en, this message translates to:
  /// **'When the connection drops or the computer restarts SpaceLink Host, connect again for up to five minutes.'**
  String get settingsAutoReconnectHelp;

  /// No description provided for @approvalWaitingTitle.
  ///
  /// In en, this message translates to:
  /// **'Waiting for approval on the computer'**
  String get approvalWaitingTitle;

  /// No description provided for @approvalWaitingBody.
  ///
  /// In en, this message translates to:
  /// **'SpaceLink Host on {host} asks before every connection. Accept this device on its Connections page.'**
  String approvalWaitingBody(String host);

  /// No description provided for @screenshot.
  ///
  /// In en, this message translates to:
  /// **'Screenshot'**
  String get screenshot;

  /// No description provided for @screenshotSaved.
  ///
  /// In en, this message translates to:
  /// **'Screenshot saved: {where}'**
  String screenshotSaved(String where);

  /// No description provided for @screenshotFailed.
  ///
  /// In en, this message translates to:
  /// **'The computer sent no screenshot.'**
  String get screenshotFailed;

  /// No description provided for @screenshotNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Saving screenshots is not available on this device yet.'**
  String get screenshotNotSaved;

  /// No description provided for @approvalTitle.
  ///
  /// In en, this message translates to:
  /// **'Connection approval'**
  String get approvalTitle;

  /// No description provided for @approvalSubtitle.
  ///
  /// In en, this message translates to:
  /// **'This device is paired with {host}.'**
  String approvalSubtitle(String host);

  /// No description provided for @shareCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Share this phone'**
  String get shareCardTitle;

  /// No description provided for @shareCardBody.
  ///
  /// In en, this message translates to:
  /// **'Let another phone, a tablet or a computer see and control this screen.'**
  String get shareCardBody;

  /// No description provided for @shareTitle.
  ///
  /// In en, this message translates to:
  /// **'Share this screen'**
  String get shareTitle;

  /// No description provided for @shareIntro.
  ///
  /// In en, this message translates to:
  /// **'Other devices with SpaceLink can view this phone and, if you allow it, control it with touch. They find it in their list, scan the QR code, or type the address and PIN.'**
  String get shareIntro;

  /// No description provided for @shareStart.
  ///
  /// In en, this message translates to:
  /// **'Start sharing'**
  String get shareStart;

  /// No description provided for @shareStop.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing'**
  String get shareStop;

  /// No description provided for @shareStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting…'**
  String get shareStarting;

  /// No description provided for @shareLive.
  ///
  /// In en, this message translates to:
  /// **'Sharing'**
  String get shareLive;

  /// No description provided for @shareAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get shareAddress;

  /// No description provided for @sharePin.
  ///
  /// In en, this message translates to:
  /// **'PIN for new devices'**
  String get sharePin;

  /// No description provided for @shareQrHint.
  ///
  /// In en, this message translates to:
  /// **'Scan with SpaceLink on the other device: it connects and pairs in one step.'**
  String get shareQrHint;

  /// No description provided for @shareFingerprint.
  ///
  /// In en, this message translates to:
  /// **'Certificate'**
  String get shareFingerprint;

  /// No description provided for @shareControlTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote control'**
  String get shareControlTitle;

  /// No description provided for @shareControlOff.
  ///
  /// In en, this message translates to:
  /// **'Android lets other devices touch this phone only through an accessibility service. Switch on \"SpaceLink remote control\" in Settings > Accessibility, then come back.'**
  String get shareControlOff;

  /// No description provided for @shareControlOpen.
  ///
  /// In en, this message translates to:
  /// **'Open accessibility settings'**
  String get shareControlOpen;

  /// No description provided for @shareControlReady.
  ///
  /// In en, this message translates to:
  /// **'On: viewers can tap, swipe, go Back and Home, and type into the selected field.'**
  String get shareControlReady;

  /// No description provided for @shareAllowControl.
  ///
  /// In en, this message translates to:
  /// **'Allow control'**
  String get shareAllowControl;

  /// No description provided for @shareAllowControlBody.
  ///
  /// In en, this message translates to:
  /// **'When off, viewers can only watch.'**
  String get shareAllowControlBody;

  /// No description provided for @shareAsk.
  ///
  /// In en, this message translates to:
  /// **'Ask before every connection'**
  String get shareAsk;

  /// No description provided for @shareAskBody.
  ///
  /// In en, this message translates to:
  /// **'Paired devices wait for you to accept each time.'**
  String get shareAskBody;

  /// No description provided for @shareRequests.
  ///
  /// In en, this message translates to:
  /// **'Waiting for you'**
  String get shareRequests;

  /// No description provided for @shareRequestNew.
  ///
  /// In en, this message translates to:
  /// **'wants to pair with this phone'**
  String get shareRequestNew;

  /// No description provided for @shareRequestKnown.
  ///
  /// In en, this message translates to:
  /// **'wants to connect'**
  String get shareRequestKnown;

  /// No description provided for @shareApprove.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get shareApprove;

  /// No description provided for @shareReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get shareReject;

  /// No description provided for @shareViewers.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get shareViewers;

  /// No description provided for @shareNoViewers.
  ///
  /// In en, this message translates to:
  /// **'No device is viewing this phone.'**
  String get shareNoViewers;

  /// No description provided for @shareDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get shareDisconnect;

  /// No description provided for @sharePaired.
  ///
  /// In en, this message translates to:
  /// **'Paired devices'**
  String get sharePaired;

  /// No description provided for @shareForget.
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get shareForget;

  /// No description provided for @shareProblemDenied.
  ///
  /// In en, this message translates to:
  /// **'Screen capture was not allowed.'**
  String get shareProblemDenied;

  /// No description provided for @shareProblemPort.
  ///
  /// In en, this message translates to:
  /// **'Port {port} is in use; another app may be sharing.'**
  String shareProblemPort(int port);

  /// No description provided for @shareProblemCapture.
  ///
  /// In en, this message translates to:
  /// **'This phone could not capture or encode its screen.'**
  String get shareProblemCapture;

  /// No description provided for @shareProblemSystem.
  ///
  /// In en, this message translates to:
  /// **'Sharing was stopped from the system.'**
  String get shareProblemSystem;

  /// No description provided for @shareBackgroundNote.
  ///
  /// In en, this message translates to:
  /// **'Sharing keeps running when you leave the app; a notification shows it. Swiping SpaceLink away from recent apps stops it.'**
  String get shareBackgroundNote;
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
