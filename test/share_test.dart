import 'package:flutter_test/flutter_test.dart';

import 'package:medfile/core/flavor.dart';
import 'package:medfile/features/share/domain/share_link.dart';

void main() {
  test('el token va en el fragmento (#) de la página del ambiente correcto', () {
    expect(shareUrl(Flavor.dev.shareBaseUrl, 'abc'), 'https://medfile-dev.web.app/#abc');
    expect(Flavor.prod.shareBaseUrl, 'https://medfile-prod.web.app');
  });

  test('validación del enlace', () {
    expect(validateShare(const NewShareLink(categories: [], includeRecords: false, includeSensitive: false, hours: 24)),
        isNotNull);
    expect(
        validateShare(const NewShareLink(categories: ['all'], includeRecords: false, includeSensitive: false, hours: 24, pin: '12')),
        isNotNull);
    expect(
        validateShare(const NewShareLink(categories: [], includeRecords: true, includeSensitive: false, hours: 1, pin: '2468')),
        isNull);
  });

  test('un enlace está activo si no venció, no se revocó y le quedan usos', () {
    final now = DateTime(2026, 12, 2, 12);
    ShareLinkInfo l({bool revoked = false, int uses = 0, int hours = 1}) => ShareLinkInfo(
          id: 'x', expiresAt: now.add(Duration(hours: hours)), uses: uses, maxUses: 30, revoked: revoked,
          categories: const ['all'], includeRecords: true, hasPin: false);
    expect(l().isActive(now), isTrue);
    expect(l(revoked: true).isActive(now), isFalse);
    expect(l(uses: 30).isActive(now), isFalse);
    expect(l(hours: -1).isActive(now), isFalse);
  });
}
