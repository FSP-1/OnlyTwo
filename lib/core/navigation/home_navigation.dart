import 'package:flutter/widgets.dart';

class HomeNavigation extends InheritedWidget {
  const HomeNavigation({
    super.key,
    required this.selectHome,
    required super.child,
  });

  final VoidCallback selectHome;

  static void goHome(BuildContext context) {
    final selection = context.getInheritedWidgetOfExactType<HomeNavigation>();
    final navigator = Navigator.of(context, rootNavigator: true);
    selection?.selectHome();
    navigator.popUntil((route) => route.isFirst);
  }

  @override
  bool updateShouldNotify(HomeNavigation oldWidget) =>
      oldWidget.selectHome != selectHome;
}
