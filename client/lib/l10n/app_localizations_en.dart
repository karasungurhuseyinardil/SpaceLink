// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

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
      'Computers this device connected to. Tap Connect to reconnect.';

  @override
  String get performanceBody =>
      'Connect to a computer to see live latency, frame rate and bitrate graphs.';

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
      'Connect over a USB cable with USB tethering or adb port forwarding.';

  @override
  String get qrTitle => 'Scan QR Code';

  @override
  String get qrSubtitle => 'Pair in one step from the monitor';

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
  String get hostsTitle => 'Discovered Computers and Phones';

  @override
  String hostsReadyCount(int count) {
    return '$count Ready';
  }

  @override
  String get hostsSearching =>
      'Searching for computers running SpaceLink Host and phones sharing their screen…';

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
      'Once connected, this device shows the screen of your Windows computer. Choose which monitor is streamed and the quality in SpaceLink Host.';

  @override
  String get wideEyebrow => 'Connection hub';

  @override
  String get wideHeadline => 'Connect to Your Windows Computer';

  @override
  String get capabilitiesTitle => 'Client Capabilities & Compatibility';

  @override
  String get capabilityDecoder => 'H.264 hardware decoder';

  @override
  String get recentTitle => 'Recently Connected Computers';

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
      'This browser cannot decode the screen. Open SpaceLink from the computer (https://<computer address>:47800) in a current Chrome, Edge or Safari, or use the Windows or Android app.';

  @override
  String get pairingTitle => 'Device Pairing';

  @override
  String get pairingSubtitle => 'Host search channel';

  @override
  String get pairingAlign =>
      'Align the SpaceLink QR code on your monitor inside the frame';

  @override
  String get pairingConnect => 'Connect and Pair';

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
      'Saved on this device. System follows the device language.';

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
  String get settingsWakelock => 'Keep screen on';

  @override
  String get settingsWakelockHelp =>
      'Keeps this display from sleeping while connected.';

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

  @override
  String get historyEmpty =>
      'No computers yet. Computers you connect to appear here.';

  @override
  String get historyRemove => 'Remove from history';

  @override
  String get agoNow => 'just now';

  @override
  String agoMinutes(int count) {
    return '$count min ago';
  }

  @override
  String agoHours(int count) {
    return '$count h ago';
  }

  @override
  String agoDays(int count) {
    return '$count d ago';
  }

  @override
  String get perfLive => 'Live';

  @override
  String get perfLastSession => 'Last session';

  @override
  String get perfNotConnected => 'Not connected';

  @override
  String get perfFindHost => 'Find a Computer';

  @override
  String get perfLatency => 'Latency (round trip)';

  @override
  String get perfFrameRate => 'Frame rate';

  @override
  String get perfBitrate => 'Video bitrate';

  @override
  String get perfHost => 'Computer';

  @override
  String get perfResolution => 'Stream';

  @override
  String get perfTarget => 'Target bitrate';

  @override
  String get perfDuration => 'Session time';

  @override
  String get perfFrames => 'Pictures shown';

  @override
  String get perfData => 'Video received';

  @override
  String get perfDecoder => 'Decoder';

  @override
  String get perfDecoderNone => 'Not available';

  @override
  String get usbGuideTitle => 'USB Connection';

  @override
  String get usbGuideIntro =>
      'SpaceLink Host listens on every network connection of the computer, so a USB cable works once it carries a network link. Pick one of the two ways below.';

  @override
  String get usbTetherTitle => 'USB tethering';

  @override
  String get usbRecommended => 'Recommended';

  @override
  String get usbTetherBody =>
      'The cable becomes a small private network between the phone and the computer. Works without Wi-Fi.';

  @override
  String get usbTetherStep1 =>
      'Connect the device to the computer with a USB cable.';

  @override
  String get usbTetherStep2Android =>
      'On the phone open Settings > Network & internet > Hotspot & tethering and turn on USB tethering.';

  @override
  String get usbTetherStep3 =>
      'Return to Discover: the computer appears in the list within a few seconds. Connect to it as usual.';

  @override
  String get usbAdbTitle => 'adb port forwarding';

  @override
  String get usbAdbBody =>
      'For Android devices with USB debugging on. The phone reaches the computer through the cable on 127.0.0.1.';

  @override
  String get usbAdbStep1 =>
      'Turn on Developer options > USB debugging and allow the computer when the phone asks.';

  @override
  String get usbAdbStep2 =>
      'On the computer, with Android platform tools installed, run:';

  @override
  String get usbAdbStep3 =>
      'Then connect here. Run the command again after reconnecting the cable.';

  @override
  String usbAdbConnect(int port) {
    return 'Connect to 127.0.0.1:$port';
  }

  @override
  String get usbFirewallNote =>
      'Windows may treat the USB network as a new public network. If the computer does not show up, open SpaceLink Host > Settings and add the firewall rule.';

  @override
  String get diagnosisTitle => 'Network Diagnosis';

  @override
  String get diagnosisAgain => 'Run Again';

  @override
  String get diagnosisSameNetwork => 'Same local network';

  @override
  String get diagnosisResolve => 'Address found';

  @override
  String get diagnosisPort => 'Port open';

  @override
  String get diagnosisWebSocket => 'SpaceLink answers';

  @override
  String get diagnosisOk => 'OK';

  @override
  String get diagnosisFail => 'FAIL';

  @override
  String get diagnosisAdviceNetwork =>
      'This device is not on the same network range as the computer. Connect both to the same Wi-Fi, or use USB.';

  @override
  String get diagnosisAdviceResolve =>
      'The computer name could not be resolved. Enter its IP address shown in SpaceLink Host instead.';

  @override
  String get diagnosisAdvicePort =>
      'Nothing accepts connections on this port. Check that SpaceLink Host is running and that its firewall rule is added (SpaceLink Host > Settings).';

  @override
  String get diagnosisAdviceWebSocket =>
      'The port is open but SpaceLink did not answer. Another program may be using this port.';

  @override
  String get diagnosisAdviceOk => 'Every check passed. Try connecting again.';

  @override
  String get stepAuth => 'Identity and pairing';

  @override
  String get stepQueued => 'Next';

  @override
  String get pinAfterConnect =>
      'If this device is new to the computer, the PIN shown in SpaceLink Host is asked after you connect.';

  @override
  String get capabilityDecoderMissing => 'Not available in this browser';

  @override
  String get capabilityDiscovery => 'Automatic computer search';

  @override
  String get capabilityDiscoveryMissing => 'Enter the address by hand';

  @override
  String get capabilityAvailable => 'Available';

  @override
  String get capabilityWakelockMissing => 'Not available on this platform';

  @override
  String get orientationAuto => 'Auto rotate';

  @override
  String get orientationLandscape => 'Landscape';

  @override
  String get orientationPortrait => 'Portrait';

  @override
  String get pictureOptions => 'Picture';

  @override
  String get pictureFitTitle => 'Picture fit';

  @override
  String get pictureFitHelp =>
      'Fit shows the whole screen; Fill uses the whole display and crops the edges.';

  @override
  String get pictureFitContain => 'Fit';

  @override
  String get pictureFitCover => 'Fill';

  @override
  String get settingsStreamOnHost => 'Resolution, frame rate and bitrate';

  @override
  String get settingsStreamOnHostHelp =>
      'Chosen on the computer in SpaceLink Host > Settings > Stream & Performance; one stream serves every device.';

  @override
  String get settingsConnection => 'Connection';

  @override
  String get settingsClearHistory => 'Connection history';

  @override
  String settingsClearHistoryHelp(int count) {
    return '$count computers saved on this device.';
  }

  @override
  String get settingsClear => 'Clear';

  @override
  String get touchModeTitle => 'Touch';

  @override
  String get touchModeHelp =>
      'Direct: your finger touches the computer screen where you tap. Trackpad: move the mouse pointer like on a laptop touchpad; tap to click, two-finger tap for right click, two fingers to scroll, tap then drag to drag.';

  @override
  String get touchModeDirect => 'Direct touch';

  @override
  String get touchModeTrackpad => 'Trackpad';

  @override
  String get keyboard => 'Keyboard';

  @override
  String get keyboardShowDevice => 'Show this device\'s keyboard';

  @override
  String get keyDelete => 'Del';

  @override
  String get viewOnly => 'View only';

  @override
  String get viewOnlyHelp =>
      'The computer has not allowed this device to control it. Turn on Control for this device in SpaceLink Host > Devices.';

  @override
  String get pairingLinkTitle => 'Pairing link';

  @override
  String get pairingLinkHelp =>
      'No camera? In SpaceLink Host > Connections, choose \"Copy Pairing Link\" and paste it here.';

  @override
  String get pairingLinkHelpNoCamera =>
      'In SpaceLink Host > Connections, choose \"Copy Pairing Link\" and paste it here. It connects and enters the PIN for you.';

  @override
  String get pairingLinkInvalid => 'This is not a SpaceLink pairing link.';

  @override
  String get pairingNotSpaceLink =>
      'That code is not a SpaceLink pairing code. Scan the code in SpaceLink Host > Connections.';

  @override
  String get pairingPinLater =>
      'Connecting by address instead? If this device is new to the computer, you enter the 6-digit PIN shown in SpaceLink Host right after connecting.';

  @override
  String get pairingWithLink => 'Scan QR code or paste a pairing link';

  @override
  String get paste => 'Paste';

  @override
  String get cameraDenied =>
      'Camera access was not allowed. Allow it in the system settings, or paste the pairing link below.';

  @override
  String get cameraUnavailable =>
      'The camera cannot be used here. In a browser this needs https; paste the pairing link below instead.';

  @override
  String get pairingCode => 'Session verification code';

  @override
  String get fingerprintTitle => 'Computer\'s certificate fingerprint';

  @override
  String get fingerprintHelp =>
      'It should match the one in SpaceLink Host > Settings > Security. If it does not, do not pair.';

  @override
  String get problemCertificateTitle => 'Computer\'s Identity Changed';

  @override
  String get problemCertificateBody =>
      'This computer presented a different certificate than when this device paired with it, so the connection was stopped. If SpaceLink Host was reinstalled or its certificate renewed, forget this computer here and pair again. Otherwise someone on the network may be impersonating it: do not continue.';

  @override
  String get forgetAndPair => 'Forget and Pair Again';

  @override
  String get trustCertificate => 'Trust This Computer\'s Certificate';

  @override
  String get problemUnreachableWeb =>
      'In a browser, open the computer once over https and accept its certificate (button below), then try again.';

  @override
  String get capabilityDiscoveryOrigin => 'The computer that served this page';

  @override
  String reconnectingTitle(String host) {
    return 'Reconnecting to $host…';
  }

  @override
  String reconnectingSubtitle(int count) {
    return 'The connection dropped. Attempt $count; trying for up to five minutes.';
  }

  @override
  String get settingsAutoReconnect => 'Reconnect automatically';

  @override
  String get settingsAutoReconnectHelp =>
      'When the connection drops or the computer restarts SpaceLink Host, connect again for up to five minutes.';

  @override
  String get approvalWaitingTitle => 'Waiting for approval on the computer';

  @override
  String approvalWaitingBody(String host) {
    return 'SpaceLink Host on $host asks before every connection. Accept this device on its Connections page.';
  }

  @override
  String get screenshot => 'Screenshot';

  @override
  String screenshotSaved(String where) {
    return 'Screenshot saved: $where';
  }

  @override
  String get screenshotFailed => 'The computer sent no screenshot.';

  @override
  String get screenshotNotSaved =>
      'Saving screenshots is not available on this device yet.';

  @override
  String get approvalTitle => 'Connection approval';

  @override
  String approvalSubtitle(String host) {
    return 'This device is paired with $host.';
  }

  @override
  String get shareCardTitle => 'Share this phone';

  @override
  String get shareCardBody =>
      'Let another phone, a tablet or a computer see and control this screen.';

  @override
  String get shareTitle => 'Share this screen';

  @override
  String get shareIntro =>
      'Other devices with SpaceLink can view this phone and, if you allow it, control it with touch. They find it in their list, scan the QR code, or type the address and PIN.';

  @override
  String get shareStart => 'Start sharing';

  @override
  String get shareStop => 'Stop sharing';

  @override
  String get shareStarting => 'Starting…';

  @override
  String get shareLive => 'Sharing';

  @override
  String get shareAddress => 'Address';

  @override
  String get sharePin => 'PIN for new devices';

  @override
  String get shareQrHint =>
      'Scan with SpaceLink on the other device: it connects and pairs in one step.';

  @override
  String get shareFingerprint => 'Certificate';

  @override
  String get shareControlTitle => 'Remote control';

  @override
  String get shareControlOff =>
      'Android lets other devices touch this phone only through an accessibility service. Switch on \"SpaceLink remote control\" in Settings > Accessibility, then come back.';

  @override
  String get shareControlOpen => 'Open accessibility settings';

  @override
  String get shareControlReady =>
      'On: viewers can tap, swipe, go Back and Home, and type into the selected field.';

  @override
  String get shareAllowControl => 'Allow control';

  @override
  String get shareAllowControlBody => 'When off, viewers can only watch.';

  @override
  String get shareAsk => 'Ask before every connection';

  @override
  String get shareAskBody => 'Paired devices wait for you to accept each time.';

  @override
  String get shareRequests => 'Waiting for you';

  @override
  String get shareRequestNew => 'wants to pair with this phone';

  @override
  String get shareRequestKnown => 'wants to connect';

  @override
  String get shareApprove => 'Accept';

  @override
  String get shareReject => 'Reject';

  @override
  String get shareViewers => 'Connected';

  @override
  String get shareNoViewers => 'No device is viewing this phone.';

  @override
  String get shareDisconnect => 'Disconnect';

  @override
  String get sharePaired => 'Paired devices';

  @override
  String get shareForget => 'Forget';

  @override
  String get shareProblemDenied => 'Screen capture was not allowed.';

  @override
  String shareProblemPort(int port) {
    return 'Port $port is in use; another app may be sharing.';
  }

  @override
  String get shareProblemCapture =>
      'This phone could not capture or encode its screen.';

  @override
  String get shareProblemSystem => 'Sharing was stopped from the system.';

  @override
  String get shareBackgroundNote =>
      'Sharing keeps running when you leave the app; a notification shows it. Swiping SpaceLink away from recent apps stops it.';
}
