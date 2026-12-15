import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Small pill shown when the app runs on the in-memory demo backend.
class DemoBadge extends StatelessWidget {
  const DemoBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pulse;
    return Semantics(
      label: 'Demo mode: data is not saved',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: c.accent.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'Demo',
          style: TextStyle(
            color: c.accentText,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }
}
