// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'backend_health.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Server time returned by the `server_now` RPC; fails if the backend is
/// unreachable or misconfigured.

@ProviderFor(backendHealth)
final backendHealthProvider = BackendHealthProvider._();

/// Server time returned by the `server_now` RPC; fails if the backend is
/// unreachable or misconfigured.

final class BackendHealthProvider
    extends
        $FunctionalProvider<AsyncValue<DateTime>, DateTime, FutureOr<DateTime>>
    with $FutureModifier<DateTime>, $FutureProvider<DateTime> {
  /// Server time returned by the `server_now` RPC; fails if the backend is
  /// unreachable or misconfigured.
  BackendHealthProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'backendHealthProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$backendHealthHash();

  @$internal
  @override
  $FutureProviderElement<DateTime> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<DateTime> create(Ref ref) {
    return backendHealth(ref);
  }
}

String _$backendHealthHash() => r'31c3de4becf83b62baea4f735cd2fcbbddc56810';
