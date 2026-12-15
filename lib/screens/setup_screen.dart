import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Shown when lib/config/env.dart still has placeholder values.
class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.bolt_rounded, size: 40, color: context.pulse.accent),
                const SizedBox(height: 16),
                Text(
                  'Connect Supabase',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Text(
                  'Add your project URL and anon key to lib/config/env.dart, '
                  'run supabase/schema.sql in the SQL editor, then restart the app.',
                  style: TextStyle(color: context.pulse.muted, height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
