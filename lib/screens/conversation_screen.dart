import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../models/models.dart';
import '../state/conversation_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/avatar.dart';
import '../widgets/composer.dart';
import '../widgets/message_bubble.dart';
import '../widgets/typing_indicator.dart';

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({
    super.key,
    required this.conversationId,
    required this.other,
  });
  final String conversationId;
  final Profile other;
  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  ConversationController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c ??= ConversationController(
      AppScope.of(context).service,
      widget.conversationId,
      widget.other,
    );
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c!;
    final me = AppScope.of(context).service.myId;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final status = c.otherTyping
            ? 'typing…'
            : (c.otherOnline ? 'Online' : 'Offline');
        final highlight = c.otherTyping || c.otherOnline;
        // Reversed list: index 0 is the newest message (sticks to the bottom).
        final msgs = c.messages.reversed.toList();
        final extra = c.otherTyping ? 1 : 0;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Row(
              children: [
                Avatar(
                  name: widget.other.name,
                  size: 38,
                  online: c.otherOnline,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.other.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        status,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: highlight
                              ? context.pulse.accent
                              : context.pulse.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          body: Column(
            children: [
              if (c.error != null)
                Container(
                  width: double.infinity,
                  color: context.pulse.muted.withValues(alpha: 0.12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Text(
                    c.error!,
                    style: TextStyle(
                      color: context.pulse.muted,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              Expanded(
                child: c.loading
                    ? const Center(child: CircularProgressIndicator())
                    : msgs.isEmpty && !c.otherTyping
                    ? Center(
                        child: Text(
                          'No messages yet. Say hi 👋',
                          style: TextStyle(color: context.pulse.muted),
                        ),
                      )
                    : ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                        itemCount: msgs.length + extra,
                        itemBuilder: (_, i) {
                          if (c.otherTyping && i == 0) {
                            return const Padding(
                              padding: EdgeInsets.only(bottom: 6),
                              child: TypingIndicator(),
                            );
                          }
                          final idx = i - extra;
                          final m = msgs[idx];
                          // msgs[idx - 1] is the next (newer) message on screen.
                          final newer = idx > 0 ? msgs[idx - 1] : null;
                          return MessageBubble(
                            message: m,
                            mine: m.senderId == me,
                            groupedWithNext:
                                newer != null &&
                                newer.senderId == m.senderId &&
                                newer.createdAt
                                        .difference(m.createdAt)
                                        .inMinutes <
                                    2,
                            onRetry: () => c.retry(m.id),
                          );
                        },
                      ),
              ),
              Composer(onSend: c.send, onChanged: c.notifyTyping),
            ],
          ),
        );
      },
    );
  }
}
