import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spotify_sdk/spotify_sdk.dart';

import '../domain/spotify_demo.dart';

enum SpotifyConnection { disconnected, connecting, connected }

class SpotifyMeasurement {
  const SpotifyMeasurement(
    this.command, {
    this.latencyMs,
    this.seekDeltaMs,
    this.verifiable = true,
  });

  final String command;
  final int? latencyMs;
  final int? seekDeltaMs;
  final bool verifiable;

  String get text =>
      '$command: '
      '${!verifiable
          ? 'no verificable'
          : latencyMs == null
          ? 'sin confirmar'
          : '$latencyMs ms'}'
      '${seekDeltaMs == null ? '' : ' · diferencia: $seekDeltaMs ms'}';
}

class SpotifyDemoSession extends ChangeNotifier {
  SpotifyDemoSession({
    required this.clientId,
    required this._search,
    required this._preferences,
    SpotifySdkPlatform? platform,
    Duration Function()? now,
  }) : _platform = platform ?? SpotifySdkPlatform.instance,
       _now = now ?? (() => _clock.elapsed);

  static final _clock = Stopwatch()..start();
  static const redirect = 'ytjam-spotify://callback';
  static const _remoteScope = 'app-remote-control';
  static const _authorizedKey = 'spotify_app_remote_authorized';
  static const _connectTimeout = Duration(seconds: 15);
  static final _remoteOwner = Expando<SpotifyDemoSession>();
  static const _observationWindow = Duration(seconds: 5);
  static const _tokenLifetime = Duration(hours: 1);

  final String clientId;
  final SpotifySearch _search;
  final SharedPreferencesAsync _preferences;
  final SpotifySdkPlatform _platform;
  final Duration Function() _now;
  StreamSubscription<ConnectionStatus>? _connectionSub;
  StreamSubscription<PlayerState>? _playerSub;
  StreamSubscription<Capabilities>? _capabilitiesSub;
  bool _disposed = false;
  bool _sending = false;
  bool _searching = false;
  bool _mustAuthorize = false;
  bool? _canPlayOnDemand;
  int _authVersion = 0;
  String? _accessToken;
  Future<String>? _tokenInFlight;
  Future<void>? _lateCleanup;
  int _cleanupGeneration = 0;
  Duration _tokenExpiry = Duration.zero;
  Duration _retryAt = Duration.zero;
  Timer? _retryTimer;
  Timer? _measurementTimer;
  ({
    String name,
    Duration sentAt,
    Duration confirmationWindow,
    int? seekMs,
    bool? connected,
    bool Function(PlayerState)? matches,
  })?
  _pending;
  Timer? _pollTimer;
  bool _polling = false;
  int _playbackVersion = 0;
  final _positionSamples = <int>[];
  final _positionReads = <String>[];
  final _log = <String>[];
  Duration? _requestedPlay;
  ({int target, Duration sentAt})? _lastSeek;
  Duration? _requestedPause;
  final _measurements = <SpotifyMeasurement>[];
  SpotifyConnection _connection = SpotifyConnection.disconnected;
  SpotifySample? _sample;
  SpotifySample? _sampleBeforeShortSeek;
  Uint8List? _artwork;
  String? _imageId;
  final _transitions = <String>[];
  String? _tokenRequest;
  String? _remoteError;
  String? _searchError;
  List<SpotifyDemoTrack>? _results;

  bool get configured => clientId.trim().isNotEmpty;
  bool get sending => _sending || _lateCleanup != null;
  bool get searching => _searching;
  bool get searchCoolingDown => _now() < _retryAt;
  SpotifyConnection get connection => _connection;
  SpotifySample? get sample => _sample;
  int? get estimatedPosition => _sample?.estimatedPosition(_now());
  Uint8List? get artwork => _artwork;
  List<String> get transitions =>
      List.unmodifiable(_transitions.reversed.take(8));
  List<String> get positionReads =>
      List.unmodifiable(_positionReads.reversed.take(8));
  String get measurementLog => _log.join('\n');
  String? get tokenRequest => _tokenRequest;
  bool get periodicPolling => _pollTimer != null;
  bool get canQueryPosition =>
      _connection == SpotifyConnection.connected && !_polling;
  int get positionCount => _positionSamples.length;
  double? get medianPositionDelta {
    if (_positionSamples.isEmpty) return null;
    final sorted = [..._positionSamples]..sort();
    return (sorted[(sorted.length - 1) ~/ 2] + sorted[sorted.length ~/ 2]) / 2;
  }

  int? get maxAbsolutePositionDelta => _positionSamples.isEmpty
      ? null
      : _positionSamples
            .map((delta) => delta.abs())
            .reduce((a, b) => a > b ? a : b);
  String? get remoteError => _remoteError;
  String? get searchError => _searchError;
  List<SpotifyDemoTrack>? get results => _results;
  List<SpotifyMeasurement> get measurements => List.unmodifiable(_measurements);
  String? get awaitingState => _pending?.name;

  bool get canControl =>
      _connection == SpotifyConnection.connected &&
      !_sending &&
      _pending == null;
  bool get canPlay => canControl && _canPlayOnDemand != false;
  bool get canSeek =>
      canControl &&
      _sample != null &&
      (_canPlayOnDemand == false ||
          _sample!.state.playbackRestrictions.canSeek);

  Future<void> connect({bool onlyIfAuthorized = false}) async {
    if (_disposed ||
        !configured ||
        sending ||
        _connection != SpotifyConnection.disconnected) {
      return;
    }
    _connection = SpotifyConnection.connecting;
    _remoteError = null;
    _notify();
    try {
      final authorized = await _readAuthorization();
      if (_disposed || (onlyIfAuthorized && !authorized)) return;
      if (!await _platform.isSpotifyInstalled()) {
        throw const SpotifyNotInstalledException('');
      }
      if (!authorized && await _getToken(_authVersion) == null) return;
      if (_disposed) return;
      _remoteOwner[_platform] = this;
      _connectionSub ??= _platform.subscribeConnectionStatus().listen(
        _onConnection,
        onError: _onRemoteError,
      );
      await _run(
        'Conectar',
        () async {
          final generation = await _connectRemote(authorized: authorized);
          if (generation == null) {
            if (_disposed) return;
            throw const SpotifyConnectionException('', code: 'errorConnection');
          }
          if (_disposed ||
              _remoteOwner[_platform] != this ||
              generation != _cleanupGeneration ||
              _lateCleanup != null) {
            await (_remoteOwner[_platform] ?? this)._discardLateConnection();
            if (_disposed) return;
            throw const SpotifyConnectionException(
              '',
              code: 'AppRemoteLateConnection',
            );
          }
          _connection = SpotifyConnection.connected;
          _completeMeasurement(
            connectionEvent: ConnectionStatus(
              null,
              null,
              null,
              connected: true,
            ),
          );
          _playerSub ??= _platform.subscribePlayerState().listen(
            _onPlayback,
            onError: _onRemoteError,
          );
          _capabilitiesSub ??= _platform.subscribeCapabilities().listen((
            capabilities,
          ) {
            _canPlayOnDemand = capabilities.canPlayOnDemand;
            if (!_canPlayOnDemand!) {
              _onRemoteError(const SpotifyPremiumRequiredException(''));
            } else {
              _notify();
            }
          }, onError: _onRemoteError);
          if (!authorized) await _writeAuthorization(true);
        },
        connected: true,
        confirmationWindow: _connectTimeout,
      );
    } on Exception catch (error) {
      if (!_disposed) _onRemoteError(error);
    } finally {
      if (_connection == SpotifyConnection.connecting) {
        _connection = SpotifyConnection.disconnected;
        _notify();
      }
    }
  }

  Future<bool> _readAuthorization() async {
    if (_mustAuthorize) return false;
    try {
      return await _preferences.getBool(_authorizedKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _writeAuthorization(bool authorized) async {
    _mustAuthorize = !authorized;
    try {
      await _preferences.setBool(_authorizedKey, authorized);
    } catch (_) {
      return;
    }
  }

  Future<int?> _connectRemote({required bool authorized}) async {
    var expired = false;
    try {
      final connection = _platform
          .connectToSpotifyRemote(clientId: clientId, redirectUrl: redirect)
          .then((connected) async {
            if (!connected) return null;
            if (expired || _disposed || _remoteOwner[_platform] != this) {
              await (_remoteOwner[_platform] ?? this)._discardLateConnection();
              return null;
            }
            if (_lateCleanup case final cleanup?) {
              await cleanup;
              await _discardLateConnection();
              throw const SpotifyConnectionException(
                '',
                code: 'AppRemoteLateConnection',
              );
            }
            return _cleanupGeneration;
          });
      return await connection.timeout(
        _connectTimeout,
        onTimeout: () {
          expired = true;
          throw const SpotifyConnectionException('', code: 'AppRemoteTimeout');
        },
      );
    } on Exception catch (error) {
      final code = error is SpotifyException ? error.code?.toLowerCase() : null;
      if (error is TimeoutException ||
          code == 'timeout' ||
          code == 'appremotetimeout' ||
          code == 'usernotauthorizedexception' ||
          code == 'authenticationfailedexception') {
        _accessToken = null;
        _tokenExpiry = Duration.zero;
        if (authorized && !_disposed && _remoteOwner[_platform] == this) {
          await _writeAuthorization(false);
          throw const SpotifyAuthenticationException(
            '',
            code: 'AppRemoteAuthorizationRequired',
          );
        }
      }
      rethrow;
    }
  }

  Future<void> _discardLateConnection() async {
    _cleanupGeneration++;
    if (_lateCleanup case final cleanup?) await cleanup;
    if (_connection == SpotifyConnection.connected) {
      _clearPlayback();
      _onRemoteError(
        const SpotifyConnectionException('', code: 'AppRemoteLateConnection'),
      );
    } else if (!_disposed) {
      _record(
        'Se descartó una conexión tardía y se solicitó cerrar App Remote.',
      );
    }
    final cleanup = _lateCleanup = _disconnectNative();
    _notify();
    await cleanup;
    if (_lateCleanup == cleanup) _lateCleanup = null;
    _notify();
  }

  Future<void> disconnect() async {
    if (_disposed || _sending || _connection != SpotifyConnection.connected) {
      return;
    }
    _cancelSearch();
    await _run('Desconectar', () async {
      try {
        if (!await _platform.disconnect()) {
          throw const SpotifyConnectionException('', code: 'errorConnection');
        }
      } finally {
        if (!_disposed) _clearPlayback();
      }
    }, connected: false);
  }

  Future<void> play(SpotifyDemoTrack track, String slot) async {
    if (!canPlay) return;
    _requestedPlay = _now();
    final replay = _matchesTrack(_sample?.state, track.uri);
    await _run(
      'Reproducir $slot',
      () => _platform.play(spotifyUri: track.uri),
      matches: (state) =>
          _matchesTrack(state, track.uri) &&
          !state.isPaused &&
          (!replay || state.playbackPosition <= 1000),
    );
  }

  Future<void> pause() async {
    if (!canControl) return;
    _requestedPause = _now();
    await _run('Pausar', _platform.pause, matches: (state) => state.isPaused);
  }

  Future<void> resume() async {
    if (canControl) {
      await _run(
        'Reanudar',
        _platform.resume,
        matches: (state) => !state.isPaused,
      );
    }
  }

  Future<void> seek(int requestedMs) async {
    final current = _sample;
    if (!canSeek || current == null) return;
    final target = current.clampPosition(requestedMs);
    final before = current.estimatedPosition(_now());
    final uri = current.state.track?.uri;
    final verifiable = (target - before).abs() >= 2000;
    _sampleBeforeShortSeek = verifiable ? null : current;
    _lastSeek = (target: target, sentAt: _now());
    await _run(
      'Saltar a $target ms',
      () => _platform.seekTo(positionedMilliseconds: target),
      seekMs: target,
      verifiable: verifiable,
      matches: (state) =>
          state.track?.uri == uri &&
          ((state.playbackPosition - target).abs() <
              (state.playbackPosition - before).abs()),
    );
  }

  Future<void> seekRelative(int deltaMs) async {
    final estimated = estimatedPosition;
    if (estimated != null) await seek(estimated + deltaMs);
  }

  Future<void> search(String input) async {
    final query = input.trim();
    if (_disposed ||
        !configured ||
        query.isEmpty ||
        _searching ||
        searchCoolingDown) {
      return;
    }
    _searching = true;
    _searchError = null;
    final version = _authVersion;
    _notify();
    try {
      final tracks = await _searchWithToken(query, version);
      if (_isCurrentAuth(version)) _results = tracks;
    } on Exception catch (error) {
      if (!_isCurrentAuth(version)) return;
      final cause = error is SpotifySearchHttpError ? error.error : error;
      _searchError = spotifyErrorMessage(cause);
      _recordSearchError(error, cause);
      if (cause is SpotifyRetryableException) {
        final wait = cause.retryAfter ?? const Duration(seconds: 1);
        _retryAt = _now() + wait;
        if (wait > Duration.zero) {
          _searchError =
              '$_searchError Espera ${(wait.inMilliseconds / 1000).ceil()} s.';
        }
        _retryTimer?.cancel();
        _retryTimer = Timer(wait, _notify);
      }
    } finally {
      _searching = false;
      _notify();
    }
  }

  void _recordSearchError(Object error, Object cause) {
    final status = switch (error) {
      SpotifySearchHttpError() => 'HTTP ${error.status}',
      SpotifySearchUnauthorized() => 'HTTP 401',
      SpotifyRetryableException() => 'HTTP 429',
      _ => 'sin código HTTP',
    };
    final retry = cause is SpotifyRetryableException
        ? ' · ${cause is SpotifyQuotaExceededException ? 'QUOTA_EXCEEDED' : 'límite de frecuencia'}'
              ' · Retry-After: ${cause.retryAfter == null ? 'no informado' : '${cause.retryAfter!.inMilliseconds} ms'}'
        : '';
    _record('Error de búsqueda: $status$retry · ${spotifyErrorMessage(cause)}');
  }

  Future<List<SpotifyDemoTrack>> _searchWithToken(
    String query,
    int version,
  ) async {
    final token = await _getToken(version);
    if (token == null) return [];
    try {
      return await _search.search(query, token);
    } on SpotifySearchUnauthorized catch (error) {
      if (!_isCurrentAuth(version)) return [];
      _recordSearchError(error, error);
      _accessToken = null;
      final renewedToken = await _getToken(version);
      if (renewedToken == null) return [];
      try {
        return await _search.search(query, renewedToken);
      } on SpotifySearchUnauthorized {
        if (_isCurrentAuth(version)) _accessToken = null;
        rethrow;
      }
    }
  }

  Future<String?> _getToken(int version) async {
    if (!_isCurrentAuth(version)) return null;
    if (_accessToken case final String token when _now() < _tokenExpiry) {
      return token;
    }
    final request = _tokenInFlight ??= _requestToken();
    final String token;
    try {
      token = await request;
    } finally {
      if (_tokenInFlight == request) _tokenInFlight = null;
    }
    if (!_isCurrentAuth(version)) return null;
    if (token.isEmpty) {
      throw const SpotifyAuthenticationException(
        '',
        code: 'authenticationError',
      );
    }
    _accessToken = token;
    _tokenExpiry = _now() + _tokenLifetime;
    return token;
  }

  Future<String> _requestToken() {
    _tokenRequest = _record('Se solicitó un token de acceso nuevo.');
    _notify();
    return _platform.getAccessToken(
      clientId: clientId,
      redirectUrl: redirect,
      scope: _remoteScope,
    );
  }

  bool _isCurrentAuth(int version) => !_disposed && version == _authVersion;

  void _cancelSearch() {
    _authVersion++;
    _results = null;
  }

  void _forgetToken() {
    _cancelSearch();
    _accessToken = null;
    _tokenExpiry = Duration.zero;
  }

  Future<void> _run(
    String name,
    Future<void> Function() action, {
    int? seekMs,
    bool verifiable = true,
    Duration confirmationWindow = _observationWindow,
    bool? connected,
    bool Function(PlayerState)? matches,
  }) async {
    _sending = true;
    _playbackVersion++;
    _remoteError = null;
    _completeMeasurement();
    if (verifiable) {
      _pending = (
        name: name,
        sentAt: _now(),
        confirmationWindow: confirmationWindow,
        seekMs: seekMs,
        connected: connected,
        matches: matches,
      );
      _measurementTimer = Timer(confirmationWindow, () {
        _completeMeasurement();
        _notify();
      });
    }
    _notify();
    try {
      await action();
      if (!verifiable && !_disposed) {
        _saveMeasurement(SpotifyMeasurement(name, verifiable: false));
      }
    } on Exception catch (error) {
      _requestedPlay = null;
      _lastSeek = null;
      _requestedPause = null;
      if (!verifiable) _sampleBeforeShortSeek = null;
      _completeMeasurement();
      _onRemoteError(error);
    } finally {
      _sending = false;
      _notify();
    }
  }

  void _completeMeasurement({
    PlayerState? state,
    ConnectionStatus? connectionEvent,
  }) {
    final pending = _pending;
    if (pending == null) return;
    final elapsed = _now() - pending.sentAt;
    final matches =
        (connectionEvent != null &&
            !connectionEvent.hasError() &&
            pending.connected == connectionEvent.connected) ||
        (state != null && (pending.matches?.call(state) ?? false));
    final timedOut = elapsed >= pending.confirmationWindow;
    if ((state != null || connectionEvent != null) && !matches && !timedOut) {
      return;
    }
    final observed = matches && !timedOut;
    final target = pending.seekMs;
    _saveMeasurement(
      SpotifyMeasurement(
        pending.name,
        latencyMs: observed ? elapsed.inMilliseconds : null,
        seekDeltaMs: observed && target != null && state != null
            ? state.playbackPosition - target
            : null,
      ),
    );
    _measurementTimer?.cancel();
    _pending = null;
    _requestedPlay = null;
  }

  void _saveMeasurement(SpotifyMeasurement measurement) {
    _measurements.insert(0, measurement);
    _record(measurement.text);
    if (_measurements.length > 8) _measurements.removeLast();
  }

  void _onConnection(ConnectionStatus event) {
    if (_disposed ||
        _lateCleanup != null ||
        (_connection != SpotifyConnection.connected &&
            _pending?.connected != false)) {
      return;
    }
    if (!event.hasError() &&
        (event.connected || _pending?.connected != false)) {
      return;
    }
    final disconnecting = _pending?.connected == false;
    _completeMeasurement(connectionEvent: event);
    if (!event.connected) {
      _clearPlayback();
      if (!disconnecting) _forgetToken();
      _completeMeasurement();
    }
    if (event.errorCode case final String code when code.isNotEmpty) {
      _onRemoteError(SpotifyGeneralException(event.message ?? '', code: code));
    } else {
      _notify();
    }
  }

  static bool _matchesTrack(PlayerState? state, String uri) =>
      state?.track?.uri == uri || state?.track?.linkedFromUri == uri;

  String _record(String message) {
    final entry = '${DateTime.now().toIso8601String()} · $message';
    _log.add(entry);
    return entry;
  }

  void setPeriodicPolling(bool enabled) {
    _pollTimer?.cancel();
    _pollTimer = enabled && _connection == SpotifyConnection.connected
        ? Timer.periodic(
            const Duration(seconds: 3),
            (_) => unawaited(queryPosition()),
          )
        : null;
    if (_pollTimer != null) unawaited(queryPosition());
    _notify();
  }

  Future<void> queryPosition() async {
    if (_disposed || !canQueryPosition) return;
    _polling = true;
    final before = _sample;
    final commandInProgress = _sending || _pending != null;
    final started = _now();
    final version = _playbackVersion;
    _notify();
    try {
      final state = await _platform.getPlayerState().timeout(
        _observationWindow,
      );
      if (_disposed) return;
      final elapsed = _now() - started;
      if (state == null || version != _playbackVersion || before != _sample) {
        final reason = state == null
            ? 'sin estado informado'
            : version != _playbackVersion
            ? 'cambio de orden o conexión durante la consulta'
            : 'estado más reciente durante la consulta';
        _addPositionRead(
          'Consulta excluida: $reason. Ida y vuelta: ${elapsed.inMilliseconds} ms.',
        );
        return;
      }
      final midpoint = started + elapsed ~/ 2;
      final exclusion = switch (before) {
        _ when commandInProgress || _sending || _pending != null =>
          'orden en curso',
        null => 'sin muestra anterior',
        _ when identical(before, _sampleBeforeShortSeek) =>
          'muestra anterior a un seek no verificable',
        _
            when state.track == null ||
                before.state.track?.uri != state.track?.uri =>
          'canción distinta o desconocida',
        _
            when before.state.isPaused ||
                state.isPaused ||
                before.state.playbackSpeed <= 0 ||
                state.playbackSpeed <= 0 =>
          'reproducción en pausa o sin avance',
        _ => null,
      };
      final estimate = exclusion == null
          ? before!.estimatedPosition(midpoint)
          : null;
      final delta = estimate == null ? null : state.playbackPosition - estimate;
      if (delta != null) {
        _positionSamples.add(delta);
        if (_positionSamples.length > 20) _positionSamples.removeAt(0);
      }
      _addPositionRead(
        'Consulta: informada ${state.playbackPosition} ms · '
        'estimada ${estimate ?? '—'}${estimate == null ? '' : ' ms'} · '
        'diferencia ${delta ?? '—'}${delta == null ? '' : ' ms'} · '
        'ida y vuelta ${elapsed.inMilliseconds} ms'
        '${exclusion == null ? '.' : ' · excluida: $exclusion.'}',
      );
      if (!commandInProgress && !_sending && _pending == null) {
        _updatePlayback(state, midpoint);
      }
    } on TimeoutException {
      if (!_disposed) {
        _addPositionRead('Consulta excluida: tiempo de espera agotado.');
      }
    } on Exception catch (error) {
      if (!_disposed && version == _playbackVersion) _onRemoteError(error);
    } finally {
      _polling = false;
      _notify();
    }
  }

  void _addPositionRead(String message) {
    _positionReads.add(_record(message));
    if (_positionReads.length > 8) _positionReads.removeAt(0);
  }

  void _onPlayback(PlayerState state) {
    if (_disposed || _connection != SpotifyConnection.connected) return;
    _updatePlayback(state, _now());
    _completeMeasurement(state: state);
    _notify();
  }

  void _updatePlayback(PlayerState state, Duration now) {
    if (_disposed || _connection != SpotifyConnection.connected) return;
    final manualPlay = _requestedPlay;
    final requestedRecently =
        manualPlay != null && now - manualPlay < _observationWindow;
    final manualSeek = _lastSeek;
    final manualPause = _requestedPause;
    final previous = _sample;
    if (previous != null) {
      final event = detectSpotifyTransition(
        previous,
        state,
        now,
        manualPlay: requestedRecently,
        recentSeekMs:
            manualSeek != null && now - manualSeek.sentAt < _observationWindow
            ? manualSeek.target
            : null,
        manualPause:
            manualPause != null && now - manualPause < _observationWindow,
      );
      if (event != null) {
        final description = switch (event) {
          SpotifyTransition.ended =>
            'Fin inferido. Spotify no siguió reproduciendo.',
          SpotifyTransition.repeated =>
            'Fin inferido. Spotify repitió la canción.',
          SpotifyTransition.automaticChange => 'Fin inferido. Spotify pasó a otra canción sin una orden de la prueba.',
          SpotifyTransition.otherChange =>
            'Cambió la canción sin que se observara un fin.',
        };
        _transitions.add(_record(description));
        if (_transitions.length > 8) _transitions.removeAt(0);
      }
    }
    _sampleBeforeShortSeek = null;
    _sample = SpotifySample(state, now);
    if (state.isPaused) _requestedPause = null;
    _updateArtwork(state.track?.imageUri);
  }

  void _updateArtwork(ImageUri? image) {
    final raw = image?.raw;
    if (raw == _imageId) return;
    _imageId = raw;
    _artwork = null;
    if (image != null && image.raw.isNotEmpty) unawaited(_loadArtwork(image));
  }

  Future<void> _loadArtwork(ImageUri image) async {
    try {
      final bytes = await _platform.getImage(imageUri: image);
      if (!_disposed && _imageId == image.raw) {
        _artwork = bytes;
        _notify();
      }
    } on Exception {
      return;
    }
  }

  void _onRemoteError(Object error) {
    final code = error is SpotifyException ? error.code : null;
    final safeCode =
        code != null &&
        code != clientId &&
        code != _accessToken &&
        RegExp(r'^[a-zA-Z0-9_. -]{1,80}$').hasMatch(code);
    final message = spotifyErrorMessage(error);
    _remoteError = safeCode ? '$message (código: $code)' : message;
    if (!_disposed) _record(_remoteError!);
    _notify();
  }

  void _clearPlayback() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _connection = SpotifyConnection.disconnected;
    _sample = null;
    _sampleBeforeShortSeek = null;
    _artwork = null;
    _imageId = null;
    _playbackVersion++;
    _requestedPlay = null;
    _lastSeek = null;
    _requestedPause = null;
    _canPlayOnDemand = null;
    unawaited(_playerSub?.cancel());
    unawaited(_capabilitiesSub?.cancel());
    _playerSub = null;
    _capabilitiesSub = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _disconnectNative() async {
    try {
      await _platform.disconnect();
    } on Exception {
      return;
    }
  }

  @override
  void dispose() {
    final connected = _connection == SpotifyConnection.connected;
    _disposed = true;
    if (_remoteOwner[_platform] == this) _remoteOwner[_platform] = null;
    _forgetToken();
    _clearPlayback();
    _retryTimer?.cancel();
    _measurementTimer?.cancel();
    unawaited(_connectionSub?.cancel());
    if (connected) unawaited(_disconnectNative());
    super.dispose();
  }
}
