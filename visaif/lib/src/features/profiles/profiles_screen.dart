import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:Visaif/src/features/profiles/profile_providers.dart';

class ProfilesScreen extends ConsumerWidget {
  const ProfilesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(profilesProvider);
    final activeId = ref.watch(activeProfileIdProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Visaif • Profiles')),
      body: ListView.builder(
        itemCount: profiles.length,
        itemBuilder: (context, i) {
          final p = profiles[i];
          final active = p.id == activeId;
          return ListTile(
            title: Text(p.displayName),
            subtitle: Text('${p.givenName} ${p.surname} • ${p.nationality}'),
            leading: Icon(active ? Icons.check_circle : Icons.person_outline),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => ref.read(profilesProvider.notifier).remove(p.id),
            ),
            onTap: () => ref.read(activeProfileIdProvider.notifier).state = p.id,
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/browser'),
        label: const Text('Open Browser'),
        icon: const Icon(Icons.language),
      ),
    );
  }
}
