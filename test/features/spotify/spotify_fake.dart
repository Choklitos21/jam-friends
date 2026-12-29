import 'dart:async';

import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spotify_sdk/spotify_sdk.dart';

class FakeSpotifyPreferences extends Fake implements SharedPreferencesAsync {
  final state = FakeSpotifyPreferencesState();

  @override
  Future<bool?> getBool(String key) async {
    state.reads++;
    if (state.readError case final error?) throw error;
    if (state.pendingRead case final read?) return read.future;
    return state.authorized;
  }

  @override
  Future<void> setBool(String key, bool value) async {
    state.writes.add((key, value));
    if (state.writeError case final error?) throw error;
    state.authorized = value;
  }
}

class FakeSpotifyPreferencesState {
  bool? authorized;
  Completer<bool?>? pendingRead;
  Object? readError;
  Object? writeError;
  final writes = <(String, bool)>[];
  int reads = 0;
}

const uriA = 'spotify:track:pruebaA';
const uriB = 'spotify:track:pruebaB';

PlayerState playback(
  int position, {
  String? uri = uriA,
  bool paused = false,
  bool canSeek = true,
  int duration = 200000,
  double speed = 1,
  String? linkedFromUri,
}) {
  final artist = Artist('Artista', null);
  return PlayerState(
    uri == null
        ? null
        : Track(
            Album('Álbum', null),
            artist,
            [artist],
            duration,
            ImageUri(''),
            'Canción actual',
            uri,
            linkedFromUri,
            isEpisode: false,
            isPodcast: false,
          ),
    speed,
    position,
    PlayerOptions(SpotifyRepeatMode.off, isShuffling: false),
    PlayerRestrictions(
      canSkipNext: true,
      canSkipPrevious: true,
      canRepeatTrack: true,
      canRepeatContext: true,
      canToggleShuffle: true,
      canSeek: canSeek,
    ),
    isPaused: paused,
  );
}

class FakeSpotifyPlatform extends SpotifySdkPlatform {
  final states = StreamController<PlayerState>.broadcast();
  final connections = StreamController<ConnectionStatus>.broadcast();
  final capabilities = StreamController<Capabilities>.broadcast();
  final commands = <Object>[];
  final authorization = <Object>[];
  final tokens = ['token-falso', 'token-falso-renovado'];
  bool installed = true;
  Object? connectError;
  Object? tokenError;
  Completer<String>? tokenResponse;
  Completer<bool>? connectResponse;
  int tokenRequests = 0;
  Object? disconnectError;
  Future<PlayerState?> Function()? playerStateQuery;

  @override
  Future<PlayerState?> getPlayerState() async => playerStateQuery?.call();

  @override
  Stream<PlayerState> subscribePlayerState() => states.stream;

  @override
  Stream<ConnectionStatus> subscribeConnectionStatus() => connections.stream;

  @override
  Stream<Capabilities> subscribeCapabilities() => capabilities.stream;

  @override
  Future<bool> isSpotifyInstalled() async => installed;

  @override
  Future<bool> connectToSpotifyRemote({
    required String clientId,
    required String redirectUrl,
    String spotifyUri = '',
    bool asRadio = false,
    String? scope,
    String playerName = 'Spotify SDK',
    String? accessToken,
  }) async {
    commands.add((clientId, redirectUrl));
    authorization.add('conectar');
    if (connectError case final error?) throw error;
    if (connectResponse case final response?) {
      if (!await response.future) return false;
    }
    connections.add(ConnectionStatus(null, null, null, connected: true));
    return true;
  }

  @override
  Future<bool> disconnect() async {
    commands.add('disconnect');
    if (disconnectError case final error?) throw error;
    if (!connections.isClosed) {
      connections.add(ConnectionStatus(null, null, null, connected: false));
    }
    return true;
  }

  @override
  Future<String> getAccessToken({
    required String clientId,
    required String redirectUrl,
    String spotifyUri = '',
    bool asRadio = false,
    String? scope,
  }) async {
    authorization.add(('token', scope));
    if (tokenError case final error?) throw error;
    final index = tokenRequests++;
    if (tokenResponse case final response?) return response.future;
    return tokens[index];
  }

  @override
  Future<void> play({required String spotifyUri, bool asRadio = false}) async =>
      commands.add(spotifyUri);

  @override
  Future<void> pause() async => commands.add('pause');

  @override
  Future<void> resume() async => commands.add('resume');

  @override
  Future<void> seekTo({required int positionedMilliseconds}) async =>
      commands.add(positionedMilliseconds);

  Future<void> close() async {
    await states.close();
    await connections.close();
    await capabilities.close();
  }
}
