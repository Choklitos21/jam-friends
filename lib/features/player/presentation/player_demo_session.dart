import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:youtube_player/youtube_player.dart';
import 'package:youtube_player_platform_interface/youtube_player_platform_interface.dart'
    show
        AutoplayBlockedEvent,
        ErrorEvent,
        LoadErrorEvent,
        PlayerEvent,
        ReadyEvent,
        StateChangeEvent,
        TickEvent,
        YoutubePlayerHost;

import '../domain/player_demo.dart';

class PlayerDemoSession extends ChangeNotifier {
  PlayerDemoSession() {
    controller = YoutubePlayerController.fromVideoId(
      videoId: _demo.current.video.id,
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: true,
        interfaceLanguage: 'es',
      ),
    );
    _initialization = controller.stream.listen((value) {
      if (value.loadError != null) _markLoadFailed();
    });
    // ignore: invalid_use_of_internal_member
    _hostSubscription = controller.host.asStream().listen(_onHost);
  }

  final _demo = PlayerDemo();
  late final YoutubePlayerController controller;
  late final StreamSubscription<YoutubePlayerValue> _initialization;
  late final StreamSubscription<YoutubePlayerHost> _hostSubscription;
  StreamSubscription<PlayerEvent>? _events;

  var _isReady = false;
  var _reportedVideo = const VideoData();
  var _hasCurrentState = false;
  var _hasPlayed = false;
  var _state = PlayerState.unknown;
  var _position = Duration.zero;
  var _duration = Duration.zero;
  var _iframeError = YoutubeError.none;
  var _loadFailed = false;
  var _autoplayBlocked = false;

  DemoPlayback get playback => _demo.current;
  bool get hasHost => _events != null;
  bool get hasNext => _demo.hasNext;
  bool get isReady => _isReady;
  bool get autoplayBlocked => _autoplayBlocked;
  PlayerState get state => _state;
  Duration get position => _position;
  Duration get duration => _duration;
  String get videoId =>
      _hasCurrentState ? _reportedVideo.videoId : playback.video.id;
  String get title {
    if (!_hasCurrentState) return playback.video.title;
    if (_reportedVideo.title.isNotEmpty) return _reportedVideo.title;
    return videoId == playback.video.id
        ? playback.video.title
        : 'Vídeo de YouTube';
  }

  String? get error =>
      playerErrorMessage(_iframeError, loadFailed: _loadFailed);

  void load({double? startSeconds}) =>
      _load(_demo.reload(startSeconds: startSeconds));

  bool loadManual(String input) {
    final requested = _demo.loadManual(input);
    if (requested == null) return false;
    _load(requested);
    return true;
  }

  void next() {
    if (_demo.next() case final requested?) _load(requested);
  }

  void play() => controller.playVideo();

  void pause() => controller.pauseVideo();

  void seekBy(double seconds) =>
      seek(_position.inMicroseconds / Duration.microsecondsPerSecond + seconds);

  void seek(double seconds) {
    final target = limitPlayerSeconds(seconds, duration);
    controller.seekTo(seconds: target, allowSeekAhead: true);
    if (duration != Duration.zero) {
      _position = _toDuration(target);
      notifyListeners();
    }
  }

  void _load(DemoPlayback requested) {
    _hasCurrentState = false;
    _state = PlayerState.unknown;
    _resetMediaState();
    notifyListeners();
    controller.loadVideoById(
      videoId: requested.video.id,
      startSeconds: requested.startSeconds,
    );
  }

  void _resetMediaState() {
    _hasPlayed = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    _iframeError = YoutubeError.none;
    _autoplayBlocked = false;
  }

  void _onHost(YoutubePlayerHost host) {
    unawaited(_initialization.cancel());
    _events = host.events.listen(_onEvent);
    _isReady = !_loadFailed && controller.value.isReady;
    notifyListeners();
  }

  void _markLoadFailed() {
    _loadFailed = true;
    _isReady = false;
    _state = PlayerState.unknown;
    _autoplayBlocked = false;
    notifyListeners();
  }

  void _onEvent(PlayerEvent event) {
    if (_loadFailed) return;
    switch (event) {
      case ReadyEvent():
        _isReady = true;
      case StateChangeEvent():
        _onState(event);
        return;
      case TickEvent() when _hasCurrentState && _state != PlayerState.ended:
        _position = _toDuration(event.currentTime);
        if (event.duration > 0) _duration = _toDuration(event.duration);
      case ErrorEvent(:final error):
        _iframeError = error;
      case LoadErrorEvent():
        _markLoadFailed();
        return;
      case AutoplayBlockedEvent():
        _autoplayBlocked = true;
      default:
        return;
    }
    notifyListeners();
  }

  void _onState(StateChangeEvent event) {
    if (event.videoData case final data? when data.videoId.isNotEmpty) {
      if (_hasCurrentState && data.videoId != _reportedVideo.videoId) {
        _resetMediaState();
      }
      _reportedVideo = data;
    }

    final state = event.state;
    if (!_hasCurrentState) {
      if (_reportedVideo.videoId != playback.video.id) return;
      _hasCurrentState =
          state == PlayerState.unStarted ||
          state == PlayerState.cued ||
          state == PlayerState.playing;
      if (!_hasCurrentState && state != PlayerState.buffering) return;
    }
    if (state == PlayerState.playing) {
      _hasPlayed = true;
      _iframeError = YoutubeError.none;
      _autoplayBlocked = false;
    }
    if (state == PlayerState.ended && _hasPlayed) {
      _hasPlayed = false;
      if (_demo.onEnded(playback, _reportedVideo.videoId) case final next?) {
        _load(next);
        return;
      }
    }
    _state = state;
    if (event.duration case final seconds? when seconds > 0) {
      _duration = _toDuration(seconds);
    }
    if (state == PlayerState.ended && _duration != Duration.zero) {
      _position = _duration;
    }
    notifyListeners();
  }

  Duration _toDuration(double seconds) => Duration(
    microseconds: (seconds * Duration.microsecondsPerSecond).round(),
  );

  @override
  void dispose() {
    unawaited(_events?.cancel());
    unawaited(_initialization.cancel());
    unawaited(_hostSubscription.cancel());
    controller.close();
    super.dispose();
  }
}
