import 'package:material_ui/material_ui.dart';

/// The app bar's back button, with the platform's back icon and tooltip.
/// Feature code uses this wrapper, never Material's [BackButton] directly.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => BackButton(onPressed: onPressed);
}
