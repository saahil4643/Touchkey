import 'package:flutter/material.dart';
import '../models/game_profile.dart';
import '../services/profile_service.dart';

class ProfileScreen extends StatelessWidget {
  final ProfileService profileService;

  const ProfileScreen({
    super.key,
    required this.profileService,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: profileService,
      builder: (context, _) {
        final profiles = profileService.profiles;
        final activeId = profileService.activeProfile.id;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Game Profiles'),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _showCreateDialog(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('New Profile'),
          ),
          body: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: profiles.length,
            itemBuilder: (context, index) {
              final profile = profiles[index];
              final isActive = profile.id == activeId;
              return Card(
                color: const Color(0xFF151C28),
                margin: const EdgeInsets.symmetric(vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: isActive
                        ? const Color(0xFF00E5FF)
                        : Colors.white10,
                  ),
                ),
                child: ListTile(
                  leading: Icon(
                    isActive
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: isActive ? const Color(0xFF00E5FF) : Colors.white54,
                  ),
                  title: Text(
                    profile.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${profile.mappings.length} mappings'
                    '${profile.packageName.isNotEmpty ? ' • ${profile.packageName}' : ''}',
                  ),
                  onTap: () => profileService.setActiveProfile(profile.id),
                  trailing: PopupMenuButton<String>(
                    onSelected: (action) async {
                      if (action == 'edit') {
                        await _showEditDialog(context, profile);
                      } else if (action == 'delete') {
                        final ok = await profileService.deleteProfile(profile.id);
                        if (!ok && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('At least one profile must remain.'),
                            ),
                          );
                        }
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _showCreateDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final pkgCtrl = TextEditingController();
    var copyTemplate = true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Create Game Profile'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Game / Profile Name',
                  hintText: 'e.g. PUBG Mobile',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: pkgCtrl,
                decoration: const InputDecoration(
                  labelText: 'Android Package (optional)',
                  hintText: 'e.g. com.tencent.ig',
                ),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: copyTemplate,
                onChanged: (v) => setState(() => copyTemplate = v ?? true),
                title: const Text('Start with Free Fire default keys'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                await profileService.createProfile(
                  name: nameCtrl.text,
                  packageName: pkgCtrl.text,
                  copyFromFreeFire: copyTemplate,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditDialog(
    BuildContext context,
    GameProfile profile,
  ) async {
    final nameCtrl = TextEditingController(text: profile.name);
    final pkgCtrl = TextEditingController(text: profile.packageName);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Profile'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Profile Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: pkgCtrl,
              decoration: const InputDecoration(
                labelText: 'Android Package (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              await profileService.updateProfile(
                profile.copyWith(
                  name: nameCtrl.text.trim(),
                  packageName: pkgCtrl.text.trim(),
                ),
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
