import 'dart:async';

import 'package:spotify_sdk/spotify_sdk.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show
        AuthRetryableFetchException,
        FunctionException,
        FunctionsFetchException;

class SpotifyDemoTrack {
  const SpotifyDemoTrack({
    required this.uri,
    required this.title,
    required this.artist,
    this.durationMs,
    this.isrc,
    this.artwork,
  });

  final String uri;
  final String title;
  final String artist;
  final int? durationMs;
  final String? isrc;
  final Uri? artwork;

  Uri get link => spotifyContentLink(uri)!;
}

final _contentUri = RegExp(r'^spotify:(track|episode):([a-zA-Z0-9]+)$');

Uri? spotifyContentLink(String? uri) {
  final match = uri == null ? null : _contentUri.firstMatch(uri);
  return match == null
      ? null
      : Uri.https('open.spotify.com', '/${match[1]}/${match[2]}');
}

class SpotifySearchSessionRequired implements Exception {
  const SpotifySearchSessionRequired();
}

abstract interface class SpotifySearch {
  Future<List<SpotifyDemoTrack>> search(String query);
}

class SpotifySample {
  const SpotifySample(this.state, this.receivedAt);

  final PlayerState state;
  final Duration receivedAt;

  int get durationMs => state.track?.duration ?? 0;

  int clampPosition(int millis) {
    if (millis < 0) return 0;
    return durationMs > 0 && millis > durationMs ? durationMs : millis;
  }

  int estimatedPosition(Duration now) {
    if (state.isPaused) return clampPosition(state.playbackPosition);
    final elapsed = now > receivedAt ? now - receivedAt : Duration.zero;
    return clampPosition(
      state.playbackPosition +
          (elapsed.inMilliseconds * state.playbackSpeed).round(),
    );
  }
}

enum SpotifyTransition { ended, repeated, automaticChange, otherChange }

SpotifyTransition? detectSpotifyTransition(
  SpotifySample previous,
  PlayerState current,
  Duration now, {
  required bool manualPlay,
  int? recentSeekMs,
  bool manualPause = false,
}) {
  final previousUri = previous.state.track?.uri;
  if (previousUri == null || manualPlay || (manualPause && current.isPaused)) {
    return null;
  }
  final uri = current.track?.uri;
  const toleranceMs = 2000;
  final duration = previous.durationMs;
  final nearEnd =
      !previous.state.isPaused &&
      duration > 0 &&
      previous.estimatedPosition(now) >= duration - toleranceMs;
  if (uri != previousUri) {
    if (!nearEnd) return SpotifyTransition.otherChange;
    return uri == null || current.isPaused
        ? SpotifyTransition.ended
        : SpotifyTransition.automaticChange;
  }

  if (!nearEnd) return null;
  if (current.isPaused && current.playbackPosition >= duration - toleranceMs) {
    return SpotifyTransition.ended;
  }
  if (current.playbackPosition <= toleranceMs &&
      (recentSeekMs == null || recentSeekMs > toleranceMs)) {
    if (current.isPaused) return SpotifyTransition.ended;
    if (previous.estimatedPosition(now) >
        current.playbackPosition + toleranceMs) {
      return SpotifyTransition.repeated;
    }
  }
  return null;
}

String spotifyErrorMessage(Object error) {
  final code = error is SpotifyException ? error.code?.toLowerCase() : null;
  final cause = error is SpotifyException ? error.message.toLowerCase() : '';
  if (code == 'authenticationerror') {
    if (cause.contains('network_error')) {
      return 'Spotify está sin conexión. Revisa la red.';
    }
    if (cause.contains('access_denied')) {
      return 'Spotify denegó la autorización.';
    }
  }
  return switch (error) {
    SpotifyNotInstalledException() =>
      'Instala la app de Spotify para conectar.',
    SpotifyPremiumRequiredException() =>
      'Esta acción requiere una suscripción Spotify Premium.',
    SpotifyQuotaExceededException() =>
      'Se agotó la cuota de búsquedas de Spotify.',
    SpotifyRateLimitException() => 'Demasiadas búsquedas seguidas.',
    SpotifyUserCancelledException() => 'Autorización de Spotify cancelada.',
    SpotifySearchSessionRequired() =>
      'Inicia sesión en Music Jam para buscar en Spotify.',
    FunctionException(status: 401) =>
      'Tu sesión ya no es válida. Cierra sesión y vuelve a entrar.',
    AuthRetryableFetchException() ||
    FunctionException(status: 503, details: {'code': 'AUTH_UNAVAILABLE'}) =>
      'No se pudo verificar tu sesión. Inténtalo de nuevo en unos instantes.',
    FunctionsFetchException() ||
    TimeoutException() => 'No se pudo conectar. Revisa la conexión.',
    FunctionException() || FormatException() =>
      'No se pudo completar la búsqueda. Inténtalo de nuevo.',
    _ => switch (code) {
      'notloggedinexception' => 'Inicia sesión en la app de Spotify.',
      'usernotauthorizedexception' => 'Spotify denegó el acceso. Comprueba que tu cuenta está autorizada en la aplicación.',
      'authenticationfailedexception' || 'authenticationerror' => 'Spotify no pudo autorizar la aplicación. Revisa su registro y el acceso de tu cuenta.',
      'offlinemodeexception' || 'network_error' =>
        'Spotify está sin conexión. Revisa la red y el modo sin conexión.',
      'appremoteauthorizationrequired' => 'No se pudo usar la autorización anterior. Pulsa Conectar para volver a autorizar Spotify.',
      'appremotetimeout' =>
        'Spotify no confirmó la conexión en 15 s. Vuelve a intentar conectar.',
      'appremotelateconnection' =>
        'Se descartó una conexión que llegó tarde. Vuelve a intentar conectar.',
      'spotifydisconnectedexception' =>
        'Se perdió la conexión con Spotify. Puedes volver a conectar.',
      'errorconnection' =>
        'No se pudo conectar con la app de Spotify. Revisa la red y la sesión.',
      _ => 'Spotify no pudo completar la operación.',
    },
  };
}
