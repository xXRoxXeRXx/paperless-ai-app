import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../scan/presentation/scan_capture.dart';
import 'upload_entry.dart';

/// The floating button for adding Documents, on the Overview and the
/// Documents tab, built as a Material 3 FAB menu: tapping it opens "Scan
/// document" and "Upload file" above it. Shows nothing unless the
/// [Capabilities] allow uploading, which a scan needs too.
///
/// Lists under it keep [AppSizeTokens.fabClearance] free at their end, so
/// the button never covers their last row.
class AddDocumentFab extends ConsumerWidget {
  const AddDocumentFab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final upload = ref.watch(capabilitiesProvider).value?.upload;
    if (upload == null || !upload.isAvailable) return const SizedBox.shrink();
    return const _FabMenu();
  }
}

class _FabMenu extends ConsumerStatefulWidget {
  const _FabMenu();

  @override
  ConsumerState<_FabMenu> createState() => _FabMenuState();
}

class _FabMenuState extends ConsumerState<_FabMenu>
    with SingleTickerProviderStateMixin {
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  late final GoRouter _router;

  /// 0 while closed, 1 while open; drives the button's morph and the
  /// staggered entrance of the menu items.
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: AppMotionTokens.medium,
    reverseDuration: AppMotionTokens.short,
  )..addStatusListener(_settle);

  @override
  void initState() {
    super.initState();
    // The open menu lies over the whole app: it goes with any navigation,
    // also one the user did not start here, such as a share.
    _router = ref.read(routerProvider)..routerDelegate.addListener(_close);
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_close);
    _progress.dispose();
    super.dispose();
  }

  /// Rebuilds the menu when it has fully opened (or starts closing), so
  /// the open menu is drawn without its entrance transitions.
  void _settle(AnimationStatus status) {
    if (mounted && _portal.isShowing) setState(() {});
  }

  void _open() {
    setState(_portal.show);
    _progress.forward();
  }

  void _close() {
    if (!mounted ||
        !_portal.isShowing ||
        _progress.status == AnimationStatus.reverse) {
      return;
    }
    _progress.reverse().whenComplete(() {
      if (mounted && _progress.isDismissed) setState(_portal.hide);
    });
  }

  void _upload() {
    _close();
    ref.read(uploadEntryProvider).open();
  }

  void _scan() {
    _close();
    startScan(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    // The open menu sits in the root overlay so it floats above the
    // navigation bar; its button takes the place of the closed one.
    return OverlayPortal(
      overlayLocation: OverlayChildLocation.rootOverlay,
      controller: _portal,
      overlayChildBuilder: _buildOpen,
      child: CompositedTransformTarget(
        link: _link,
        child: _portal.isShowing
            ? const SizedBox.square(dimension: AppSizeTokens.fab)
            : _ToggleButton(open: false, progress: _progress, onPressed: _open),
      ),
    );
  }

  Widget _buildOpen(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final items = [
      (Icons.document_scanner_outlined, l10n.addDocumentScan, _scan),
      (Icons.upload_file_outlined, l10n.addDocumentUpload, _upload),
    ];
    final settled = _progress.isCompleted;
    return Stack(
      children: [
        // Material 3 draws no scrim behind a FAB menu; a tap anywhere
        // outside it still closes it.
        Positioned.fill(
          child: GestureDetector(
            key: const Key('add-document-fab-backdrop'),
            behavior: HitTestBehavior.opaque,
            onTap: _close,
            child: const SizedBox.expand(),
          ),
        ),
        CompositedTransformFollower(
          link: _link,
          targetAnchor: Alignment.bottomRight,
          followerAnchor: Alignment.bottomRight,
          // Every part is sized to whole physical pixels, so laid out
          // from the button's edge each one starts on a whole pixel.
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (index, (icon, label, onPressed))
                  in items.indexed) ...[
                _MenuItem(
                  icon: icon,
                  label: label,
                  onPressed: onPressed,
                  animation: settled ? null : _entrance(index, items.length),
                ),
                _PixelSnapped(
                  child: SizedBox(
                    height: index < items.length - 1
                        ? AppSpacingTokens.xs
                        : AppSpacingTokens.sm,
                  ),
                ),
              ],
              _PixelSnapped(
                child: _ToggleButton(
                  open: true,
                  progress: _progress,
                  onPressed: _close,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The item nearest the button comes in first, the top one last.
  Animation<double> _entrance(int index, int count) {
    const stagger = 0.2;
    final start = (count - 1 - index) * stagger;
    return CurvedAnimation(
      parent: _progress,
      curve: Interval(
        start,
        start + 1 - (count - 1) * stagger,
        curve: AppMotionTokens.standard,
      ),
    );
  }
}

/// The FAB that opens and closes the menu. Closed it is the theme's plain
/// Material 3 FAB; opening morphs it into a round, primary close button.
class _ToggleButton extends StatelessWidget {
  const _ToggleButton({
    required this.open,
    required this.progress,
    required this.onPressed,
  });

  final bool open;
  final Animation<double> progress;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final t = AppMotionTokens.standard.transform(progress.value);
        return FloatingActionButton(
          key: const Key('add-document-fab'),
          heroTag: null,
          backgroundColor: Color.lerp(
            colors.primaryContainer,
            colors.primary,
            t,
          ),
          foregroundColor: Color.lerp(
            colors.onPrimaryContainer,
            colors.onPrimary,
            t,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              lerpDouble(AppShapeTokens.medium, AppSizeTokens.fab / 2, t)!,
            ),
          ),
          tooltip: open ? l10n.addDocumentClose : l10n.addDocumentOpen,
          onPressed: onPressed,
          child: Icon(t < 0.5 ? Icons.add : Icons.close),
        );
      },
    );
  }
}

/// One item of the open menu: a Material 3 FAB menu item, icon and label
/// in one flat pill that grows out from the button's edge.
///
/// While [animation] runs the item fades and grows in; once the menu is
/// open (no [animation]) it is drawn plainly, without the opacity layer
/// and clip of the entrance, whose offscreen rendering blurred the label.
class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.animation,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Animation<double>? animation;

  @override
  Widget build(BuildContext context) {
    // Snapped on its own, so its left edge, and the label after it, lands
    // on a whole physical pixel although the label's width does not.
    final item = _PixelSnapped(
      child: FloatingActionButton.extended(
        heroTag: null,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: const StadiumBorder(),
        extendedPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacingTokens.lg,
        ),
        extendedIconLabelSpacing: AppSpacingTokens.sm,
        extendedTextStyle: Theme.of(context).textTheme.titleMedium,
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
      ),
    );
    final entrance = animation;
    if (entrance == null) return item;
    return FadeTransition(
      opacity: entrance,
      child: SizeTransition(
        sizeFactor: entrance,
        axis: Axis.horizontal,
        alignment: Alignment.centerRight,
        child: item,
      ),
    );
  }
}

/// Sizes [child] up to whole physical pixels, child at the top left.
///
/// Text has fractional widths, so a menu aligned to the button's right
/// edge would start its items, and draw their labels, between physical
/// pixels, which renders them soft. Rounded up, every edge that is placed
/// from the button's (whole-pixel) edge stays on whole pixels.
class _PixelSnapped extends SingleChildRenderObjectWidget {
  const _PixelSnapped({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPixelSnapped(MediaQuery.devicePixelRatioOf(context));

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPixelSnapped renderObject,
  ) {
    renderObject.devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
  }
}

class _RenderPixelSnapped extends RenderShiftedBox {
  _RenderPixelSnapped(this._devicePixelRatio) : super(null);

  double _devicePixelRatio;
  set devicePixelRatio(double value) {
    if (value == _devicePixelRatio) return;
    _devicePixelRatio = value;
    markNeedsLayout();
  }

  double _snap(double logical) =>
      (logical * _devicePixelRatio - 1e-6).ceilToDouble() / _devicePixelRatio;

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints.loosen(), parentUsesSize: true);
    size = constraints.constrain(
      Size(_snap(child.size.width), _snap(child.size.height)),
    );
    (child.parentData! as BoxParentData).offset = Offset.zero;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    final childSize = child.getDryLayout(constraints.loosen());
    return constraints.constrain(
      Size(_snap(childSize.width), _snap(childSize.height)),
    );
  }
}
