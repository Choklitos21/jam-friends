import 'package:flutter/foundation.dart';

import 'app_router.dart';

const _pendingKey = 'from';

String? authRedirect(
  Uri location, {
  required bool guarded,
  required bool signedIn,
  bool debug = kDebugMode,
}) {
  if (!guarded) return null;
  if (location.path == Routes.login) {
    return signedIn
        ? internalRoute(location.queryParameters[_pendingKey]) ?? Routes.home
        : null;
  }
  final isDev =
      location.path == Routes.dev || location.path.startsWith('${Routes.dev}/');
  if (signedIn || debug && isDev) return null;

  final pending = internalRoute(
    '${location.path}${location.hasQuery ? '?${location.query}' : ''}',
  );
  return Uri(
    path: Routes.login,
    queryParameters: pending == null || pending == Routes.home
        ? null
        : {_pendingKey: pending},
  ).toString();
}

String? internalRoute(String? value) {
  if (value == null || !value.startsWith('/') || value.contains(r'\')) {
    return null;
  }
  final uri = Uri.tryParse(value);
  return uri == null ||
          uri.hasScheme ||
          uri.hasAuthority ||
          uri.path.startsWith('//') ||
          uri.path == Routes.login
      ? null
      : value;
}
