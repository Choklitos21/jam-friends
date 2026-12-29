// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'spotify_screen.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(spotifySession)
final spotifySessionProvider = SpotifySessionProvider._();

final class SpotifySessionProvider
    extends
        $FunctionalProvider<
          SpotifyDemoSession,
          SpotifyDemoSession,
          SpotifyDemoSession
        >
    with $Provider<SpotifyDemoSession> {
  SpotifySessionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'spotifySessionProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$spotifySessionHash();

  @$internal
  @override
  $ProviderElement<SpotifyDemoSession> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SpotifyDemoSession create(Ref ref) {
    return spotifySession(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SpotifyDemoSession value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SpotifyDemoSession>(value),
    );
  }
}

String _$spotifySessionHash() => r'639ab513d6eb6b687561336745ef64f64bb78d9e';
