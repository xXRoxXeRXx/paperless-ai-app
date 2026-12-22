import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_markdown_view.dart';
import '../../../core/widgets/app_tap_target.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/chat_event.dart';

/// An answer text, rendered as selectable Markdown, with its Source
/// markers (`[n]`, or full-width `【n】`) shown as small numbered badges that name their Source. A marker
/// without a matching Source (the AI may invent one) stays plain text, as
/// does a marker still cut in half while streaming. Raw HTML in the answer
/// is never rendered, and images are shown only by their alt text: the
/// answer never loads anything from the network. Tapping a marker calls
/// [onOpenSource]; tapping an `http`/`https` link calls [onOpenLink].
class ChatAnswerText extends StatelessWidget {
  const ChatAnswerText({
    super.key,
    required this.text,
    required this.sources,
    this.onOpenSource,
    this.onOpenLink,
  });

  final String text;
  final List<ChatSource> sources;

  /// Opens the Source a tapped marker cites.
  final ValueChanged<ChatSource>? onOpenSource;

  /// Called when the user taps an `http`/`https` link in the answer.
  final ValueChanged<Uri>? onOpenLink;

  @override
  Widget build(BuildContext context) {
    final byNumber = {
      for (final s in sources)
        if (s.citedInText) s.number: s,
    };
    final onOpen = onOpenSource;
    return AppMarkdownView(
      data: text,
      onTapLink: onOpenLink,
      inlines: [
        AppMarkdownInline(
          // `[n]` counts only when n is the number of one of the answer's
          // Sources; any other number stays text. A number too long to
          // read is no Source's number either. Some models cite in
          // full-width form, `【n】` or `［n］`, at times with full-width
          // digits: those count the same.
          pattern: r'[\[【［]([0-9０-９]+)[\]】］]',
          recognise: (match) {
            final number = int.tryParse(_asciiDigits(match[1]!));
            return byNumber.containsKey(number) ? '$number' : null;
          },
          build: (context, value) {
            final source = byNumber[int.parse(value)]!;
            return SourceMarker(
              source: source,
              onTap: onOpen == null ? null : () => onOpen(source),
            );
          },
        ),
      ],
    );
  }
}

/// [digits] with full-width digits (`０`–`９`) turned into ASCII ones.
String _asciiDigits(String digits) => String.fromCharCodes(
  digits.runes.map((c) => c >= 0xFF10 && c <= 0xFF19 ? c - 0xFF10 + 0x30 : c),
);

/// A marker in the answer text: the Source's number in a badge, with a
/// tooltip naming the Source it cites. Tapping it calls [onTap].
class SourceMarker extends StatelessWidget {
  const SourceMarker({super.key, required this.source, this.onTap});

  final ChatSource source;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tooltip = AppLocalizations.of(context)
        .chatSourceMarker(source.number, source.title);
    return _ExpandedTapTarget(
      minSize: kMinInteractiveDimension,
      label: tooltip,
      textDirection: Directionality.of(context),
      onTap: onTap,
      child: Tooltip(
        message: tooltip,
        child: AppTapTarget(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SourceNumberBadge(source.number),
        ),
      ),
    );
  }
}

/// Expands the hit-test and semantic bounds of a small inline child to at
/// least [minSize] on each axis without changing its layout size.
class _ExpandedTapTarget extends SingleChildRenderObjectWidget {
  const _ExpandedTapTarget({
    required this.minSize,
    required this.label,
    required this.textDirection,
    required this.onTap,
    required super.child,
  });

  final double minSize;
  final String label;
  final TextDirection textDirection;
  final VoidCallback? onTap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderExpandedTapTarget(
        minSize: minSize,
        label: label,
        textDirection: textDirection,
        onTap: onTap,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderExpandedTapTarget renderObject,
  ) {
    renderObject
      ..minSize = minSize
      ..label = label
      ..textDirection = textDirection
      ..onTap = onTap;
  }
}

class _RenderExpandedTapTarget extends RenderProxyBox {
  _RenderExpandedTapTarget({
    required this._minSize,
    required this._label,
    required this._textDirection,
    required this._onTap,
  });

  double _minSize;
  set minSize(double value) {
    if (_minSize == value) return;
    _minSize = value;
    markNeedsSemanticsUpdate();
  }

  String _label;
  set label(String value) {
    if (_label == value) return;
    _label = value;
    markNeedsSemanticsUpdate();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsSemanticsUpdate();
  }

  VoidCallback? _onTap;
  set onTap(VoidCallback? value) {
    if (_onTap == value) return;
    _onTap = value;
    markNeedsSemanticsUpdate();
  }

  Rect get _expandedRect {
    final dx = math.max(0.0, (_minSize - size.width) / 2);
    final dy = math.max(0.0, (_minSize - size.height) / 2);
    return Rect.fromLTRB(-dx, -dy, size.width + dx, size.height + dy);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!_expandedRect.contains(position)) return false;
    final childPosition = size.contains(position)
        ? position
        : size.center(Offset.zero);
    if (hitTestChildren(result, position: childPosition) ||
        hitTestSelf(position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }

  @override
  Rect get semanticBounds => _expandedRect;

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    // Semantics for the badge and tooltip are represented by this expanded
    // node so no smaller inner tap target is exposed.
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = true
      ..label = _label
      ..textDirection = _textDirection;
    if (_onTap != null) {
      config
        ..isButton = true
        ..onTap = _onTap;
    }
  }
}

/// The number of a Source in a small badge, the same in the answer text
/// and in front of the Source itself.
class SourceNumberBadge extends StatelessWidget {
  const SourceNumberBadge(this.number, {super.key});

  final int number;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.xxs),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacingTokens.sm,
        vertical: AppSpacingTokens.xxs,
      ),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: AppRadii.full,
      ),
      child: Text(
        '$number',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.onSecondaryContainer,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
