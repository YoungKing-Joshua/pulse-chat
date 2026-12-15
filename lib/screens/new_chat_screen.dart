import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../widgets/avatar.dart';

/// Pick a person to chat with. Pops with the chosen [Profile].
class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});
  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  List<Profile> _people = const [];
  bool _loading = true;
  String? _error;
  Timer? _debounce;
  String _query = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading && _people.isEmpty) _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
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
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Couldn’t load people.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New chat')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              autofocus: true,
              onChanged: (v) {
                _query = v;
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 300), _load);
              },
              decoration: const InputDecoration(
                hintText: 'Search by name',
                prefixIcon: Icon(Icons.search_rounded),
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _error!,
                          style: TextStyle(color: context.pulse.muted),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() => _loading = true);
                            _load();
                          },
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  )
                : _people.isEmpty
                ? Center(
                    child: Text(
                      'Nobody found.',
                      style: TextStyle(color: context.pulse.muted),
                    ),
                  )
                : ListView.builder(
                    itemCount: _people.length,
                    itemBuilder: (_, i) {
                      final p = _people[i];
                      return ListTile(
                        leading: Avatar(name: p.name),
                        title: Text(
                          p.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: p.isGuest
                            ? Text(
                                'Guest',
                                style: TextStyle(color: context.pulse.muted),
                              )
                            : null,
                        onTap: () => Navigator.of(context).pop(p),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
