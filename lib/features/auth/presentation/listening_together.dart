import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/jam_theme.dart';

class SyncArtwork extends StatelessWidget {
  const SyncArtwork({super.key, required this.sync, required this.size});

  final Animation<double> sync;
  final double size;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      borderRadius: BorderRadius.all(Radius.circular(JamRadius.artwork)),
      boxShadow: [
        BoxShadow(
          color: Color(0x66000000),
          blurRadius: 32,
          offset: Offset(0, 16),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(JamRadius.artwork),
      child: CustomPaint(
        size: Size.square(size),
        painter: _ArtworkPainter(sync, MediaQuery.devicePixelRatioOf(context)),
      ),
    ),
  );
}

class _ArtworkPainter extends CustomPainter {
  _ArtworkPainter(this.sync, this.pixelRatio) : super(repaint: sync);

  static const _shifts = [-0.24, 0.3, -0.34, 0.2];

  final Animation<double> sync;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width;
    final center = size.center(Offset.zero);
    final radius = side * 0.4;
    final band = radius * 2 / _shifts.length;
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = side * 0.006
      ..color = JamColors.brand;
    final originY = canvas.getTransform()[13];
    double snap(double y) =>
        ((y + originY) * pixelRatio).round() / pixelRatio - originY;
    canvas.drawColor(JamColors.brand, BlendMode.src);
    for (final (index, shift) in _shifts.indexed) {
      final top = snap(center.dy - radius + band * index);
      final bottom = snap(center.dy - radius + band * (index + 1));
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(0, top, side, bottom), doAntiAlias: false)
        ..translate(side * shift * (1 - sync.value), 0)
        ..drawCircle(
          center,
          radius,
          Paint()..color = JamColors.listeners[index],
        );
      for (final ring in const [0.88, 0.76, 0.64, 0.52]) {
        canvas.drawCircle(center, radius * ring, groove);
      }
      canvas
        ..drawCircle(center, radius * 0.36, Paint()..color = JamColors.ground)
        ..drawCircle(center, radius * 0.07, Paint()..color = JamColors.text)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ArtworkPainter oldDelegate) =>
      oldDelegate.sync != sync || oldDelegate.pixelRatio != pixelRatio;
}

class SharedProgress extends StatelessWidget {
  const SharedProgress({super.key, required this.sync});

  static const _initials = ['A', 'L', 'S', 'M'];
  static const _starts = [0.1, 0.62, 0.27, 0.86];
  static const _playhead = 0.42;
  static const _avatar = 32.0;
  static const _spacing = 26.0;
  static const _height = 64.0;

  final Animation<double> sync;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium;
    return Column(
      children: [
        SizedBox(
          height: _height,
          child: LayoutBuilder(
            builder: (context, constraints) => AnimatedBuilder(
              animation: sync,
              builder: (context, _) {
                final width = constraints.maxWidth;
                final points = [
                  for (final start in _starts)
                    lerpDouble(start, _playhead, sync.value)! * width,
                ];
                final heads = [
                  for (final (index, point) in points.indexed)
                    point +
                        (index - (_starts.length - 1) / 2) *
                            _spacing *
                            sync.value,
                ];
                return CustomPaint(
                  painter: _ProgressPainter(points, heads, _playhead * width),
                  child: Stack(
                    children: [
                      for (final (index, head) in heads.indexed)
                        Positioned(
                          left: head - _avatar / 2,
                          child: _Listener(
                            initial: _initials[index],
                            color: JamColors.listeners[index],
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: JamSpace.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('1:24', style: style),
            Text('3:20', style: style),
          ],
        ),
      ],
    );
  }
}

class _Listener extends StatelessWidget {
  const _Listener({required this.initial, required this.color});

  final String initial;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: SharedProgress._avatar,
    height: SharedProgress._avatar,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      border: Border.all(color: JamColors.ground, width: 2),
    ),
    child: Text(
      initial,
      textScaler: TextScaler.noScaling,
      style: Theme.of(context).textTheme.labelLarge!
          .copyWith(color: JamColors.ground, fontWeight: FontWeight.w700),
    ),
  );
}

class _ProgressPainter extends CustomPainter {
  const _ProgressPainter(this.points, this.heads, this.playhead);

  final List<double> points;
  final List<double> heads;
  final double playhead;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height - 3;
    final line = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(
        Offset(2, y),
        Offset(size.width - 2, y),
        line..color = JamColors.track,
      )
      ..drawLine(
        Offset(2, y),
        Offset(playhead, y),
        line..color = JamColors.text,
      );
    for (final (index, point) in points.indexed) {
      canvas.drawLine(
        Offset(heads[index], SharedProgress._avatar),
        Offset(point, y),
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = JamColors.listeners[index],
      );
    }
  }

  @override
  bool shouldRepaint(_ProgressPainter oldDelegate) => true;
}
