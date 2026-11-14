/// One check of the network diagnosis.
enum DiagnosisCheck {
  /// This device has a local network address in the same range as the host.
  sameNetwork,

  /// The host name resolves to an address.
  resolve,

  /// A TCP connection to the host's port succeeds.
  port,

  /// The host answers a WebSocket upgrade, so a SpaceLink host is listening.
  webSocket,
}

class DiagnosisResult {
  const DiagnosisResult(this.check, {required this.ok, this.detail = ''});

  final DiagnosisCheck check;
  final bool ok;

  /// Address, error text or timing, shown as is.
  final String detail;
}

/// Runs the checks for one host address. Implementations: lib/platform/.
typedef NetworkDiagnosis = Future<List<DiagnosisResult>> Function(Uri host);
