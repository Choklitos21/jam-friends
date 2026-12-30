import 'dart:math' as math;

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/jam_theme.dart';
import '../../auth/presentation/listening_together.dart';

const _accountMenuInset = 16.0;

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.onCreate,
    required this.onJoin,
    this.accountName,
    this.accountPhoto,
    this.accountEmail,
    this.onSignOut,
    this.onDev,
  });

  final VoidCallback onCreate;
  final VoidCallback onJoin;
  final String? accountName;
  final ImageProvider<Object>? accountPhoto;
  final String? accountEmail;
  final Future<void> Function()? onSignOut;
  final VoidCallback? onDev;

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
              stops: [0, 0.55],
            ),
          ),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, viewport) {
                final wide =
                    viewport.maxWidth >= 520 &&
                    viewport.maxWidth > viewport.maxHeight;
                final largeText =
                    MediaQuery.textScalerOf(context).scale(16) >= 28;
                final compact = viewport.maxHeight < 600 && largeText;
                final coverHeight = wide
                    ? (viewport.maxHeight * 0.65).clamp(110.0, 310.0)
                    : math
                          .min(
                            viewport.maxWidth - 40,
                            viewport.maxHeight *
                                (compact
                                    ? 0.12
                                    : largeText || viewport.maxHeight < 600
                                    ? 0.36
                                    : 0.43),
                          )
                          .clamp(64.0, 420.0);
                return SingleChildScrollView(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: viewport.maxHeight,
                        maxWidth: wide ? 920 : 520,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _header(
                              context,
                              compact: compact,
                              inlineGreeting: wide && compact,
                            ),
                            if (wide && compact)
                              _emptyJam(
                                context,
                                compact: true,
                                inlineCover: true,
                              )
                            else if (wide)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: _JamCover(height: coverHeight),
                                    ),
                                    const SizedBox(width: 24),
                                    Expanded(child: _emptyJam(context)),
                                  ],
                                ),
                              )
                            else ...[
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                child: _JamCover(height: coverHeight),
                              ),
                              _emptyJam(context, compact: compact),
                            ],
                            if (onDev != null)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: onDev,
                                  style: TextButton.styleFrom(
                                    foregroundColor: JamColors.textMuted,
                                    minimumSize: const Size(48, 48),
                                  ),
                                  icon: const Icon(Icons.code, size: 18),
                                  label: const Text('Pruebas de desarrollo'),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ),
  );

  Widget _header(
    BuildContext context, {
    required bool compact,
    required bool inlineGreeting,
  }) {
    final typography = Theme.of(context).textTheme;
    final name = accountName;
    final email = accountEmail;
    final first = name?.split(RegExp(r'\s+')).first;
    return Row(
      children: [
        Expanded(
          child: _accountHeading(
            inline: inlineGreeting,
            brand: Text('Music Jam', style: typography.titleMedium),
            greeting: Semantics(
              header: true,
              child: Text(
                first == null ? 'Hola' : 'Hola, $first',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: typography.headlineMedium!.copyWith(
                  fontSize: compact ? 20 : 28,
                  height: 1.12,
                ),
              ),
            ),
          ),
        ),
        if (onSignOut case final signOut?)
          PopupMenuButton<bool>(
            tooltip: 'Menú de cuenta',
            onSelected: (_) => _signOut(context, signOut),
            style: IconButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.all(4),
              shape: const CircleBorder(),
            ),
            constraints: const BoxConstraints(minWidth: 176, maxWidth: 296),
            itemBuilder: (context) => [
              if (name != null || email != null) ...[
                _AccountMenuHeader(name: name, email: email),
                const PopupMenuDivider(),
              ],
              const PopupMenuItem(
                height: 48,
                padding: EdgeInsets.symmetric(horizontal: _accountMenuInset),
                value: true,
                child: Text('Cerrar sesión'),
              ),
            ],
            icon: _AccountAvatar(name: name, photo: accountPhoto),
          ),
      ],
    );
  }

  Widget _accountHeading({
    required bool inline,
    required Widget brand,
    required Widget greeting,
  }) => inline
      ? Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [brand, greeting],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [brand, greeting],
        );

  Future<void> _signOut(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: JamColors.surface,
          content: Text(
            'No se pudo cerrar sesión. Inténtalo de nuevo.',
            style: TextStyle(color: JamColors.text),
          ),
        ),
      );
    }
  }

  Widget _emptyJam(
    BuildContext context, {
    bool compact = false,
    bool inlineCover = false,
  }) {
    final typography = Theme.of(context).textTheme;
    final actionText = typography.labelLarge!.copyWith(
      fontWeight: FontWeight.w700,
    );
    final title = Semantics(
      header: true,
      child: Text(
        'Sin JAM activa',
        style: compact
            ? typography.headlineMedium!.copyWith(fontSize: 22)
            : typography.headlineMedium,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (inlineCover)
          Row(
            children: [
              const SizedBox(width: 64, child: _JamCover(height: 48)),
              const SizedBox(width: 12),
              Expanded(child: title),
            ],
          )
        else
          title,
        const SizedBox(height: 6),
        Text(
          'Crea una JAM para escuchar en grupo o únete con un código.',
          style: typography.bodyLarge!.copyWith(color: JamColors.textMuted),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: onCreate,
          style: FilledButton.styleFrom(
            textStyle: actionText,
            backgroundColor: JamColors.listeners[1],
            foregroundColor: JamColors.ground,
            minimumSize: const Size(48, 52),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          ),
          child: _actionLabel(Icons.add, 'Crear JAM'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: onJoin,
          style: OutlinedButton.styleFrom(
            textStyle: actionText,
            foregroundColor: JamColors.text,
            side: const BorderSide(color: JamColors.textMuted),
            minimumSize: const Size(48, 52),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          ),
          child: _actionLabel(Icons.group_add_outlined, 'Unirse a JAM'),
        ),
      ],
    );
  }

  Widget _actionLabel(IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, applyTextScaling: true),
      const SizedBox(width: 12),
      Flexible(child: Text(label, textAlign: TextAlign.center)),
    ],
  );
}

class _AccountMenuHeader extends PopupMenuEntry<bool> {
  const _AccountMenuHeader({this.name, this.email});

  final String? name;
  final String? email;

  @override
  double get height => 48;

  @override
  bool represents(bool? value) => false;

  @override
  State<_AccountMenuHeader> createState() => _AccountMenuHeaderState();
}

class _AccountMenuHeaderState extends State<_AccountMenuHeader> {
  @override
  Widget build(BuildContext context) {
    final typography = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: _accountMenuInset,
        vertical: 8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.name case final name?)
            Text(name, style: typography.titleMedium),
          if (widget.email case final email?)
            Text(
              email,
              style: typography.bodyMedium!.copyWith(
                color: JamColors.textMuted,
              ),
            ),
        ],
      ),
    );
  }
}

class _AccountAvatar extends StatelessWidget {
  const _AccountAvatar({this.name, this.photo});

  final String? name;
  final ImageProvider<Object>? photo;

  @override
  Widget build(BuildContext context) {
    final words = name?.trim().split(RegExp(r'\s+')) ?? [];
    final initials = words.isEmpty || words.first.isEmpty
        ? null
        : (words.length == 1
                  ? words.first.characters.first
                  : words.first.characters.first + words.last.characters.first)
              .toUpperCase();
    final fallback = ColoredBox(
      color: JamColors.listeners[0],
      child: Center(
        child: initials == null
            ? const Icon(Icons.person_outline, color: JamColors.ground)
            : Text(
                initials,
                textScaler: TextScaler.noScaling,
                style: const TextStyle(
                  color: JamColors.ground,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
    final image = photo;
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: 40,
          child: image == null
              ? fallback
              : Image(
                  image: image,
                  fit: BoxFit.cover,
                  frameBuilder: (context, child, frame, synchronous) =>
                      synchronous || frame != null ? child : fallback,
                  errorBuilder: (context, error, stackTrace) => fallback,
                ),
        ),
      ),
    );
  }
}

class _JamCover extends StatelessWidget {
  const _JamCover({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(JamRadius.artwork),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const CustomPaint(painter: _CoverBands()),
            Align(
              alignment: const Alignment(0.50, 0),
              child: Transform.rotate(
                angle: -0.13,
                filterQuality: FilterQuality.medium,
                child: SyncArtwork(
                  sync: const AlwaysStoppedAnimation(0.72),
                  size: height * 0.84,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CoverBands extends CustomPainter {
  const _CoverBands();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(JamColors.surface, BlendMode.src);
    final paint = Paint()..strokeWidth = size.height * 0.11;
    for (final (index, color) in JamColors.listeners.indexed) {
      final y = size.height * (0.40 + index * 0.13);
      canvas.drawLine(
        Offset(0, y + size.height * 0.22),
        Offset(size.width, y - size.height * 0.35),
        paint..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_CoverBands oldDelegate) => false;
}
