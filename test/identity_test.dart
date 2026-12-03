// Identidad (Fase 6.3, D25). Solo datos ficticios.
import 'package:flutter_test/flutter_test.dart';
import 'package:medfile/features/export/domain/fhir_bundle.dart';
import 'package:medfile/features/household/domain/household.dart';
import 'package:medfile/features/identity/domain/identity_check.dart';

void main() {
  group('documento de identidad', () {
    test('valida el número como las reglas: 3 a 20 letras o números', () {
      expect(IdDocument.validate('52000111'), isNull);
      expect(IdDocument.validate('AB12345'), isNull);
      expect(IdDocument.validate('12'), isNotNull);
      expect(IdDocument.validate('52.000.111'), isNotNull);
      expect(IdDocument.validate('520 001'), isNotNull);
    });

    test('lee de Firestore y descarta valores inválidos', () {
      final d = IdDocument.fromJson({'type': 'CC', 'number': '52000111'});
      expect(d?.type, IdType.CC);
      expect(d?.toJson(), {'type': 'CC', 'number': '52000111'});
      expect(IdDocument.fromJson({'type': 'XX', 'number': '1'}), isNull);
      expect(IdDocument.fromJson(null), isNull);
    });

    test('solo cédula, cédula de extranjería, pasaporte y PPT sirven para verificar a un adulto', () {
      expect(IdType.values.where((t) => t.adult), [IdType.CC, IdType.CE, IdType.PA, IdType.PPT]);
    });

    test('viaja en FHIR como Patient.identifier', () {
      final b = buildFhirBundle(
        person: const PersonSummary(
          personId: 'p1',
          fullName: 'Ana Ficticia',
          birthDate: '2016-03-10',
          idDocument: IdDocument(type: IdType.TI, number: '1100222333'),
        ),
        records: const {},
        measurements: const [],
        labs: const [],
        documents: const [],
        newId: () => 'x',
      );
      final patient = ((b['entry']! as List).first as Map)['resource'] as Map;
      expect(patient['identifier'], [
        {
          'use': 'official',
          'type': {
            'coding': [
              {'system': 'http://terminology.hl7.org/CodeSystem/v2-0203', 'code': 'NI'},
            ],
            'text': 'Tarjeta de identidad',
          },
          'value': '1100222333',
        },
      ]);
    });
  });

  group('NIT', () {
    test('dígito de verificación (algoritmo DIAN)', () {
      expect(nitCheckDigit('800197268'), 4);
      expect(validNit('800.197.268-4'), isTrue);
      expect(validNit('800197268-5'), isFalse);
      expect(validNit('abc'), isFalse);
    });
  });

  group('estado de verificación', () {
    test('etiquetas', () {
      expect(IdentityCheck.none.label, 'Sin verificar');
      expect(const IdentityCheck(status: IdentityStatus.pending).label, 'En revisión');
      expect(const IdentityCheck(status: IdentityStatus.approved, level: 2).verified, isTrue);
      expect(const IdentityCheck(status: IdentityStatus.rejected, rejectReason: 'mismatch').label, 'No aprobada');
    });
  });
}
