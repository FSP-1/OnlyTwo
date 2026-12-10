import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'features/sms_probe/sms_probe_screen.dart';

void main() => runApp(const OnlyTwoApp());

class OnlyTwoApp extends StatelessWidget {
  const OnlyTwoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OnlyTwo',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.pink),
      ),
      home: kDebugMode
          ? const SmsProbeScreen()
          : const Scaffold(body: Center(child: Text('OnlyTwo'))),
    );
  }
}
