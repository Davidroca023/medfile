import 'package:flutter_test/flutter_test.dart';
import 'package:medfile/features/integrations/domain/software_access.dart';

void main() {
  test('acepta el código con o sin guion, en minúsculas o la URL del QR', () {
    expect(normalizeSoftwareCode('bcdf-ghjk'), 'BCDF-GHJK');
    expect(normalizeSoftwareCode(' BCDFGHJK '), 'BCDF-GHJK');
    expect(normalizeSoftwareCode('https://medfile-dev.web.app/autorizar?code=BCDF-GHJK'), 'BCDF-GHJK');
    expect(normalizeSoftwareCode('AEIO-UUUU'), isNull); // vocales no existen en los códigos
    expect(normalizeSoftwareCode('BCD'), isNull);
  });

  test('muestra la entidad beneficiaria: nombre solo si está verificada (D26)', () {
    final verified = SoftwareOrganization.fromJson({'nit': '800197268-4', 'name': 'Clínica Ficticia', 'verified': true});
    final unknown = SoftwareOrganization.fromJson({'nit': '860002183-9', 'name': null, 'verified': false});
    expect(SoftwareOrganization.fromJson(null), isNull);
    expect(SoftwareAccess(consentId: 'c', clientName: 'Software Y', sections: const [], files: false, organization: verified).title,
        'Clínica Ficticia (verificada), con el software Software Y');
    expect(unknown!.label, 'Entidad con NIT 860002183-9 (sin verificar)');
    expect(const SoftwareAccess(consentId: 'c', clientName: 'Software Y', sections: [], files: false).title, 'Software Y');
  });

  test('describe en lenguaje sencillo qué se consultó', () {
    final e = AccessLogEntry(
        who: 'Software', kind: 'client', at: DateTime(2026, 12, 3), what: const ['Patient', 'Condition', 'Observation']);
    expect(e.whatLabel, 'Consultó: datos personales, diagnósticos, mediciones y laboratorio');
    expect(AccessLogEntry(who: 'x', kind: 'link', at: DateTime(2026), what: const []).whatLabel,
        'Abrió el enlace temporal');
  });
}
