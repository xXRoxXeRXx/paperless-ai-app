import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// Keeps the focused text field of a form in a scrolling page, and the
/// form's main action below it, above the on-screen keyboard.
///
/// A text field on its own only scrolls its caret into view, so the next
/// field and the button that sends the form stay under the keyboard. Each
/// time the focus moves to a field inside [child], or the keyboard opens,
/// closes or changes height, this scrolls the page as little as it can so
/// that the field and the [AppKeyboardAwareFormAction] inside [child] both
/// show. Where both do not fit, the field goes to the top of the page so
/// as much of what follows it shows as can.
///
/// Place it inside the page's [Scrollable], such as a
/// [SingleChildScrollView].
class AppKeyboardAwareForm extends StatefulWidget {
  const AppKeyboardAwareForm({super.key, required this.child});

  final Widget child;

  @override
  State<AppKeyboardAwareForm> createState() => _AppKeyboardAwareFormState();
}

/// Marks the main action of the enclosing [AppKeyboardAwareForm], such as
/// its Sign in button, to keep it visible with the focused field.
class AppKeyboardAwareFormAction extends StatefulWidget {
  const AppKeyboardAwareFormAction({super.key, required this.child});

  final Widget child;

  @override
  State<AppKeyboardAwareFormAction> createState() =>
      _AppKeyboardAwareFormActionState();
}

class _AppKeyboardAwareFormActionState
    extends State<AppKeyboardAwareFormAction> {
  _AppKeyboardAwareFormState? _form;

  @override
  void initState() {
    super.initState();
    _form = context.findAncestorStateOfType<_AppKeyboardAwareFormState>()
      ?.._action = this;
  }

  @override
  void dispose() {
    if (_form?._action == this) _form!._action = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _AppKeyboardAwareFormState extends State<AppKeyboardAwareForm>
    with WidgetsBindingObserver {
  /// Room kept around the field and the action, for the floating label
  /// above an outlined field.
  static const _margin = AppSpacingTokens.md;

  _AppKeyboardAwareFormActionState? _action;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_schedule);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_schedule);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() => _schedule();

  /// Reveals after the next two frames: the first lays the page out at
  /// its new height, and a text field asks to show its caret at the end of
  /// it; revealing after that keeps the action from being scrolled away
  /// again.
  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        SchedulerBinding.instance
          ..addPostFrameCallback((_) {
            _scheduled = false;
            _reveal();
          })
          ..ensureVisualUpdate();
      })
      ..ensureVisualUpdate();
  }

  /// The focused text field inside this form, if there is one.
  BuildContext? _focusedField() {
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null || !focused.mounted) return null;
    if (focused.findAncestorStateOfType<_AppKeyboardAwareFormState>() != this) {
      return null;
    }
    // The whole field, with its label and helper text, not only the text.
    BuildContext? field;
    focused.visitAncestorElements((element) {
      if (element.widget is TextField) {
        field = element;
        return false;
      }
      return element.widget is! AppKeyboardAwareForm;
    });
    return field;
  }

  void _reveal() {
    if (!mounted) return;
    final field = _focusedField();
    if (field == null) return;
    final form = context.findRenderObject();
    final position = Scrollable.maybeOf(context)?.position;
    if (form is! RenderBox || !form.attached || position == null) return;
    final viewport = RenderAbstractViewport.maybeOf(form);
    if (viewport == null) return;

    Rect? rectOf(BuildContext? context) {
      final box = context?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return null;
      return (box.localToGlobal(Offset.zero, ancestor: form) & box.size)
          .inflate(_margin);
    }

    final fieldRect = rectOf(field);
    if (fieldRect == null) return;
    final actionRect = rectOf(_action?.context);
    final span = actionRect == null
        ? fieldRect
        : fieldRect.expandToInclude(actionRect);

    // Past this offset the top of the field scrolls away ...
    final fieldAtTop = viewport
        .getOffsetToReveal(form, 0, rect: fieldRect)
        .offset;
    // ... and before this one the action is under the keyboard.
    final spanAtBottom = viewport.getOffsetToReveal(form, 1, rect: span).offset;
    final wanted = spanAtBottom > fieldAtTop
        ? fieldAtTop
        : position.pixels.clamp(spanAtBottom, fieldAtTop);
    final target = math.min(
      math.max(wanted, position.minScrollExtent),
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < 0.5) return;

    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(target);
    } else {
      position.animateTo(
        target,
        duration: AppMotionTokens.short,
        curve: AppMotionTokens.standard,
      );
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
