import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:youtube_player/youtube_player.dart';

import '../domain/player_demo.dart';
import 'player_demo_session.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  final _scroll = ScrollController();
  final _seconds = TextEditingController();
  final _videoId = TextEditingController();
  late final PlayerDemoSession _session;
  late DemoPlayback _displayedPlayback;
  String? _secondsError;
  String? _videoIdError;

  @override
  void initState() {
    super.initState();
    _session = PlayerDemoSession()..addListener(_onSessionChange);
    _displayedPlayback = _session.playback;
  }

  void _onSessionChange() {
    if (_displayedPlayback != _session.playback) {
      _displayedPlayback = _session.playback;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
    setState(() {});
  }

  void _loadFromUser(VoidCallback load) {
    FocusScope.of(context).unfocus();
    load();
  }

  void _useSeconds({required bool load}) {
    final seconds = double.tryParse(
      _seconds.text.trim().replaceFirst(',', '.'),
    );
    if (seconds == null || !seconds.isFinite || (load && seconds < 0)) {
      setState(() {
        _secondsError = load
            ? 'Ingresa un segundo inicial mayor o igual a cero.'
            : 'Ingresa una posición válida en segundos.';
      });
      return;
    }
    setState(() => _secondsError = null);
    if (load) {
      _loadFromUser(() => _session.load(startSeconds: seconds));
    } else {
      _session.seek(seconds);
    }
  }

  void _loadManual() {
    final loaded = _session.loadManual(_videoId.text);
    if (loaded) FocusScope.of(context).unfocus();
    setState(
      () => _videoIdError = loaded ? null : 'Ingresa un ID de 11 caracteres.',
    );
  }

  @override
  void dispose() {
    _session.dispose();
    _scroll.dispose();
    _seconds.dispose();
    _videoId.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Prueba del reproductor')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            controller: _scroll,
            child: Column(
              children: [
                _buildPlayer(constraints),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: _buildControls(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlayer(BoxConstraints constraints) {
    const minimum = 200.0;
    const ratio = 16 / 9;
    final maxWidth = math.max(minimum, constraints.maxHeight) * ratio;
    final width = constraints.maxWidth.clamp(minimum, maxWidth);
    final height = math.max(minimum, width / ratio);

    final player = SizedBox(
      width: width,
      height: height,
      child: _session.hasHost
          ? YoutubePlayer(
              controller: _session.controller,
              aspectRatio: width / height,
            )
          : const ColoredBox(color: Colors.black),
    );
    if (constraints.maxWidth < minimum) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: player,
      );
    }
    return player;
  }

  Widget _buildControls() {
    final ready = _session.isReady;
    final state = switch (_session.state) {
      PlayerState.unStarted || PlayerState.unknown => 'Sin iniciar',
      PlayerState.ended => 'Finalizado',
      PlayerState.playing => 'Reproduciendo',
      PlayerState.paused => 'En pausa',
      PlayerState.buffering => 'Cargando datos',
      PlayerState.cued => 'Preparado',
    };
    final duration = _session.duration;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text('Vídeo actual: ${_session.title} (${_session.videoId})'),
        Text('Estado: $state'),
        Text('Posición: ${_formatSeconds(_session.position)}'),
        Text(
          'Duración: ${duration == Duration.zero ? '—' : _formatSeconds(duration)}',
        ),
        if (_session.error case final error?)
          Semantics(liveRegion: true, child: Text(error)),
        if (_session.autoplayBlocked)
          const Text('Reproducción automática bloqueada. Pulsa Reproducir.'),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilledButton(
              onPressed: ready ? () => _loadFromUser(_session.load) : null,
              child: const Text('Cargar'),
            ),
            OutlinedButton(
              onPressed: ready ? _session.play : null,
              child: const Text('Reproducir'),
            ),
            OutlinedButton(
              onPressed: ready ? _session.pause : null,
              child: const Text('Pausar'),
            ),
            OutlinedButton(
              onPressed: ready ? () => _session.seekBy(-10) : null,
              child: const Text('-10 s'),
            ),
            OutlinedButton(
              onPressed: ready ? () => _session.seekBy(10) : null,
              child: const Text('+10 s'),
            ),
            OutlinedButton(
              onPressed: ready && _session.hasNext
                  ? () => _loadFromUser(_session.next)
                  : null,
              child: const Text('Siguiente'),
            ),
          ],
        ),
        TextField(
          controller: _seconds,
          decoration: InputDecoration(
            labelText: 'Segundos',
            errorText: _secondsError,
          ),
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            OutlinedButton(
              onPressed: ready ? () => _useSeconds(load: false) : null,
              child: const Text('Ir a posición'),
            ),
            OutlinedButton(
              onPressed: ready ? () => _useSeconds(load: true) : null,
              child: const Text('Cargar desde el segundo'),
            ),
          ],
        ),
        TextField(
          controller: _videoId,
          decoration: InputDecoration(
            labelText: 'ID de vídeo',
            errorText: _videoIdError,
          ),
          autocorrect: false,
        ),
        OutlinedButton(
          onPressed: ready ? _loadManual : null,
          child: const Text('Cargar ID'),
        ),
      ],
    );
  }

  String _formatSeconds(Duration duration) {
    final seconds = duration.inMilliseconds / Duration.millisecondsPerSecond;
    return '${seconds.toStringAsFixed(1).replaceFirst('.', ',')} s';
  }
}
