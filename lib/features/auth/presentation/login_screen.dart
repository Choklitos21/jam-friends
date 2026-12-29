import 'dart:math' as math;

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/jam_theme.dart';
import 'google_sign_in_button.dart';
import 'listening_together.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.onContinue,
    this.loading = false,
    this.errorMessage,
    this.onExit,
    this.googleLogo,
  });

  final VoidCallback? onContinue;
  final bool loading;
  final String? errorMessage;
  final VoidCallback? onExit;
  final Widget? googleLogo;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  late final _sync = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.2, 1, curve: Curves.easeInOutCubic),
  );
  static const _narrowContentHeight = 403.0;
  static const _wideMinHeight = 240.0;
  static const _wideHeaderWidth = 264.0;

  bool _submitted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (_controller.isDismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _sync.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _continue() {
    if (_submitted) return;
    _submitted = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _submitted = false)
      ..ensureVisualUpdate();
    widget.onContinue!();
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: JamTheme.data,
    child: AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [JamColors.ambient, JamColors.ground],
              stops: [0, 0.75],
            ),
          ),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                return size.width >= 600 &&
                        size.width > size.height &&
                        size.height >= _wideMinHeight
                    ? _wide(context, size)
                    : _narrow(context, size);
              },
            ),
          ),
        ),
      ),
    ),
  );

  Widget _narrow(BuildContext context, Size size) {
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final artwork = math.min(
      math.min(size.width, 480.0) - JamSpace.lg * 2,
      math.max(size.height - _narrowContentHeight * textScale, 144.0),
    );
    return _scroll(
      minHeight: size.height,
      children: [
        _header(context),
        Center(
          child: _illustration(SyncArtwork(sync: _sync, size: artwork)),
        ),
        _track(context),
        _actions(context),
      ],
    );
  }

  Widget _wide(BuildContext context, Size size) {
    final artwork = math.min(
      size.height - 48 - JamSpace.lg,
      math.min(size.width, 960.0) - 376,
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsets.only(left: JamSpace.lg),
              child: SizedBox(
                width: math.max(artwork, _wideHeaderWidth),
                child: Column(
                  children: [
                    _header(context),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) => Center(
                          child: _illustration(
                            SyncArtwork(
                              sync: _sync,
                              size: math.min(
                                artwork,
                                math.max(
                                  constraints.maxHeight - JamSpace.lg,
                                  0.0,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _scroll(
                minHeight: size.height,
                children: [_track(context), _actions(context)],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scroll({required double minHeight, required List<Widget> children}) =>
      SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight, maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                JamSpace.ms,
                0,
                JamSpace.ms,
                JamSpace.md,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
      );

  Widget _illustration(Widget child) =>
      ExcludeSemantics(child: IgnorePointer(child: child));

  Widget _header(BuildContext context) => Row(
    children: [
      SizedBox.square(
        dimension: 48,
        child: widget.onExit == null
            ? null
            : IconButton(
                onPressed: widget.onExit,
                tooltip: 'Volver al inicio',
                icon: const Icon(Icons.keyboard_arrow_down),
              ),
      ),
      Expanded(
        child: Text(
          'Music Jam',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      const SizedBox(width: 48),
    ],
  );

  Widget _track(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        JamSpace.ms,
        JamSpace.ms,
        JamSpace.ms,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'La misma canción, a la vez',
              style: theme.textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: JamSpace.xs),
          Text(
            'Tú y tus amigos, cada quien con su cuenta',
            style: theme.textTheme.bodyLarge!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: JamSpace.ms),
          Semantics(
            image: true,
            label: 'Ilustración de cuatro amigos en el mismo segundo de una canción',
            child: _illustration(SharedProgress(sync: _sync)),
          ),
        ],
      ),
    );
  }

  Widget _actions(BuildContext context) {
    final theme = Theme.of(context);
    final error = widget.loading ? null : widget.errorMessage;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        JamSpace.ms,
        JamSpace.ms,
        JamSpace.ms,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null) ...[
            Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  Icon(Icons.error_outline, color: theme.colorScheme.error),
                  const SizedBox(width: JamSpace.sm),
                  Expanded(
                    child: Text(
                      error,
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: JamSpace.sm),
          ],
          GoogleSignInButton(
            onPressed: widget.onContinue == null ? null : _continue,
            loading: widget.loading,
            logo: widget.googleLogo,
          ),
          const SizedBox(height: JamSpace.sm),
          Text(
            'Para escuchar necesitas Spotify Premium. Lo conectas después de entrar.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
