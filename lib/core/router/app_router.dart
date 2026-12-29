import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../../features/player/presentation/player_screen.dart';
import '../../features/spotify/presentation/spotify_screen.dart';
import '../supabase/backend_health.dart';
import '../widgets/placeholder_screen.dart';

part 'app_router.g.dart';

abstract final class Routes {
  static const login = '/login';
  static const home = '/';
  static const create = '/create';
  static const join = '/join';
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
  return GoRouter(
    initialLocation: Routes.home,
    routes: [
      GoRoute(
        path: Routes.login,
        builder: (context, state) => LoginScreen(
          onExit: kDebugMode ? () => context.go(Routes.home) : null,
        ),
      ),
      GoRoute(
        path: Routes.home,
        builder: (context, state) => PlaceholderScreen(
          title: 'Music Jam',
          links: {
            'Login': () => context.go(Routes.login),
            'Crear JAM': () => context.push(Routes.create),
            'Unirse': () => context.push(Routes.join),
            'JAM demo': () => context.push(Routes.jam('demo')),
            'Link /j/ABC123': () => context.push(Routes.inviteLink('ABC123')),
            if (kDebugMode)
              'Prueba del reproductor': () => context.push(Routes.devPlayer),
            if (kDebugMode)
              'Prueba de Spotify': () => context.push(Routes.devSpotify),
          },
          footer: kDebugMode ? const BackendHealthIndicator() : null,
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
}
