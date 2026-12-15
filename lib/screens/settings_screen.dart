import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/avatar.dart';
import '../widgets/demo_badge.dart';

const appVersion = '1.0.0';

/// Profile, appearance, account and about. Works with any backend.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Profile? _me;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_me == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final p = await AppScope.of(context).backend.fetchMyProfile();
      if (mounted) setState(() => _me = p);
    } catch (_) {
      if (mounted) setState(() => _error = 'Couldn’t load your profile.');
    }
  }

  Future<void> _rename() async {
    final backend = AppScope.of(context).backend;
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(initial: _me?.name ?? ''),
    );
    if (name == null || name == _me?.name || !mounted) return;
    try {
      await backend.updateDisplayName(name);
      if (!mounted) return;
      setState(
        () => _me = Profile(id: _me!.id, name: name, isGuest: _me!.isGuest),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn’t save your name. Try again.')),
      );
    }
  }

  Future<void> _signOut() async {
    final scope = AppScope.of(context);
    final guest = scope.auth.isGuest;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: Text(
          guest
              ? 'Guest accounts can’t be recovered. If you sign out, you lose access to these chats.'
              : 'You can sign back in any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (ok == true) await scope.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final c = context.pulse;
    final auth = scope.auth;
    final name = _me?.name ?? (auth.isGuest ? 'Guest' : (auth.email ?? 'You'));
    final subtitle = auth.isGuest
        ? 'Guest session'
        : (auth.email ?? 'Signed in');

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(Space.lg + 4),
        children: [
          Row(
            children: [
              Text(
                'Settings',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              if (scope.backend.isDemo) ...[
                const SizedBox(width: Space.md),
                const DemoBadge(),
              ],
            ],
          ),
          const SizedBox(height: Space.xl),
          Semantics(
            container: true,
            label: 'Profile: $name, $subtitle',
            child: Row(
              children: [
                Avatar(name: name, size: 64),
                const SizedBox(width: Space.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(subtitle, style: TextStyle(color: c.muted)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit display name',
                  onPressed: _me == null ? null : _rename,
                  icon: const Icon(Icons.edit_outlined),
                ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Text(_error!, style: TextStyle(color: c.muted)),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => _error = null);
                      _load();
                    },
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          const _SectionLabel('Appearance'),
          ListenableBuilder(
            listenable: scope.theme,
            builder: (context, _) => SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text('System'),
                    icon: Icon(Icons.brightness_auto_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    label: Text('Light'),
                    icon: Icon(Icons.light_mode_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text('Dark'),
                    icon: Icon(Icons.dark_mode_outlined),
                  ),
                ],
                selected: {scope.theme.mode},
                onSelectionChanged: (s) => scope.theme.setMode(s.first),
              ),
            ),
          ),
          const _SectionLabel('Account'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: Sizes.tap,
            leading: const Icon(Icons.logout_rounded),
            title: const Text('Sign out'),
            onTap: _signOut,
          ),
          const _SectionLabel('About'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: Sizes.tap,
            leading: const Icon(Icons.bolt_rounded),
            title: const Text('Pulse'),
            subtitle: Text(
              'Version $appVersion · Flutter + Supabase realtime chat'
              '${scope.backend.isDemo ? ' · running in demo mode' : ''}',
              style: TextStyle(color: c.muted),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: Sizes.tap,
            leading: const Icon(Icons.description_outlined),
            title: const Text('Open-source licenses'),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Pulse',
              applicationVersion: appVersion,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.xl, bottom: Space.sm),
    child: Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: context.pulse.muted,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    ),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial});
  final String initial;
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _ctrl = TextEditingController(text: widget.initial);
  String? _error;

  void _save() {
    final v = _ctrl.text.trim();
    if (v.isEmpty) {
      setState(() => _error = 'Enter a name.');
    } else if (v.length > 40) {
      setState(() => _error = 'Keep it under 40 characters.');
    } else {
      Navigator.pop(context, v);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Display name'),
    content: TextField(
      controller: _ctrl,
      autofocus: true,
      maxLength: 40,
      textCapitalization: TextCapitalization.words,
      onSubmitted: (_) => _save(),
      decoration: InputDecoration(hintText: 'Your name', errorText: _error),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}
