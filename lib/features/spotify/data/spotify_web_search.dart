import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:spotify_sdk/spotify_sdk.dart';

import '../domain/spotify_demo.dart';

class SpotifyWebSearch implements SpotifySearch {
  const SpotifyWebSearch(this._client);

  final http.Client _client;

  @override
  Future<List<SpotifyDemoTrack>> search(
    String query,
    String accessToken,
  ) async {
    final uri = Uri.https('api.spotify.com', '/v1/search', {
      'q': query,
      'type': 'track',
      'limit': '10',
    });
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['Authorization'] = 'Bearer $accessToken';
    final response = await _readResponse(request)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 401) throw const SpotifySearchUnauthorized();
    if (response.statusCode != 200) {
      final error = SpotifyException.fromHttpResponse(
        statusCode: response.statusCode,
        body: response.body,
        headers: response.headers,
      );
      if (response.statusCode == 403 &&
          error is! SpotifyPremiumRequiredException) {
        throw const SpotifySearchHttpError(
          403,
          SpotifyAuthenticationException('', code: 'HTTP_403'),
        );
      }
      throw SpotifySearchHttpError(response.statusCode, error);
    }
    return parseSpotifySearch(jsonDecode(utf8.decode(response.bodyBytes)));
  }

  Future<http.Response> _readResponse(http.Request request) async =>
      http.Response.fromStream(await _client.send(request));
}

List<SpotifyDemoTrack> parseSpotifySearch(Object? body) {
  if (body case {'tracks': {'items': final List<Object?> items}}) {
    return [
      for (final item in items)
        if (_parseTrack(item) case final SpotifyDemoTrack track) track,
    ];
  }
  throw const FormatException('Respuesta de búsqueda de Spotify inválida.');
}

SpotifyDemoTrack? _parseTrack(Object? item) {
  if (item
      case {
        'uri': final String uri,
        'name': final String title,
        'artists': final List<Object?> artists,
        'duration_ms': final int durationMs,
      }
      when uri.startsWith('spotify:track:') &&
          spotifyContentLink(uri) != null) {
    final isrc = switch (item) {
      {'external_ids': {'isrc': final String value}} when value.isNotEmpty =>
        value,
      _ => null,
    };
    final artwork = switch (item) {
      {'album': {'images': [{'url': final String url}, ...]}} => Uri.tryParse(
        url,
      ),
      _ => null,
    };
    return SpotifyDemoTrack(
      uri: uri,
      title: title,
      artist: [
        for (final artist in artists)
          if (artist case {'name': final String name}) name,
      ].join(', '),
      durationMs: durationMs,
      isrc: isrc,
      artwork: artwork?.scheme == 'https' ? artwork : null,
    );
  }
  return null;
}
