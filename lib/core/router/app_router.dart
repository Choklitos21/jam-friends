import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show NetworkImage;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/presentation/auth_session.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/player/presentation/player_screen.dart';
import '../../features/spotify/presentation/spotify_screen.dart';
import '../supabase/backend_health.dart';
import '../widgets/placeholder_screen.dart';
import 'auth_redirect.dart';

part 'app_router.g.dart';

abstract final class Routes {
  static const login = '/login';
  static const home = '/';
  static const create = '/create';
  static const join = '/join';
  static const dev = '/dev';
  static const devPlayer = '/dev/player';
  static const devSpotify = '/dev/spotify';

  static String jam(String id) => '/jam/$id';
  static String invite(String id) => '/jam/$id/invite';
  static String search(String id) => '/jam/$id/search';
  static String history(String id) => '/jam/$id/history';
  static String inviteLink(String code) => '/j/$code';
}

@riverpod
GoRouter appRouter(Ref ref) {
  final guarded = ref.watch(authGuardedProvider);
  final isSignedIn = authSessionProvider.select((session) => session != null);
  final signedIn = ValueNotifier(ref.read(isSignedIn));
  ref.listen(isSignedIn, (_, next) => signedIn.value = next);

  final router = GoRouter(
    initialLocation: Routes.home,
    refreshListenable: signedIn,
    redirect: (context, state) =>
        authRedirect(state.uri, guarded: guarded, signedIn: signedIn.value),
    routes: [
      GoRoute(
        path: Routes.login,
        builder: (context, state) => LoginPage(
          onExit: kDebugMode ? () => context.go(Routes.dev) : null,
          exitTooltip: 'Abrir las pruebas',
        ),
      ),
      GoRoute(
        path: Routes.home,
        builder: (context, state) => Consumer(
          builder: (context, ref, _) {
            final account = ref.watch(accountDetailsProvider);
            final photo = account?.photo;
            return HomeScreen(
              accountName: account?.name,
              accountPhoto: photo == null ? null : NetworkImage(photo),
              accountEmail: account?.email,
              onCreate: () => context.push(Routes.create),
              onJoin: () => context.push(Routes.join),
              onSignOut: account == null
                  ? null
                  : ref.read(authRepositoryProvider).signOut,
              onDev: kDebugMode ? () => context.push(Routes.dev) : null,
            );
          },
        ),
      ),
      if (kDebugMode)
        GoRoute(
          path: Routes.dev,
          builder: (context, state) => PlaceholderScreen(
            title: 'Pruebas',
            links: {
              'Volver al inicio': () => context.go(Routes.home),
              'Login': () => context.go(Routes.login),
              'JAM demo': () => context.push(Routes.jam('demo')),
              'Link /j/ABC123': () => context.push(Routes.inviteLink('ABC123')),
              'Prueba del reproductor': () => context.push(Routes.devPlayer),
              'Prueba de Spotify': () => context.push(Routes.devSpotify),
            },
            footer: const BackendHealthIndicator(),
          ),
        ),
      if (kDebugMode)
        GoRoute(
          path: Routes.devPlayer,
          builder: (context, state) => const PlayerScreen(),
        ),
      if (kDebugMode)
        GoRoute(
          path: Routes.devSpotify,
          builder: (context, state) => const SpotifyScreen(),
        ),
      GoRoute(
        path: Routes.create,
        builder: (context, state) =>
            const PlaceholderScreen(title: 'Crear JAM'),
      ),
      GoRoute(
        path: Routes.join,
        builder: (context, state) =>
            const PlaceholderScreen(title: 'Unirse a JAM'),
      ),
      GoRoute(
        path: '/j/:code',
        builder: (context, state) => PlaceholderScreen(
          title: 'Invitación ${state.pathParameters['code']}',
        ),
      ),
      GoRoute(
        path: '/jam/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return PlaceholderScreen(
            title: 'JAM $id',
            links: {
              'Invitar': () => context.push(Routes.invite(id)),
              'Buscar': () => context.push(Routes.search(id)),
              'Historial': () => context.push(Routes.history(id)),
            },
          );
        },
        routes: [
          GoRoute(
            path: 'invite',
            builder: (context, state) =>
                const PlaceholderScreen(title: 'Invitar'),
          ),
          GoRoute(
            path: 'search',
            builder: (context, state) =>
                const PlaceholderScreen(title: 'Buscar canción'),
          ),
          GoRoute(
            path: 'history',
            builder: (context, state) =>
                const PlaceholderScreen(title: 'Historial'),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    signedIn.dispose();
  });
  return router;
}
