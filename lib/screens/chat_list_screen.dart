import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../models/models.dart';
import '../state/chat_list_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/avatar.dart';
import '../widgets/demo_badge.dart';
import '../widgets/time_format.dart';
import 'conversation_screen.dart';
import 'new_chat_screen.dart';

class ChatListScreen extends StatelessWidget {
  const ChatListScreen({super.key, required this.controller});
  final ChatListController controller;

  Future<void> _newChat(BuildContext context) async {
    final profile = await Navigator.of(
      context,
    ).push<Profile>(MaterialPageRoute(builder: (_) => const NewChatScreen()));
    if (profile == null || !context.mounted) return;
    final service = AppScope.of(context).backend;
    try {
      final id = await service.startChat(profile.id);
      if (!context.mounted) return;
      await _open(context, id, profile);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn’t start chat. Try again.')),
        );
      }
    }
  }

  Future<void> _open(
    BuildContext context,
    String conversationId,
    Profile other,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            ConversationScreen(conversationId: conversationId, other: other),
      ),
    );
    controller.refresh(); // unread badges changed
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('Chats'),
            if (scope.backend.isDemo) ...[
              const SizedBox(width: 10),
              const DemoBadge(),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Toggle theme',
            icon: Icon(
              dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
            onPressed: () => scope.theme.toggle(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _newChat(context),
        backgroundColor: context.pulse.accent,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: const Icon(Icons.edit_outlined),
      ),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextField(
                  onChanged: controller.setQuery,
                  decoration: const InputDecoration(
                    hintText: 'Search',
                    prefixIcon: Icon(Icons.search_rounded),
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              if (controller.error != null)
                Container(
                  width: double.infinity,
                  color: context.pulse.muted.withValues(alpha: 0.12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          controller.error!,
                          style: TextStyle(
                            color: context.pulse.muted,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: controller.refresh,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              Expanded(child: _body(context)),
            ],
          );
        },
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (controller.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final items = controller.visible;
    if (items.isEmpty) {
      final searching = controller.query.trim().isNotEmpty;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            searching
                ? 'No chats match “${controller.query.trim()}”.'
                : 'No conversations yet.\nTap the pencil to start one.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.pulse.muted, height: 1.5),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView.builder(
        itemCount: items.length,
        itemBuilder: (context, i) => _ChatTile(
          chat: items[i],
          myId: AppScope.of(context).backend.myId,
          onTap: () => _open(
            context,
            items[i].conversationId,
            Profile(
              id: items[i].otherId,
              name: items[i].otherName,
              isGuest: items[i].otherIsGuest,
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({
    required this.chat,
    required this.myId,
    required this.onTap,
  });
  final ChatSummary chat;
  final String myId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pulse;
    final unread = chat.unread > 0;
    final preview = chat.lastBody == null
        ? 'Say hello 👋'
        : (chat.lastSender == myId ? 'You: ${chat.lastBody}' : chat.lastBody!);
    return Semantics(
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      label:
          '${chat.otherName}. ${chat.unread > 0 ? '${chat.unread} unread. ' : ''}'
          '$preview. ${listTime(chat.lastAt)}',
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Avatar(name: chat.otherName, size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            chat.otherName,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        if (chat.otherIsGuest) ...[
                          const SizedBox(width: 6),
                          Text(
                            'guest',
                            style: TextStyle(color: c.muted, fontSize: 11),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: unread
                            ? Theme.of(context).colorScheme.onSurface
                            : c.muted,
                        fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    listTime(chat.lastAt),
                    style: TextStyle(
                      color: unread ? c.accentText : c.muted,
                      fontSize: 12,
                      fontWeight: unread ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (unread)
                    Container(
                      constraints: const BoxConstraints(minWidth: 22),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: c.accent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${chat.unread}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  else
                    const SizedBox(height: 22),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
