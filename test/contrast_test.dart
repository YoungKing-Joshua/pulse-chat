import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/theme/app_theme.dart';

double _lum(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final l1 = _lum(a), l2 = _lum(b);
  final hi = l1 > l2 ? l1 : l2, lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  const lightBg = Color(0xFFFFFFFF), lightSurface = Color(0xFFF3F4F6);
  const darkBg = Color(0xFF0F1115), darkSurface = Color(0xFF1A1D24);

  for (final (name, c, bg, surface) in [
    ('light', PulseColors.light, lightBg, lightSurface),
    ('dark', PulseColors.dark, darkBg, darkSurface),
  ]) {
    group('$name contrast (WCAG AA)', () {
      test(
        'sent bubble text',
        () => expect(
          contrast(c.sentText, c.sentBubble),
          greaterThanOrEqualTo(4.5),
        ),
      );
      test(
        'received bubble text',
        () => expect(
          contrast(c.receivedText, c.receivedBubble),
          greaterThanOrEqualTo(4.5),
        ),
      );
      test(
        'muted text on page',
        () => expect(contrast(c.muted, bg), greaterThanOrEqualTo(4.5)),
      );
      test(
        'muted text on surface',
        () => expect(contrast(c.muted, surface), greaterThanOrEqualTo(4.5)),
      );
      test(
        'accent text on page',
        () => expect(contrast(c.accentText, bg), greaterThanOrEqualTo(4.5)),
      );
    });
  }
}
