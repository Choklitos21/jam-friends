import 'package:flutter_test/flutter_test.dart';
import 'package:youtube_player/youtube_player.dart' show YoutubeError;
import 'package:yt_jam/features/player/domain/player_demo.dart';

void main() {
  test('recorre la lista en orden y termina sin volver al principio', () {
    final demo = PlayerDemo();

    expect(demo.current.video.id, 'aqz-KE-bpKQ');
    expect(demo.next()?.video.id, 'eRsGyueVLvQ');
    expect(demo.next()?.video.id, 'R6MlUcmOul8');
    final last = demo.next()!;
    expect(last.video.id, 'TLkA0RELQ1g');
    expect(demo.hasNext, isFalse);
    expect(demo.onEnded(last, last.video.id), isNull);
    expect(demo.next(), isNull);
    expect(demo.current, same(last));
  });

  test('solo un ended de la carga actual puede hacer avanzar', () {
    final demo = PlayerDemo();
    final first = demo.current;
    final reloaded = demo.reload(startSeconds: 21);
    expect(reloaded.startSeconds, 21);
    expect(demo.onEnded(first, first.video.id), isNull);
    expect(demo.onEnded(reloaded, 'otro-video'), isNull);

    final second = demo.onEnded(reloaded, reloaded.video.id)!;
    expect(second.video.id, 'eRsGyueVLvQ');
    expect(demo.onEnded(reloaded, reloaded.video.id), isNull);
    expect(demo.onEnded(reloaded, second.video.id), isNull);
    expect(demo.current, same(second));
    expect(demo.onEnded(second, second.video.id)?.video.id, 'R6MlUcmOul8');
  });

  test('la carga manual conserva el lugar en la lista', () {
    final demo = PlayerDemo();
    demo.next();
    expect(demo.loadManual(' inválido '), isNull);
    expect(demo.current.video.id, 'eRsGyueVLvQ');
    final manual = demo.loadManual(' aqz-KE-bpKQ ')!;
    expect(manual.video.id, 'aqz-KE-bpKQ');
    expect(demo.onEnded(manual, manual.video.id), isNull);
    expect(demo.next()?.video.id, 'eRsGyueVLvQ');
  });

  test('limita los segundos con duración conocida y sin ella', () {
    const duration = Duration(milliseconds: 21500);
    expect(limitPlayerSeconds(-7.5, duration), 0);
    expect(limitPlayerSeconds(12.25, duration), 12.25);
    expect(limitPlayerSeconds(22, duration), 21.5);
    expect(limitPlayerSeconds(-7.5, Duration.zero), 0);
    expect(limitPlayerSeconds(37, Duration.zero), 37);
  });

  test('traduce cada error del reproductor y el fallo de carga', () {
    const messages = {
      YoutubeError.none: null,
      YoutubeError.notEmbeddable:
          'Este vídeo no está disponible o YouTube no permite insertarlo.',
      YoutubeError.videoNotFound: 'El vídeo no existe o es privado.',
      YoutubeError.invalidParam:
          'YouTube recibió un parámetro de vídeo inválido.',
      YoutubeError.html5Error:
          'El reproductor HTML5 no puede reproducir este vídeo.',
      YoutubeError.missingClientIdentity:
          'YouTube no pudo identificar la aplicación.',
      YoutubeError.unknown:
          'YouTube informó de un error de reproducción desconocido.',
    };
    expect(messages.keys, unorderedEquals(YoutubeError.values));
    for (final MapEntry(:key, :value) in messages.entries) {
      expect(playerErrorMessage(key, loadFailed: false), value);
    }
    expect(
      playerErrorMessage(YoutubeError.none, loadFailed: true),
      'El reproductor no está disponible. Revisa la conexión y vuelve a abrir esta pantalla.',
    );
  });
}
