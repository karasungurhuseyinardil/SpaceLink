// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get soon => 'Soon';

  @override
  String get connect => 'Connect';

  @override
  String get close => 'Close';

  @override
  String get retry => 'Try Again';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get connected => 'Connected';

  @override
  String get tabDiscover => 'Discover';

  @override
  String get tabHistory => 'History';

  @override
  String get tabPerformance => 'Performance';

  @override
  String get tabSettings => 'Settings';

  @override
  String get historyBody =>
      'Computers you have connected to will be listed here for one-tap reconnect.';

  @override
  String get performanceBody =>
      'Latency, frame rate and bitrate graphs will appear here once screen streaming is available.';

  @override
  String clientVersionLine(String version) {
    return 'v$version Client';
  }

  @override
  String get scanning => 'Scanning network…';

  @override
  String get scanUnsupported => 'No auto search';

  @override
  String get scanFailed => 'Search failed';

  @override
  String get usbTitle => 'Direct cable link';

  @override
  String get usbBody =>
      'Connecting over a USB cable is not supported yet. Use Wi-Fi or the local network.';

  @override
  String get qrTitle => 'Scan QR Code';

  @override
  String get qrSubtitle => 'Pair quickly from the monitor';

  @override
  String get qrAction => 'Open Camera';

  @override
  String get manualCardTitle => 'Manual IP';

  @override
  String get manualCardSubtitle => 'Address / Port';

  @override
  String get manualCardAction => 'Enter Address';

  @override
  String get manualTitle => 'Find a Computer on the Network or Enter Its IP';

  @override
  String get manualHelp =>
      'Enter the address shown in SpaceLink Host on the computer.';

  @override
  String get manualHostLabel => 'Host IP / Computer Name';

  @override
  String get manualPortLabel => 'Port';

  @override
  String get manualInvalid => 'Enter an address like 192.168.1.20';

  @override
  String get pinLabel => 'Pairing PIN (shown on the host)';

  @override
  String get hostsTitle => 'Discovered Windows Computers';

  @override
  String hostsReadyCount(int count) {
    return '$count Ready';
  }

  @override
  String get hostsSearching =>
      'Searching for computers running SpaceLink Host…';

  @override
  String get hostsUnsupported =>
      'Automatic search is not available in a browser. Enter the address shown in SpaceLink Host.';

  @override
  String get hostsSearchFailed =>
      'The network could not be searched. You can still connect by address.';

  @override
  String get hostSubtitle => 'SpaceLink Host';

  @override
  String get hostReady => 'Ready & Listening';

  @override
  String get tipsTitle => 'Second Screen Tips';

  @override
  String get tipsBody =>
      'Once connected, this device is linked to your Windows computer. Showing the desktop here as a second monitor arrives in a later version.';

  @override
  String get wideEyebrow => 'Connection hub';

  @override
  String get wideHeadline => 'Connect to Your Windows Computer';

  @override
  String get capabilitiesTitle => 'Client Capabilities & Compatibility';

  @override
  String get capabilityDecoder => 'H.264 hardware decoder';

  @override
  String get capabilityInput => 'Mouse & keyboard input';

  @override
  String get recentTitle => 'Recently Connected Computers';

  @override
  String get recentBody =>
      'Computers you have connected to will be listed here.';

  @override
  String get notVisibleTitle => 'Host not showing up?';

  @override
  String notVisibleBody(int port) {
    return 'Make sure the computer is on and SpaceLink Host is running. Check that its firewall allows TCP port $port on the local network.';
  }

  @override
  String connectingTitle(String host) {
    return 'Connecting to $host…';
  }

  @override
  String get connectingSubtitle => 'Opening the link to the host';

  @override
  String get stepHandshake => 'Connection and handshake';

  @override
  String get stepInProgress => 'In progress';

  @override
  String get stepEncryption => 'End-to-end encryption';

  @override
  String get stepVideo => 'Screen stream';

  @override
  String get cancelConnect => 'Stop Connecting';

  @override
  String get problemOfflineTitle => 'Could Not Connect / Host Offline';

  @override
  String problemTimeoutBody(String address) {
    return 'No answer from $address. Check the address and that SpaceLink Host is running.';
  }

  @override
  String problemUnreachableBody(String address, int port) {
    return '$address cannot be reached. The computer may be off, on another network, or its firewall may be blocking port $port.';
  }

  @override
  String get problemNotSpaceLinkTitle => 'Not a SpaceLink Host';

  @override
  String problemNotSpaceLinkBody(String address) {
    return 'Something answered at $address, but it is not SpaceLink Host. Check the address and port.';
  }

  @override
  String get problemRejectedTitle => 'Connection Refused';

  @override
  String problemVersionBody(int hostVersion, int clientVersion) {
    return 'The host uses protocol v$hostVersion and this app uses v$clientVersion. Update SpaceLink on both devices to the same version.';
  }

  @override
  String get problemEndedTitle => 'Disconnected';

  @override
  String get problemHostEndedBody => 'The host ended the session.';

  @override
  String get problemProtocolBody =>
      'The host sent data this app does not understand. Both devices may need an update.';

  @override
  String get problemLostBody =>
      'The connection to the host was lost. Check the network and that the computer is still on.';

  @override
  String get errorCode => 'ERROR_CODE';

  @override
  String get diagnose => 'Run Network Diagnosis';

  @override
  String get chooseOther => 'Choose Another Computer';

  @override
  String get latencyMeasuring => 'Measuring latency…';

  @override
  String latencyValue(String value) {
    return '$value Latency';
  }

  @override
  String connectedTo(String host) {
    return 'Connected to $host';
  }

  @override
  String get noVideoYet =>
      'Showing the screen in a browser arrives in a later version.';

  @override
  String get inputMouse => 'Mouse';

  @override
  String get inputPen => 'Pen';

  @override
  String get pairingTitle => 'Device Pairing';

  @override
  String get pairingSubtitle => 'Host search channel';

  @override
  String get pairingSoonBody =>
      'Pairing by QR code is not available yet. When you connect to a new computer from the list or by address, it asks for the PIN shown on that computer.';

  @override
  String get pairingAlign =>
      'Align the SpaceLink QR code on your monitor inside the frame';

  @override
  String get pairingOrPin => 'Or connect with a 6-digit PIN';

  @override
  String get pairingCode => 'Session verification code';

  @override
  String get pairingConnect => 'Connect with PIN';

  @override
  String get pairingManual => 'Connect by Manual IP';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsApp => 'Application';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageHelp =>
      'Applies until the app is closed; the system language is used at start.';

  @override
  String get languageSystem => 'System';

  @override
  String get settingsDeviceName => 'Device name';

  @override
  String get settingsDeviceNameHelp => 'Shown on the host when connected.';

  @override
  String get settingsVersion => 'Version';

  @override
  String get settingsProtocol => 'Protocol';

  @override
  String get settingsQuality => 'Display & Stream Quality';

  @override
  String get settingsResolution => 'Resolution scale';

  @override
  String get settingsResolutionHelp =>
      'Resolution the host renders for this device.';

  @override
  String get settingsFrameRate => 'Target frame rate';

  @override
  String get settingsFrameRateHelp => 'Frames per second of the stream.';

  @override
  String get settingsLowLatency => 'Low latency mode';

  @override
  String get settingsLowLatencyHelp =>
      'Prefers responsiveness over image quality.';

  @override
  String get settingsBattery => 'Battery saver';

  @override
  String get settingsBatteryHelp =>
      'Lowers frame rate to reduce heat and power use.';

  @override
  String get settingsInput => 'Input & Interaction';

  @override
  String get settingsTouch => 'Touch screen (direct touch)';

  @override
  String get settingsTouchHelp => 'A tap clicks at the point you touch.';

  @override
  String get settingsTrackpad => 'Virtual trackpad';

  @override
  String get settingsTrackpadHelp => 'Move the pointer with relative motion.';

  @override
  String get settingsStylus => 'Stylus pressure';

  @override
  String get settingsStylusHelp => 'Send pen pressure to the host.';

  @override
  String get settingsWakelock => 'Keep screen on';

  @override
  String get settingsWakelockHelp => 'Prevents sleep while connected.';

  @override
  String get settingsUsb => 'USB Direct Connection Guide';

  @override
  String pinScreenSubtitle(String host) {
    return 'Enter the 6-digit code shown in SpaceLink Host on $host.';
  }

  @override
  String pinWrong(int count) {
    return 'Wrong code. $count attempts left.';
  }

  @override
  String get pinOrApprove =>
      'Or approve this device on the computer, in SpaceLink Host > Connections.';

  @override
  String get pairHostRejectedBody => 'The computer turned this device down.';

  @override
  String get pairTooManyBody =>
      'Too many wrong codes. Pairing is off on the computer for a minute; try again after that.';

  @override
  String get pairTimeoutBody =>
      'Pairing timed out. Try again and enter the code within two minutes.';

  @override
  String get pairCooldownBody =>
      'Pairing is off on the computer for a moment after too many wrong codes. Try again in a minute.';

  @override
  String get videoWaiting => 'Waiting for the host\'s screen…';
}
