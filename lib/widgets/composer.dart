import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';

class Composer extends StatefulWidget {
  const Composer({super.key, required this.onSend, this.onChanged});
  final void Function(String text) onSend;
  final VoidCallback? onChanged;
  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final _ctrl = TextEditingController();
  late final FocusNode _focus = FocusNode(onKeyEvent: _onKey);

  /// Enter sends; Shift+Enter inserts a newline (desktop / web keyboards).
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyDownEvent &&
        e.logicalKey == LogicalKeyboardKey.enter &&
        !HardwareKeyboard.instance.isShiftPressed) {
      _send();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _send() {
    final t = _ctrl.text.trim();
    if (t.isEmpty) return;
    widget.onSend(t);
    _ctrl.clear();
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Semantics(
                textField: true,
                label: 'Message',
                child: TextField(
                  controller: _ctrl,
                  focusNode: _focus,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 4000,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => widget.onChanged?.call(),
                  decoration: const InputDecoration(
                    hintText: 'Message',
                    counterText: '',
                  ),
                ),
              ),
            ),
            const SizedBox(width: Space.sm),
            ListenableBuilder(
              listenable: _ctrl,
              builder: (context, _) {
                final enabled = _ctrl.text.trim().isNotEmpty;
                return Semantics(
                  button: true,
                  enabled: enabled,
                  label: 'Send message',
                  excludeSemantics: true,
                  child: Tooltip(
                    message: 'Send',
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 150),
                      opacity: enabled ? 1 : 0.5,
                      child: Material(
                        color: context.pulse.accent,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: enabled ? _send : null,
                          child: const SizedBox(
                            width: 48,
                            height: 48,
                            child: Icon(
                              Icons.arrow_upward_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
