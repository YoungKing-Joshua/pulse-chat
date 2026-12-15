import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.mine,
    this.groupedWithNext = false,
    this.onRetry,
  });

  final Message message;
  final bool mine;
  final bool groupedWithNext;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.pulse;
    final bg = mine ? c.sentBubble : c.receivedBubble;
    final fg = mine ? c.sentText : c.receivedText;
    const r = Radius.circular(20);
    const tight = Radius.circular(6);
    final radius = BorderRadius.only(
      topLeft: r,
      topRight: r,
      bottomLeft: mine || !groupedWithNext ? r : tight,
      bottomRight: !mine || !groupedWithNext ? r : tight,
    );
    final failed = message.status == ReceiptStatus.failed;

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(bottom: groupedWithNext ? 3 : 10),
        child: GestureDetector(
          onTap: failed ? onRetry : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.78,
            ),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 9, 12, 7),
              decoration: BoxDecoration(color: bg, borderRadius: radius),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      message.body,
                      style: TextStyle(color: fg, fontSize: 15.5, height: 1.3),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        failed
                            ? 'Not sent · tap to retry'
                            : DateFormat.jm().format(message.createdAt),
                        style: TextStyle(
                          color: failed
                              ? Colors.redAccent.shade100
                              : fg.withValues(alpha: 0.65),
                          fontSize: 11,
                        ),
                      ),
                      if (mine && !failed) ...[
                        const SizedBox(width: 4),
                        _Ticks(message.status),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Ticks extends StatelessWidget {
  const _Ticks(this.status);
  final ReceiptStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.pulse;
    switch (status) {
      case ReceiptStatus.sending:
        return const Icon(Icons.schedule, size: 13, color: Colors.white70);
      case ReceiptStatus.sent:
        return const Icon(Icons.check, size: 14, color: Colors.white70);
      case ReceiptStatus.delivered:
        return const Icon(Icons.done_all, size: 14, color: Colors.white70);
      case ReceiptStatus.read:
        return Icon(Icons.done_all, size: 14, color: c.tickRead);
      case ReceiptStatus.failed:
        return const SizedBox.shrink();
    }
  }
}
