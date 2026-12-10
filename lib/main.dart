import 'package:material_ui/material_ui.dart';

import 'features/identity/local_profile_screen.dart';

void main() => runApp(const OnlyTwoApp());

class OnlyTwoApp extends StatelessWidget {
  const OnlyTwoApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'OnlyTwo',
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.pink)),
    home: const LocalProfileScreen(),
  );
}
