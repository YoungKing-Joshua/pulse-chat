import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/avatar.dart';

/// Name a group and pick 2+ people. Creates it and pops `(conversationId, title)`.
class NewGroupScreen extends StatefulWidget {
  const NewGroupScreen({super.key});
  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  final _title = TextEditingController();
  final _selected = <String, Profile>{};
  List<Profile> _people = const [];
  bool _loading = true;
  bool _creating = false;
  String? _error;
  String _query = '';
  Timer? _debounce;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading && _people.isEmpty && _error == null) _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _title.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await AppScope.of(context).backend.searchProfiles(_query);
      if (!mounted) return;
      setState(() {
        _people = r;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Couldn’t load people.';
      });
    }
  }

  bool get _canCreate =>
      !_creating && _title.text.trim().isNotEmpty && _selected.length >= 2;

  Future<void> _create() async {
    final title = _title.text.trim();
    setState(() => _creating = true);
    try {
      final id = await AppScope.of(context).backend
          .createGroup(title, _selected.keys.toList());
      if (mounted) Navigator.of(context).pop((id, title));
    } catch (_) {
      if (!mounted) return;
      setState(() => _creating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn’t create the group. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pulse;
    return Scaffold(
      appBar: AppBar(
        title: const Text('New group'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: Space.sm),
            child: TextButton(
              onPressed: _canCreate ? _create : null,
              child: _creating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Create'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 4, Space.lg, Space.sm),
            child: TextField(
              controller: _title,
              maxLength: 60,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Group name',
                counterText: '',
                prefixIcon: Icon(Icons.group_outlined),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
            child: TextField(
              onChanged: (v) {
                _query = v;
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 300), _load);
              },
              decoration: const InputDecoration(
                hintText: 'Search people',
                prefixIcon: Icon(Icons.search_rounded),
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _selected.length < 2
                      ? 'Pick at least 2 people (${_selected.length} selected)'
                      : '${_selected.length} people selected',
                  style: TextStyle(color: c.muted, fontSize: 13),
                ),
              ),
            ),
          ),
          Expanded(child: _list(context)),
        ],
      ),
    );
  }

  Widget _list(BuildContext context) {
    final c = context.pulse;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: TextStyle(color: c.muted)),
            TextButton(
              onPressed: () {
                setState(() => _loading = true);
                _load();
              },
              child: const Text('Try again'),
            ),
          ],
        ),
      );
    }
    if (_people.isEmpty) {
      return Center(
        child: Text('Nobody found.', style: TextStyle(color: c.muted)),
      );
    }
    return ListView.builder(
      itemCount: _people.length,
      itemBuilder: (_, i) {
        final p = _people[i];
        final on = _selected.containsKey(p.id);
        return CheckboxListTile(
          value: on,
          activeColor: c.accent,
          controlAffinity: ListTileControlAffinity.trailing,
          secondary: Avatar(name: p.name),
          title: Text(
            p.name,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: p.isGuest
              ? Text('Guest', style: TextStyle(color: c.muted))
              : null,
          onChanged: (v) => setState(() {
            v == true ? _selected[p.id] = p : _selected.remove(p.id);
          }),
        );
      },
    );
  }
}
