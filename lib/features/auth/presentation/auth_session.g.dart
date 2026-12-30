// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'auth_session.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(authAvailable)
final authAvailableProvider = AuthAvailableProvider._();

final class AuthAvailableProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  AuthAvailableProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'authAvailableProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$authAvailableHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return authAvailable(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$authAvailableHash() => r'7ba3e91d3942f82d27e8f2d3290f562461d2de08';

@ProviderFor(authGuarded)
final authGuardedProvider = AuthGuardedProvider._();

final class AuthGuardedProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  AuthGuardedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'authGuardedProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$authGuardedHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return authGuarded(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$authGuardedHash() => r'8f7f5efc61caf6057122f8bbdf42d14275875650';

@ProviderFor(AuthSession)
final authSessionProvider = AuthSessionProvider._();

final class AuthSessionProvider
    extends $NotifierProvider<AuthSession, Session?> {
  AuthSessionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'authSessionProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$authSessionHash();

  @$internal
  @override
  AuthSession create() => AuthSession();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Session? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Session?>(value),
    );
  }
}

String _$authSessionHash() => r'f502912c15e93a7324a628568a38376d920d4d28';

abstract class _$AuthSession extends $Notifier<Session?> {
  Session? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<Session?, Session?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Session?, Session?>,
              Session?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(accountDetails)
final accountDetailsProvider = AccountDetailsProvider._();

final class AccountDetailsProvider
    extends
        $FunctionalProvider<
          ({String? email, String? name, String? photo})?,
          ({String? email, String? name, String? photo})?,
          ({String? email, String? name, String? photo})?
        >
    with $Provider<({String? email, String? name, String? photo})?> {
  AccountDetailsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'accountDetailsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$accountDetailsHash();

  @$internal
  @override
  $ProviderElement<({String? email, String? name, String? photo})?>
  $createElement($ProviderPointer pointer) => $ProviderElement(pointer);

  @override
  ({String? email, String? name, String? photo})? create(Ref ref) {
    return accountDetails(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(
    ({String? email, String? name, String? photo})? value,
  ) {
    return $ProviderOverride(
      origin: this,
      providerOverride:
          $SyncValueProvider<({String? email, String? name, String? photo})?>(
            value,
          ),
    );
  }
}

String _$accountDetailsHash() => r'd7d14c7769b0121bc90dad90aab2038df97a88c7';
