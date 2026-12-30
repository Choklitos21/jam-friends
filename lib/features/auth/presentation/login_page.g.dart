// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'login_page.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(LoginController)
final loginControllerProvider = LoginControllerProvider._();

final class LoginControllerProvider
    extends
        $NotifierProvider<
          LoginController,
          ({AuthFailure? failure, bool loading})
        > {
  LoginControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'loginControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$loginControllerHash();

  @$internal
  @override
  LoginController create() => LoginController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(({AuthFailure? failure, bool loading}) value) {
    return $ProviderOverride(
      origin: this,
      providerOverride:
          $SyncValueProvider<({AuthFailure? failure, bool loading})>(value),
    );
  }
}

String _$loginControllerHash() => r'b17c3cdff79d0cc32e4b07ded0f76dd508b10399';

abstract class _$LoginController
    extends $Notifier<({AuthFailure? failure, bool loading})> {
  ({AuthFailure? failure, bool loading}) build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<
              ({AuthFailure? failure, bool loading}),
              ({AuthFailure? failure, bool loading})
            >;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                ({AuthFailure? failure, bool loading}),
                ({AuthFailure? failure, bool loading})
              >,
              ({AuthFailure? failure, bool loading}),
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
