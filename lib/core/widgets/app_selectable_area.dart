import 'package:material_ui/material_ui.dart';

/// Makes the text inside [child] selectable by the user. Feature code uses
/// this wrapper, never [SelectionArea] directly.
class AppSelectableArea extends StatelessWidget {
  const AppSelectableArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SelectionArea(child: child);
}
