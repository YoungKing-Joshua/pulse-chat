import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../models/models.dart';
import '../state/conversation_controller.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/avatar.dart';
import '../widgets/composer.dart';
import '../widgets/message_bubble.dart';
import '../widgets/typing_indicator.dart';

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({
    super.key,
    required this.conversationId,
    required this.title,
    this.isGroup = false,
  });
  final String conversationId;

  /// Partner's name (direct) or group title.
  final String title;
  final bool isGroup;
  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  ConversationController? _c;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadOlder);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c ??= ConversationController(
      AppScope.of(context).backend,
      widget.conversationId,
      title: widget.title,
      isGroup: widget.isGroup,
    );
  }

  /// The list is reversed, so "near the top of history" = near maxScrollExtent.
  void _maybeLoadOlder() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
      _c?.loadOlder();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _c?.dispose();
    super.dispose();
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final c = _c!;
    final me = AppScope.of(context).backend.myId;
    final pulse = context.pulse;

    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final status = c.statusText;
        final highlight = c.otherTyping || c.otherOnline;
        // Reversed list: index 0 is the newest message (sticks to the bottom).
        final msgs = c.messages.reversed.toList();
        final extra = c.otherTyping ? 1 : 0;
        final tail = c.loadingOlder ? 1 : 0; // spinner at the very top

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Semantics(
              container: true,
              label: '${widget.title}, $status',
              excludeSemantics: true,
              child: Row(
                children: [
                  Avatar(
                    name: widget.title,
                    size: 38,
                    group: widget.isGroup,
                    online: widget.isGroup ? null : c.otherOnline,
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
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
                            color: highlight ? pulse.accentText : pulse.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          body: Column(
            children: [
              if (c.error != null)
                Semantics(
                  liveRegion: true,
                  child: Container(
                    width: double.infinity,
                    color: pulse.muted.withValues(alpha: 0.12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.lg,
                      vertical: 6,
                    ),
                    child: Text(
                      c.error!,
                      style: TextStyle(color: pulse.muted, fontSize: 12.5),
                    ),
                  ),
                ),
              Expanded(child: _messages(context, c, msgs, extra, tail, me)),
              Composer(onSend: c.send, onChanged: c.notifyTyping),
            ],
          ),
        );
      },
    );
  }

  Widget _messages(
    BuildContext context,
    ConversationController c,
    List<Message> msgs,
    int extra,
    int tail,
    String me,
  ) {
    final pulse = context.pulse;
    if (c.loading) {
      return Center(
        child: Semantics(
          label: 'Loading messages',
          child: CircularProgressIndicator(),
        ),
      );
    }
    if (msgs.isEmpty && !c.otherTyping) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.xxl),
          child: Text(
            'No messages yet.\nSay hi to ${widget.title} 👋',
            textAlign: TextAlign.center,
            style: TextStyle(color: pulse.muted, height: 1.5),
          ),
        ),
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Sizes.maxContentWidth),
        child: ListView.builder(
          controller: _scroll,
          reverse: true,
          padding: const EdgeInsets.fromLTRB(14, Space.md, 14, Space.sm),
          itemCount: msgs.length + extra + tail,
          itemBuilder: (_, i) {
            if (c.otherTyping && i == 0) {
              return Semantics(
                label: c.statusText,
                child: const Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: TypingIndicator(),
                ),
              );
            }
            final idx = i - extra;
            if (idx >= msgs.length) {
              return const Padding(
                padding: EdgeInsets.all(Space.lg),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ),
              );
            }
            final m = msgs[idx];
            // msgs[idx - 1] is the next (newer) message on screen,
            // msgs[idx + 1] the previous (older) one.
            final newer = idx > 0 ? msgs[idx - 1] : null;
            final older = idx + 1 < msgs.length ? msgs[idx + 1] : null;
            // Without an older message we only know it's a day start once all history is loaded.
            final showSeparator = older == null
                ? !c.hasOlder
                : !_sameDay(older.createdAt, m.createdAt);
            final bubble = MessageBubble(
              message: m,
              mine: m.senderId == me,
              // Group chats: name the sender at the start of each run.
              senderName:
                  widget.isGroup &&
                      m.senderId != me &&
                      (older == null || older.senderId != m.senderId)
                  ? c.nameOf(m.senderId)
                  : null,
              groupedWithNext:
                  newer != null &&
                  newer.senderId == m.senderId &&
                  _sameDay(newer.createdAt, m.createdAt) &&
                  newer.createdAt.difference(m.createdAt).inMinutes < 2,
              onRetry: () => c.retry(m.id),
            );
            // Oldest-first visually: separator sits above its first message.
            if (!showSeparator) return bubble;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [DaySeparator(m.createdAt), bubble],
            );
          },
        ),
      ),
    );
  }
}
