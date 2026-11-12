import 'package:flutter/material.dart';

import 'core/app_info.dart';
import 'features/connection/connection_screen.dart';

class SpaceLinkApp extends StatelessWidget {
  const SpaceLinkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppInfo.name,
      debugShowCheckedModeBanner: false,
      home: const ConnectionScreen(),
    );
  }
}
