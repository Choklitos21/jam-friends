import 'package:youtube_player/youtube_player.dart' show YoutubeError;

class DemoVideo {
  const DemoVideo(this.id, this.title);

  final String id;
  final String title;
}

class DemoPlayback {
  DemoPlayback(this.video, {this.startSeconds});

  final DemoVideo video;
  final double? startSeconds;
}

class PlayerDemo {
  static const videos = [
    DemoVideo('aqz-KE-bpKQ', 'Big Buck Bunny'),
    DemoVideo('eRsGyueVLvQ', 'Sintel'),
    DemoVideo('R6MlUcmOul8', 'Tears of Steel'),
    DemoVideo('TLkA0RELQ1g', 'Elephants Dream'),
  ];

  static final _videoIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');

  int _index = 0;
  bool _manual = false;
  DemoPlayback _current = DemoPlayback(videos.first);

  DemoPlayback get current => _current;
  bool get hasNext => _manual || _index < videos.length - 1;

  DemoPlayback reload({double? startSeconds}) =>
      _current = DemoPlayback(_current.video, startSeconds: startSeconds);

  DemoPlayback? loadManual(String input) {
    final id = input.trim();
    if (!_videoIdPattern.hasMatch(id)) return null;
    _manual = true;
    return _current = DemoPlayback(DemoVideo(id, 'Vídeo manual'));
  }

  DemoPlayback? next() {
    if (!hasNext) return null;
    if (!_manual) _index++;
    _manual = false;
    return _current = DemoPlayback(videos[_index]);
  }

  DemoPlayback? onEnded(DemoPlayback playback, String videoId) {
    if (_manual || playback != _current || videoId != playback.video.id) {
      return null;
    }
    return next();
  }
}

double limitPlayerSeconds(double seconds, Duration duration) {
  final upper = duration == Duration.zero
      ? double.infinity
      : duration.inMicroseconds / Duration.microsecondsPerSecond;
  return seconds.clamp(0.0, upper);
}

String? playerErrorMessage(YoutubeError error, {required bool loadFailed}) {
  if (loadFailed) {
    return 'El reproductor no está disponible. Revisa la conexión y vuelve a abrir esta pantalla.';
  }
  return switch (error) {
    YoutubeError.none => null,
    YoutubeError.notEmbeddable =>
      'Este vídeo no está disponible o YouTube no permite insertarlo.',
    YoutubeError.videoNotFound => 'El vídeo no existe o es privado.',
    YoutubeError.invalidParam =>
      'YouTube recibió un parámetro de vídeo inválido.',
    YoutubeError.html5Error =>
      'El reproductor HTML5 no puede reproducir este vídeo.',
    YoutubeError.missingClientIdentity =>
      'YouTube no pudo identificar la aplicación.',
    YoutubeError.unknown =>
      'YouTube informó de un error de reproducción desconocido.',
  };
}
