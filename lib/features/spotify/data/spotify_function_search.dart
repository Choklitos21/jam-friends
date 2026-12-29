import 'package:spotify_sdk/spotify_sdk.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/spotify_demo.dart';

class SpotifyFunctionSearch implements SpotifySearch {
  const SpotifyFunctionSearch(this._client);

  static const _timeout = Duration(seconds: 20);

  final SupabaseClient _client;

  @override
  Future<List<SpotifyDemoTrack>> search(String query) async {
    try {
      final response = await _client.functions
          .invoke('spotify-search', body: {'q': query})
          .timeout(_timeout);
      return parseSpotifySearch(response.data);
    } on FunctionException catch (error) {
      final details = error.details;
      final retryAfter = switch (details) {
        {'retryAfter': final int seconds} when seconds >= 0 => Duration(
          seconds: seconds,
        ),
        _ => null,
      };
      if (details case {'code': 'QUOTA_EXCEEDED'}) {
        throw SpotifyQuotaExceededException('', retryAfter: retryAfter);
      }
      if (error.status == 429) {
        throw SpotifyRateLimitException('', retryAfter: retryAfter);
      }
      rethrow;
    }
  }
}

List<SpotifyDemoTrack> parseSpotifySearch(Object? body) {
  if (body is! List<Object?>) {
    throw const FormatException('Respuesta de búsqueda inválida.');
  }
  return [
    for (final item in body)
      if (_parseTrack(item) case final SpotifyDemoTrack track) track,
  ];
}

SpotifyDemoTrack? _parseTrack(Object? item) {
  if (item
      case {
        'providerRefs': {'spotify': {'uri': final String uri} && final spotify},
        'title': final String title,
        'artist': final String artist,
        'durationMs': final int? durationMs,
        'imageUrl': final String? imageUrl,
      }
      when uri.startsWith('spotify:track:') &&
          spotifyContentLink(uri) != null) {
    final artwork = imageUrl == null ? null : Uri.tryParse(imageUrl);
    return SpotifyDemoTrack(
      uri: uri,
      title: title,
      artist: artist,
      durationMs: durationMs,
      isrc: switch (spotify) {
        {'isrc': final String isrc} => isrc,
        _ => null,
      },
      artwork: artwork?.scheme == 'https' ? artwork : null,
    );
  }
  return null;
}
