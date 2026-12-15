import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

String initialsOf(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.characters.first.toUpperCase();
  return (parts.first.characters.first + parts.last.characters.first)
      .toUpperCase();
}

class Avatar extends StatelessWidget {
  const Avatar({
    super.key,
    required this.name,
    this.size = 48,
    this.online,
    this.group = false,
  });
  final String name;
  final double size;
  final bool? online; // null = no dot
  final bool group; // group chats show a people icon instead of initials

  static const _hues = [239.0, 262.0, 199.0, 160.0, 25.0, 330.0, 45.0];

  @override
  Widget build(BuildContext context) {
    final hue = _hues[name.hashCode.abs() % _hues.length];
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = HSLColor.fromAHSL(1, hue, 0.55, dark ? 0.32 : 0.88).toColor();
    final fg = HSLColor.fromAHSL(1, hue, 0.6, dark ? 0.85 : 0.35).toColor();
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            CircleAvatar(
              radius: size / 2,
              backgroundColor: bg,
              child: group
                  ? Icon(Icons.group_rounded, color: fg, size: size * 0.5)
                  : Text(
                      initialsOf(name),
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        fontSize: size * 0.34,
                      ),
                    ),
            ),
            if (online != null)
              Positioned(
                right: -1,
                bottom: -1,
                child: Container(
                  width: size * 0.28,
                  height: size * 0.28,
                  decoration: BoxDecoration(
                    color: online! ? context.pulse.online : context.pulse.muted,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      width: 2,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
