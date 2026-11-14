import 'package:flutter/material.dart';

import '../../core/diagnosis/network_diagnosis.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/platform_services.dart' as platform;
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';

/// Runs the network checks against [host] and shows each result.
Future<void> showDiagnosisSheet(BuildContext context, Uri host, {NetworkDiagnosis? diagnose}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DiagnosisSheet(host: host, diagnose: diagnose ?? platform.diagnoseNetwork),
    );

class DiagnosisSheet extends StatefulWidget {
  const DiagnosisSheet({super.key, required this.host, required this.diagnose});

  final Uri host;
  final NetworkDiagnosis diagnose;

  @override
  State<DiagnosisSheet> createState() => _DiagnosisSheetState();
}

class _DiagnosisSheetState extends State<DiagnosisSheet> {
  late Future<List<DiagnosisResult>> _results = widget.diagnose(widget.host);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(SlSpace.margin),
        child: FutureBuilder<List<DiagnosisResult>>(
          future: _results,
          builder: (context, snapshot) {
            final results = snapshot.data;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SlSectionHeader(
                  icon: Icons.network_check,
                  title: l.diagnosisTitle,
                  trailing: Text(
                    '${widget.host.host}:${widget.host.port}',
                    style: SlText.mono(12, color: SlColors.secondary),
                  ),
                ),
                const SizedBox(height: SlSpace.lg),
                if (results == null)
                  const Padding(
                    padding: EdgeInsets.all(SlSpace.lg),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: SlColors.secondary)),
                  )
                else ...[
                  for (final result in results) ...[_ResultRow(result: result), const SizedBox(height: SlSpace.sm)],
                  const SizedBox(height: SlSpace.sm),
                  Text(
                    _advice(l, results),
                    key: const Key('diagnosis-advice'),
                    style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: SlSpace.lg),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _results = widget.diagnose(widget.host)),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: Text(l.diagnosisAgain),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  /// The first failed check decides what to tell the user.
  static String _advice(AppLocalizations l, List<DiagnosisResult> results) {
    for (final result in results) {
      if (!result.ok) {
        return switch (result.check) {
          DiagnosisCheck.sameNetwork => l.diagnosisAdviceNetwork,
          DiagnosisCheck.resolve => l.diagnosisAdviceResolve,
          DiagnosisCheck.port => l.diagnosisAdvicePort,
          DiagnosisCheck.webSocket => l.diagnosisAdviceWebSocket,
        };
      }
    }
    return l.diagnosisAdviceOk;
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.result});

  final DiagnosisResult result;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final title = switch (result.check) {
      DiagnosisCheck.sameNetwork => l.diagnosisSameNetwork,
      DiagnosisCheck.resolve => l.diagnosisResolve,
      DiagnosisCheck.port => l.diagnosisPort,
      DiagnosisCheck.webSocket => l.diagnosisWebSocket,
    };
    final color = result.ok ? SlColors.tertiary : SlColors.error;
    return Container(
      key: Key('diagnosis-${result.check.name}'),
      padding: const EdgeInsets.all(SlSpace.md),
      decoration: BoxDecoration(
        color: SlColors.lowest,
        borderRadius: SlRadius.control,
        border: Border.all(color: SlColors.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(result.ok ? Icons.check_circle_outline : Icons.error_outline, size: 20, color: color),
          const SizedBox(width: SlSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: SlText.bodyLg),
                if (result.detail.isNotEmpty)
                  Text(
                    result.detail,
                    style: SlText.mono(11, color: SlColors.outline),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: SlSpace.sm),
          SlBadge(result.ok ? l.diagnosisOk : l.diagnosisFail, color: color),
        ],
      ),
    );
  }
}
