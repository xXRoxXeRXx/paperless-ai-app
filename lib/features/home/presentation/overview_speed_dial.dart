import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../scan/presentation/scan_capture.dart';
import '../../upload/presentation/upload_entry.dart';

/// The Overview's floating button for adding Documents: tapping it opens
/// "Scan paper" and "Upload" over a dimmed backdrop. Shows nothing unless
/// the [Capabilities] allow uploading, which a scan needs too.
class OverviewSpeedDial extends ConsumerWidget {
  const OverviewSpeedDial({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final upload = ref.watch(capabilitiesProvider).value?.upload;
    if (upload == null || !upload.isAvailable) return const SizedBox.shrink();
    return const _SpeedDial();
  }
}

class _SpeedDial extends ConsumerStatefulWidget {
  const _SpeedDial();

  @override
  ConsumerState<_SpeedDial> createState() => _SpeedDialState();
}

class _SpeedDialState extends ConsumerState<_SpeedDial> {
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    // The backdrop lies over the whole app: it goes with any navigation,
    // also one the user did not start here, such as a share.
    _router = ref.read(routerProvider)..routerDelegate.addListener(_close);
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_close);
    super.dispose();
  }

  void _open() => setState(_portal.show);

  void _close() {
    if (mounted && _portal.isShowing) setState(_portal.hide);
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
    final open = _portal.isShowing;
    // Over the whole app, so the backdrop dims the navigation bar too. The
    // open button sits in that overlay, above the backdrop, where the
    // closed one was.
    return OverlayPortal(
      overlayLocation: OverlayChildLocation.rootOverlay,
      controller: _portal,
      overlayChildBuilder: _buildOpen,
      child: CompositedTransformTarget(
        link: _link,
        child: open
            ? const SizedBox.square(dimension: AppSizeTokens.fab)
            : _MainButton(open: false, onPressed: _open),
      ),
    );
  }

  Widget _buildOpen(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotionTokens.short,
      builder: (context, t, child) => Opacity(opacity: t, child: child),
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              key: const Key('overview-speed-dial-backdrop'),
              behavior: HitTestBehavior.opaque,
              onTap: _close,
              child: ColoredBox(
                color: Theme.of(context).colorScheme.scrim
                    .withValues(alpha: AppElevationTokens.scrimOpacity),
              ),
            ),
          ),
          CompositedTransformFollower(
            link: _link,
            targetAnchor: Alignment.bottomRight,
            followerAnchor: Alignment.bottomRight,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _Action(
                  icon: Icons.document_scanner_outlined,
                  label: l10n.homeScan,
                  onPressed: _scan,
                ),
                const SizedBox(height: AppSpacingTokens.md),
                _Action(
                  icon: Icons.upload_file_outlined,
                  label: l10n.homeUpload,
                  onPressed: _upload,
                ),
                const SizedBox(height: AppSpacingTokens.lg),
                _MainButton(open: true, onPressed: _close),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The large accent button: a plus while closed, a cross while open.
class _MainButton extends StatelessWidget {
  const _MainButton({required this.open, required this.onPressed});

  final bool open;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ink = context.ink;
    return FloatingActionButton(
      key: const Key('overview-speed-dial'),
      heroTag: null,
      backgroundColor: ink.accent,
      foregroundColor: ink.onAccent,
      tooltip: open ? l10n.homeSpeedDialClose : l10n.homeSpeedDialOpen,
      onPressed: onPressed,
      child: Icon(open ? Icons.close : Icons.add),
    );
  }
}

/// One action of the open Speed-Dial: its label beside a small button,
/// both tappable.
class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = context.ink;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      // Centres the small button above the large one.
      padding: const EdgeInsets.only(
        right: (AppSizeTokens.fab - AppSizeTokens.fabSmall) / 2,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: ink.surface,
            shape: const StadiumBorder(),
            elevation: AppElevationTokens.raised,
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onPressed,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacingTokens.md,
                  vertical: AppSpacingTokens.xs,
                ),
                child: Text(
                  label,
                  style: textTheme.labelLarge?.copyWith(
                    color: ink.text,
                    fontWeight: AppTypeTokens.emphasis,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacingTokens.md),
          // The label says what it does; the button stays out of the
          // semantics tree so it is announced once.
          ExcludeSemantics(
            child: FloatingActionButton.small(
              heroTag: null,
              backgroundColor: ink.accentSoft,
              foregroundColor: ink.accentText,
              onPressed: onPressed,
              child: Icon(icon),
            ),
          ),
        ],
      ),
    );
  }
}
