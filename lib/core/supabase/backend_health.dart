import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'supabase_providers.dart';

part 'backend_health.g.dart';

/// Server time returned by the `server_now` RPC; fails if the backend is
/// unreachable or misconfigured.
@riverpod
Future<DateTime> backendHealth(Ref ref) async {
  final client = ref.watch(supabaseClientProvider);
  final value = await client.rpc<String>('server_now');
  return DateTime.parse(value);
}

/// Small status line for development builds.
class BackendHealthIndicator extends ConsumerWidget {
  const BackendHealthIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(backendHealthProvider);
    return switch (health) {
      AsyncData(:final value) => Text('Backend OK · ${value.toLocal()}'),
      AsyncError(:final error) => Text(
        'Backend error: $error',
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      _ => const Text('Conectando al backend…'),
    };
  }
}
