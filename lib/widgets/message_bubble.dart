import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.mine,
    this.groupedWithNext = false,
    this.onRetry,
    this.senderName,
  });

  final Message message;
  final bool mine;
  final bool groupedWithNext;
  final VoidCallback? onRetry;

  /// Shown above received messages in group chats.
  final String? senderName;

  static String statusLabel(ReceiptStatus s) => switch (s) {
    ReceiptStatus.sending => 'sending',
    ReceiptStatus.failed => 'not sent, double tap to retry',
    ReceiptStatus.sent => 'sent',
    ReceiptStatus.delivered => 'delivered',
    ReceiptStatus.read => 'read',
  };

  @override
  Widget build(BuildContext context) {
    final c = context.pulse;
    final bg = mine ? c.sentBubble : c.receivedBubble;
    final fg = mine ? c.sentText : c.receivedText;
    const r = Radius.circular(Radii.bubble);
    const tight = Radius.circular(Radii.bubbleTight);
    final radius = BorderRadius.only(
      topLeft: r,
      topRight: r,
      bottomLeft: mine || !groupedWithNext ? r : tight,
      bottomRight: !mine || !groupedWithNext ? r : tight,
    );
    final failed = message.status == ReceiptStatus.failed;
    final time = DateFormat.jm().format(message.createdAt);

    return Semantics(
      container: true,
      label:
          '${mine ? 'You' : (senderName ?? 'Them')}: ${message.body}. $time'
          '${mine ? ', ${statusLabel(message.status)}' : ''}',
      button: failed,
      onTap: failed ? onRetry : null,
      excludeSemantics: true,
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: EdgeInsets.only(bottom: groupedWithNext ? 3 : Space.md),
          child: GestureDetector(
            onTap: failed ? onRetry : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width.clamp(0, 760) * 0.78,
              ),
              child: Container(
                constraints: const BoxConstraints(minHeight: Sizes.tap - 6),
                padding: const EdgeInsets.fromLTRB(14, 9, 12, 7),
                decoration: BoxDecoration(color: bg, borderRadius: radius),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (senderName != null && !mine)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            senderName!,
                            style: TextStyle(
                              color: c.accentText,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SelectableText(
                        message.body,
                        style: TextStyle(
                          color: fg,
                          fontSize: 15.5,
                          height: 1.35,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          failed ? 'Not sent · tap to retry' : time,
                          style: TextStyle(
                            color: failed
                                ? const Color(0xFFFFD0D0)
                                : fg.withValues(alpha: mine ? 0.85 : 0.7),
                            fontSize: 11.5,
                          ),
                        ),
                        if (mine && !failed) ...[
                          const SizedBox(width: Space.xs),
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
    final soft = Colors.white.withValues(alpha: 0.85);
    return switch (status) {
      ReceiptStatus.sending => Icon(Icons.schedule, size: 13, color: soft),
      ReceiptStatus.sent => Icon(Icons.check, size: 14, color: soft),
      ReceiptStatus.delivered => Icon(Icons.done_all, size: 14, color: soft),
      ReceiptStatus.read => Icon(Icons.done_all, size: 14, color: c.tickRead),
      ReceiptStatus.failed => const SizedBox.shrink(),
    };
  }
}

/// "Today" / "Yesterday" / "Mon 3 Mar" chip between days.
class DaySeparator extends StatelessWidget {
  const DaySeparator(this.day, {super.key});
  final DateTime day;

  static String label(DateTime d, [DateTime? now]) {
    now ??= DateTime.now();
    final diff = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat(d.year == now.year ? 'EEE d MMM' : 'd MMM y').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pulse;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.md,
            vertical: 5,
          ),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(Radii.card),
          ),
          child: Text(
            label(day),
            style: TextStyle(
              color: c.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
