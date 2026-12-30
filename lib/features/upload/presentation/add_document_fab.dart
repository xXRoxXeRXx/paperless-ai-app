import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/theme/app_spring.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_fab.dart';
import '../../../core/widgets/app_tap_target.dart';
import '../../../core/widgets/pixel_snapped.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../scan/presentation/scan_capture.dart';
import 'upload_entry.dart';

/// The floating button for adding Documents, on the Overview and the
/// Documents tab, built as a Material 3 FAB menu: tapping it opens "Scan
/// document", "Upload photo" and "Upload file" above it. Shows nothing unless the
/// [Capabilities] allow uploading, which a scan needs too.
///
/// Lists under it keep [AppSizeTokens.fabClearance] free at their end, so
/// the button never covers their last row.
class AddDocumentFab extends ConsumerWidget {
  const AddDocumentFab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final upload = ref.watch(capabilitiesProvider).current?.upload;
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
    with TickerProviderStateMixin {
  static const _itemCount = 3;

  final _portal = OverlayPortalController();
  final _link = LayerLink();
  late final GoRouter _router;

  /// Whether the menu is open or opening, rather than closed or closing.
  bool _open = false;

  /// Whether the open menu has come to rest, so it is drawn without its
  /// entrance transitions.
  bool _settled = false;

  /// The button's morph: 0 while closed, 1 while open.
  late final _morph = AnimationController.unbounded(vsync: this);

  /// How many items are in, counted from the button up. It staggers them:
  /// each item starts to move when the count passes it.
  late final _itemsIn = AnimationController.unbounded(vsync: this)
    ..addListener(_moveItems);

  /// The items' own motion, the one nearest the button first.
  late final _items = [for (var i = 0; i < _itemCount; i++) _ItemMotion(this)];

  @override
  void initState() {
    super.initState();
    // The menu lies over the whole app: it goes with any navigation, also
    // one the user did not start here, such as a share.
    _router = ref.read(routerProvider)..routerDelegate.addListener(_dismiss);
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_dismiss);
    _morph.dispose();
    _itemsIn.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  void _toggle() => _open ? _close() : _show();

  void _show() {
    _portal.show();
    _moveTo(open: true);
  }

  void _close() {
    if (mounted && _open) _moveTo(open: false);
  }

  /// Takes the menu away at once, also while it is closing: the tab it
  /// belongs to may go offstage, where its motion would never end and leave
  /// it lying over the next one.
  void _dismiss() {
    if (!mounted || !_portal.isShowing) return;
    setState(() {
      _open = false;
      _settled = false;
      _portal.hide();
    });
    for (final item in _items) {
      item.reset();
    }
    _morph.value = 0;
    _itemsIn.value = 0;
  }

  void _moveTo({required bool open}) {
    setState(() {
      _open = open;
      _settled = false;
    });
    final still = MediaQuery.disableAnimationsOf(context);
    _morph
        .springTo(open ? 1 : 0, AppMotionTokens.fastSpatial, still: still)
        .whenCompleteOrCancel(_settle);
    _itemsIn
        .springTo(
          open ? _itemCount.toDouble() : 0,
          AppMotionTokens.slowEffects,
          still: still,
        )
        .whenCompleteOrCancel(_settle);
  }

  void _moveItems() {
    final still = MediaQuery.disableAnimationsOf(context);
    for (final (index, item) in _items.indexed) {
      item.moveTo(
        shown: index < _itemsIn.value.round(),
        still: still,
        onRest: _settle,
      );
    }
  }

  /// Once nothing moves any more: draws the open menu plainly, or takes the
  /// closed one away.
  void _settle() {
    if (!mounted ||
        _settled ||
        !_portal.isShowing ||
        _morph.isAnimating ||
        _itemsIn.isAnimating ||
        _items.any((item) => item.isAnimating || item.shown != _open)) {
      return;
    }
    setState(() {
      if (_open) {
        _settled = true;
      } else {
        _portal.hide();
      }
    });
  }

  void _upload() {
    _close();
    unawaited(ref.read(uploadEntryProvider).pickAndUpload());
  }

  void _uploadPhoto() {
    _close();
    unawaited(ref.read(uploadEntryProvider).pickPhotosAndUpload());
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
            : _ToggleButton(open: false, morph: _morph, onPressed: _show),
      ),
    );
  }

  Widget _buildOpen(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final items = [
      (Icons.document_scanner_outlined, l10n.addDocumentScan, _scan),
      (Icons.photo_library_outlined, l10n.addDocumentPhoto, _uploadPhoto),
      (Icons.upload_file_outlined, l10n.addDocumentUpload, _upload),
    ];
    return Stack(
      children: [
        // Material 3 draws no scrim behind a FAB menu; a tap anywhere
        // outside it still closes it.
        if (_open)
          Positioned.fill(
            child: AppTapTarget(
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
                IgnorePointer(
                  ignoring: !_open,
                  child: _MenuItem(
                    icon: icon,
                    label: label,
                    onPressed: onPressed,
                    motion: _settled ? null : _items[items.length - 1 - index],
                  ),
                ),
                PixelSnapped(
                  child: SizedBox(
                    height: index < items.length - 1
                        ? AppSpacingTokens.xs
                        : AppSpacingTokens.sm,
                  ),
                ),
              ],
              PixelSnapped(
                child: _ToggleButton(
                  open: _open,
                  morph: _morph,
                  onPressed: _toggle,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// How one item of the menu comes in and goes, as in Compose's
/// `FloatingActionButtonMenu`: its width on a spatial spring, so it goes a
/// little beyond its size, its opacity on an effects spring.
class _ItemMotion {
  _ItemMotion(TickerProvider vsync)
    : width = AnimationController.unbounded(vsync: vsync),
      opacity = AnimationController.unbounded(vsync: vsync);

  final AnimationController width;
  final AnimationController opacity;

  /// Whether the item is in or coming in.
  bool shown = false;

  bool get isAnimating => width.isAnimating || opacity.isAnimating;

  void moveTo({
    required bool shown,
    required bool still,
    required VoidCallback onRest,
  }) {
    if (shown == this.shown) return;
    this.shown = shown;
    final target = shown ? 1.0 : 0.0;
    width
        .springTo(target, AppMotionTokens.fastSpatial, still: still)
        .whenCompleteOrCancel(onRest);
    opacity
        .springTo(target, AppMotionTokens.fastEffects, still: still)
        .whenCompleteOrCancel(onRest);
  }

  /// Out at once.
  void reset() {
    shown = false;
    width.value = 0;
    opacity.value = 0;
  }

  void dispose() {
    width.dispose();
    opacity.dispose();
  }
}

/// The FAB that opens and closes the menu. Closed it is the theme's plain
/// Material 3 FAB; opening morphs it into a round, primary close button.
class _ToggleButton extends StatelessWidget {
  const _ToggleButton({
    required this.open,
    required this.morph,
    required this.onPressed,
  });

  final bool open;
  final Animation<double> morph;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: morph,
      builder: (context, _) {
        // The spring goes beyond 0 and 1: the icon's size may, colours and
        // the corners of a circle cannot.
        final t = morph.value;
        final within = t.clamp(0.0, 1.0);
        return AppFab(
          key: const Key('add-document-fab'),
          icon: t < 0.5 ? Icons.add : Icons.close,
          iconSize: lerpDouble(
            AppSizeTokens.icon,
            AppSizeTokens.fabMenuCloseIcon,
            t,
          ),
          heroTag: null,
          backgroundColor: Color.lerp(
            colors.primaryContainer,
            colors.primary,
            within,
          ),
          foregroundColor: Color.lerp(
            colors.onPrimaryContainer,
            colors.onPrimary,
            within,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              lerpDouble(AppShapeTokens.large, AppSizeTokens.fab / 2, within)!,
            ),
          ),
          tooltip: open ? l10n.addDocumentClose : l10n.addDocumentOpen,
          onPressed: onPressed,
        );
      },
    );
  }
}

/// One item of the open menu: a Material 3 FAB menu item, icon and label
/// in one flat pill that grows out from the button's edge.
///
/// While it is in [motion] the item fades and grows in or out; once the menu
/// is open (no [motion]) it is drawn plainly, without the opacity layer
/// and clip of the entrance, whose offscreen rendering blurred the label.
class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.motion,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final _ItemMotion? motion;

  @override
  Widget build(BuildContext context) {
    // Snapped on its own, so its left edge, and the label after it, lands
    // on a whole physical pixel although the label's width does not.
    final item = PixelSnapped(
      child: AppFab.menuItem(icon: icon, label: label, onPressed: onPressed),
    );
    final motion = this.motion;
    if (motion == null) return item;
    // The pill is drawn behind the item as well: it is what shows where the
    // width goes beyond the item's own.
    return AnimatedBuilder(
      animation: Listenable.merge([motion.width, motion.opacity]),
      builder: (context, child) => Opacity(
        opacity: motion.opacity.value.clamp(0.0, 1.0),
        child: ClipPath(
          clipper: const ShapeBorderClipper(shape: StadiumBorder()),
          child: ColoredBox(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Align(
              alignment: Alignment.centerRight,
              widthFactor: math.max(0, motion.width.value),
              heightFactor: 1,
              child: child,
            ),
          ),
        ),
      ),
      child: item,
    );
  }
}
