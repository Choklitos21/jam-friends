import 'package:material_ui/material_ui.dart';

import '../../../core/theme/jam_theme.dart';

class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({
    super.key,
    required this.onPressed,
    this.loading = false,
  });

  final VoidCallback? onPressed;
  final bool loading;

  static const _fill = Color(0xFFFFFFFF);
  static const _stroke = Color(0xFF747775);
  static const _label = Color(0xFF1F1F1F);
  static const _logoSize = 20.0;

  @override
  Widget build(BuildContext context) {
    final available = onPressed != null || loading;
    return FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: _fill,
        foregroundColor: _label,
        disabledBackgroundColor: available ? _fill : JamColors.surface,
        disabledForegroundColor: available ? _label : JamColors.textMuted,
        side: BorderSide(color: available ? _stroke : JamColors.track),
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        textStyle: Theme.of(context).textTheme.labelLarge,
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: _logoSize,
            child: loading
                ? const RepaintBoundary(
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _label,
                    ),
                  )
                : available
                ? Image.asset(
                    'assets/images/google_g.png',
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                    excludeFromSemantics: true,
                  )
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              liveRegion: loading,
              child: Text(
                loading
                    ? 'Entrando con Google…'
                    : available
                    ? 'Continuar con Google'
                    : 'Acceso con Google aún no disponible',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const SizedBox(width: _logoSize + 10),
        ],
      ),
    );
  }
}
