import 'package:flutter/material.dart';

import '../../core/app_info.dart';
import '../../core/protocol_info.dart';

/// Placeholder shell. Real UI comes from the approved Stitch designs
/// (milestone 5); host discovery and connection arrive in milestone 1.
class ConnectionScreen extends StatelessWidget {
  const ConnectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(AppInfo.name, style: textTheme.headlineMedium),
            const SizedBox(height: 12),
            Text(
              'Version ${AppInfo.version} · Protocol v${ProtocolInfo.version}',
              style: textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
