import 'package:material_ui/material_ui.dart';

/// A one-line search box with a search icon and a clear button. Feature
/// code uses this wrapper, never a raw [TextField], for searching.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.clearTooltip,
    required this.onSubmitted,
    this.onCleared,
  });

  final TextEditingController controller;
  final String hint;
  final String clearTooltip;

  /// The user pressed search on the keyboard.
  final ValueChanged<String> onSubmitted;

  /// The user tapped the clear button; the text is already empty. Null
  /// when clearing only empties the field.
  final VoidCallback? onCleared;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    textInputAction: TextInputAction.search,
    onSubmitted: onSubmitted,
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: const Icon(Icons.search),
      suffixIcon: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) => value.text.isEmpty
            ? const SizedBox.shrink()
            : IconButton(
                icon: const Icon(Icons.close),
                tooltip: clearTooltip,
                onPressed: () {
                  controller.clear();
                  onCleared?.call();
                },
              ),
      ),
    ),
  );
}
