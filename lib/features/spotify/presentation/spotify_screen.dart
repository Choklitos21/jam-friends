import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/widgets/decimal_seconds.dart';
import '../../../core/config/env.dart';
import '../data/spotify_web_search.dart';
import '../domain/spotify_demo.dart';
import 'spotify_demo_session.dart';

part 'spotify_screen.g.dart';

@riverpod
SpotifyDemoSession spotifySession(Ref ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  final session = SpotifyDemoSession(
    clientId: Env.spotifyClientId,
    search: SpotifyWebSearch(client),
    preferences: SharedPreferencesAsync(),
  );
  ref.onDispose(session.dispose);
  return session;
}

class SpotifyScreen extends ConsumerStatefulWidget {
  const SpotifyScreen({super.key});

  @override
  ConsumerState<SpotifyScreen> createState() => _SpotifyScreenState();
}

class _SpotifyScreenState extends ConsumerState<SpotifyScreen> {
  final _query = TextEditingController();
  final _seconds = TextEditingController();
  SpotifyDemoTrack? _trackA;
  SpotifyDemoTrack? _trackB;
  String? _seekError;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref.read(spotifySessionProvider).connect(onlyIfAuthorized: true),
      );
    });
    _lifecycle = AppLifecycleListener(
      onResume: () {
        final session = ref.read(spotifySessionProvider);
        if (session.periodicPolling) unawaited(session.queryPosition());
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _query.dispose();
    _seconds.dispose();
    super.dispose();
  }

  void _seek(SpotifyDemoSession session) {
    final seconds = parseDecimalSeconds(_seconds.text);
    final millis = seconds == null ? null : seconds * 1000;
    if (millis == null || !millis.isFinite) {
      setState(() => _seekError = 'Ingresa una posición válida en segundos.');
      return;
    }
    setState(() => _seekError = null);
    FocusScope.of(context).unfocus();
    unawaited(session.seek(millis.round()));
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(spotifySessionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Prueba de Spotify')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: session,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: session.configured
                ? [
                    _connection(session),
                    const SizedBox(height: 24),
                    _transport(session),
                    const SizedBox(height: 24),
                    _measurements(session),
                    const SizedBox(height: 24),
                    _search(session),
                  ]
                : const [
                    Text('Configura SPOTIFY_CLIENT_ID para probar Spotify.'),
                  ],
          ),
        ),
      ),
    );
  }

  Widget _connection(SpotifyDemoSession session) {
    final status = switch (session.connection) {
      SpotifyConnection.disconnected => 'Sin conectar',
      SpotifyConnection.connecting => 'Conectando',
      SpotifyConnection.connected => 'Conectado',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(status, style: Theme.of(context).textTheme.titleLarge),
        if (session.remoteError case final String error)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(
              onPressed:
                  !session.sending &&
                      session.connection == SpotifyConnection.disconnected
                  ? session.connect
                  : null,
              child: const Text('Conectar'),
            ),
            OutlinedButton(
              onPressed:
                  !session.sending &&
                      session.connection == SpotifyConnection.connected
                  ? session.disconnect
                  : null,
              child: const Text('Desconectar'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _transport(SpotifyDemoSession session) {
    final trackA = _trackA;
    final trackB = _trackB;
    final state = session.sample?.state;
    final track = state?.track;
    final link = spotifyContentLink(track?.uri);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Reproducción', style: Theme.of(context).textTheme.titleLarge),
        Text('A: ${trackA?.title ?? 'Sin asignar'}'),
        if (trackA != null) SelectableText(trackA.link.toString()),
        Text('B: ${trackB?.title ?? 'Sin asignar'}'),
        if (trackB != null) SelectableText(trackB.link.toString()),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(
              onPressed: session.canPlay && trackA != null
                  ? () => session.play(trackA, 'A')
                  : null,
              child: const Text('Reproducir A'),
            ),
            FilledButton(
              onPressed: session.canPlay && trackB != null
                  ? () => session.play(trackB, 'B')
                  : null,
              child: const Text('Reproducir B'),
            ),
            OutlinedButton(
              onPressed:
                  session.canControl &&
                      track != null &&
                      state?.isPaused == false
                  ? session.pause
                  : null,
              child: const Text('Pausar'),
            ),
            OutlinedButton(
              onPressed:
                  session.canControl && track != null && state?.isPaused == true
                  ? session.resume
                  : null,
              child: const Text('Reanudar'),
            ),
          ],
        ),
        if (track != null) ...[
          if (session.artwork case final artwork?)
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.memory(artwork, width: 80, fit: BoxFit.contain),
            ),
          Text(
            '${state!.isPaused ? 'En pausa' : 'En reproducción'} · '
            '${track.name} · ${track.artist.name}',
          ),
          const Text('Contenido de Spotify'),
          if (link != null) SelectableText(link.toString()),
        ],
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: session.canSeek
                  ? () => session.seekRelative(-10000)
                  : null,
              child: const Text('−10 s'),
            ),
            OutlinedButton(
              onPressed: session.canSeek
                  ? () => session.seekRelative(10000)
                  : null,
              child: const Text('+10 s'),
            ),
          ],
        ),
        TextField(
          controller: _seconds,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Posición en segundos',
            errorText: _seekError,
          ),
          onSubmitted: session.canSeek ? (_) => _seek(session) : null,
        ),
        OutlinedButton(
          onPressed: session.canSeek ? () => _seek(session) : null,
          child: const Text('Ir a posición'),
        ),
      ],
    );
  }

  Widget _measurements(SpotifyDemoSession session) {
    final sample = session.sample;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Mediciones', style: Theme.of(context).textTheme.titleLarge),
        Text('Posición informada: ${sample?.state.playbackPosition ?? '—'} ms'),
        if (sample?.state.isPaused == false)
          _EstimatedPosition(session: session)
        else
          Text('Posición estimada: ${session.estimatedPosition ?? '—'} ms'),
        Text('Duración: ${sample?.durationMs ?? '—'} ms'),
        if (session.awaitingState case final command?)
          Text('$command: esperando confirmación.'),
        for (final measurement in session.measurements) Text(measurement.text),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: session.canQueryPosition
                  ? session.queryPosition
                  : null,
              child: const Text('Consultar posición'),
            ),
            OutlinedButton(
              onPressed: session.measurementLog.isEmpty
                  ? null
                  : () async {
                      await Clipboard.setData(
                        ClipboardData(text: session.measurementLog),
                      );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Registro copiado.')),
                        );
                      }
                    },
              child: const Text('Copiar registro'),
            ),
          ],
        ),
        SwitchListTile(
          title: const Text('Consultar cada 3 s'),
          value: session.periodicPolling,
          onChanged: session.connection == SpotifyConnection.connected
              ? session.setPeriodicPolling
              : null,
        ),
        if (session.medianPositionDelta case final median?)
          Text(
            'Diferencia de posición (últimas 20): n=${session.positionCount} · '
            'mediana ${median.toStringAsFixed(1)} ms · '
            'máximo absoluto ${session.maxAbsolutePositionDelta} ms',
          ),
        ...session.positionReads.map(Text.new),
        const Text(
          'El fin se infiere cuando Spotify se detiene, repite o cambia de canción cerca de la duración.',
        ),
        ...session.transitions.map(Text.new),
      ],
    );
  }

  Widget _search(SpotifyDemoSession session) {
    final ready = !session.searching && !session.searchCoolingDown;
    void search() {
      FocusScope.of(context).unfocus();
      unawaited(session.search(_query.text));
    }

    final results = session.results;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Buscar en Spotify',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        TextField(
          controller: _query,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(labelText: 'Canción o artista'),
          onSubmitted: ready ? (_) => search() : null,
        ),
        FilledButton(
          onPressed: ready ? search : null,
          child: Text(session.searching ? 'Buscando…' : 'Buscar'),
        ),
        if (session.tokenRequest case final request?) Text(request),
        if (session.searchError case final String error)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (results != null && results.isEmpty) const Text('Sin resultados.'),
        if (results != null)
          for (final track in results)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (track.artwork case final artwork?)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Image.network(
                          artwork.toString(),
                          width: 64,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stack) =>
                              const SizedBox.shrink(),
                        ),
                      ),
                    Text(
                      track.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text('${track.artist} · ${track.durationMs} ms'),
                    SelectableText(track.uri),
                    Text(
                      track.isrc == null
                          ? 'ISRC no informado'
                          : 'ISRC: ${track.isrc}',
                    ),
                    const Text('Contenido de Spotify'),
                    SelectableText(track.link.toString()),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: () => setState(() => _trackA = track),
                          child: const Text('Asignar a A'),
                        ),
                        TextButton(
                          onPressed: () => setState(() => _trackB = track),
                          child: const Text('Asignar a B'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _EstimatedPosition extends StatefulWidget {
  const _EstimatedPosition({required this.session});

  final SpotifyDemoSession session;

  @override
  State<_EstimatedPosition> createState() => _EstimatedPositionState();
}

class _EstimatedPositionState extends State<_EstimatedPosition> {
  late final _ticks = Stream.periodic(const Duration(milliseconds: 250));

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return StreamBuilder(
      stream: _ticks,
      builder: (context, _) =>
          Text('Posición estimada: ${session.estimatedPosition ?? '—'} ms'),
    );
  }
}
