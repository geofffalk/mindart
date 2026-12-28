import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/profiles.dart';
import '../services/therapy_service.dart';
import '../theme.dart';

/// Who's using the app (22 Nov 2026): each profile has its own calibration on the glasses and its own history here.
/// Usually one per phone; a shared phone can hold several, each with an optional 4-digit PIN.
class ProfilesScreen extends StatelessWidget {
  const ProfilesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pr = context.watch<Profiles>();
    final t = context.watch<TherapyService>();
    return Scaffold(
      appBar: AppBar(title: const Text('Who\'s using this')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(
              'The glasses keep each person\'s calibration and label their minutes. When this phone connects it tells '
              'the glasses who is wearing them. Without a phone they stay on the last person chosen.',
              style: TextStyle(color: AppColors.muted, fontSize: 13)),
        ),
        for (final p in pr.all)
          Card(
            color: AppColors.card,
            child: ListTile(
              leading: Icon(p.id == pr.active.id ? Icons.person : Icons.person_outline,
                  color: p.id == pr.active.id ? AppColors.accent : AppColors.muted),
              title: Text(p.name),
              subtitle: Text([
                if (p.id == pr.active.id) t.connected && t.glassesUserKnown ? 'active, wearing the glasses' : 'active',
                if (p.hasPin) 'PIN',
              ].join(' · ')),
              onTap: p.id == pr.active.id ? null : () => _switch(context, pr, p),
              trailing: PopupMenuButton<String>(
                onSelected: (v) => _menu(context, pr, p, v),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'rename', child: Text('Rename')),
                  PopupMenuItem(value: 'pin', child: Text(p.hasPin ? 'Change PIN' : 'Set a PIN')),
                  if (p.hasPin) const PopupMenuItem(value: 'nopin', child: Text('Remove PIN')),
                  if (pr.all.length > 1) const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: () => _add(context, pr), icon: const Icon(Icons.person_add), label: const Text('Add a person')),
      ]),
    );
  }

  Future<void> _switch(BuildContext context, Profiles pr, Profile p) async {
    if (p.hasPin) {
      final pin = await askPin(context, 'PIN for ${p.name}');
      if (pin == null) return;
      if (!pr.unlock(p.id, pin)) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wrong PIN')));
        return;
      }
    }
    await pr.switchTo(p.id);
    if (context.mounted) Navigator.pop(context);
  }

  Future<void> _add(BuildContext context, Profiles pr) async {
    final name = await askText(context, 'Name', '');
    if (name == null || name.trim().isEmpty) return;
    final p = await pr.add(name.trim());
    await pr.switchTo(p.id);
  }

  Future<void> _menu(BuildContext context, Profiles pr, Profile p, String v) async {
    // Changing another profile's settings needs its PIN
    if (!pr.isUnlocked(p.id)) {
      final pin = await askPin(context, 'PIN for ${p.name}');
      if (pin == null || !pr.unlock(p.id, pin)) return;
    }
    if (!context.mounted) return;
    switch (v) {
      case 'rename':
        final n = await askText(context, 'Name', p.name);
        if (n != null && n.trim().isNotEmpty) await pr.update(p.copyWith(name: n.trim()));
        break;
      case 'pin':
        final a = await askPin(context, 'New 4-digit PIN');
        if (a == null || !context.mounted) return;
        final b = await askPin(context, 'Again');
        if (b == a) {
          await pr.update(p.copyWith(pin: a));
        } else if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The PINs didn\'t match')));
        }
        break;
      case 'nopin':
        await pr.update(p.copyWith(clearPin: true));
        break;
      case 'delete':
        final ok = await showDialog<bool>(
          useRootNavigator: false, context: context,
          builder: (c) => AlertDialog(
            title: Text('Delete ${p.name}?'),
            content: const Text('Their history and reports on this phone are deleted. Their calibration on the glasses '
                'stays until another person needs the slot.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
              TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
            ],
          ),
        );
        if (ok == true) await pr.remove(p.id);
        break;
    }
  }
}

Future<String?> askText(BuildContext context, String title, String initial) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    useRootNavigator: false, context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true, maxLength: 15),
      actions: [TextButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('OK'))],
    ),
  );
}

Future<String?> askPin(BuildContext context, String title) {
  final c = TextEditingController();
  return showDialog<String>(
    useRootNavigator: false, context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        obscureText: true,
        keyboardType: TextInputType.number,
        maxLength: 4,
        onSubmitted: (v) => Navigator.pop(d, v),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('OK'))],
    ),
  );
}

/// Shows the main screen, or the PIN lock when the active profile has a PIN and isn't unlocked this session
class ProfileGate extends StatelessWidget {
  final Widget child;
  const ProfileGate({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final pr = context.watch<Profiles>();
    if (!pr.activeLocked) return child;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.lock_outline, size: 48, color: AppColors.accent),
              const SizedBox(height: 12),
              Text(pr.active.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () async {
                  final pin = await askPin(context, 'PIN');
                  if (pin != null && !pr.unlock(pr.active.id, pin) && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wrong PIN')));
                  }
                },
                child: const Text('Unlock'),
              ),
              TextButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfilesScreen())),
                child: const Text('Someone else'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
