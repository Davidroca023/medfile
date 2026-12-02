import 'package:flutter_test/flutter_test.dart';

import 'package:medfile/features/documents/domain/document_catalog.dart';
import 'package:medfile/features/documents/domain/medical_document.dart';

MedicalDocument doc(String id, String title, String category,
        {String? subtype, String? institution, DateTime? deletedAt}) =>
    MedicalDocument(
      id: id,
      personId: 'p1',
      title: title,
      category: category,
      subtype: subtype,
      institution: institution,
      examDate: DateTime(2026, 1, 1),
      status: DocumentStatus.ready,
      files: const [],
      deletedAt: deletedAt,
    );

void main() {
  final docs = [
    doc('1', 'Hemograma de control', 'laboratorio', institution: 'Laboratorio Ficticio'),
    doc('2', 'Rx tórax', 'imagenes', subtype: 'Radiografía'),
    doc('3', 'Nota antigua', 'consulta', deletedAt: DateTime(2026, 11, 1)),
  ];

  group('filterDocuments', () {
    test('sin filtros muestra todo lo que no está en la papelera', () {
      expect(filterDocuments(docs).map((d) => d.id), ['1', '2']);
    });

    test('filtra por categoría', () {
      expect(filterDocuments(docs, category: 'imagenes').map((d) => d.id), ['2']);
    });

    test('busca sin importar mayúsculas ni tildes, también en subtipo e institución', () {
      expect(filterDocuments(docs, query: 'radiografia').map((d) => d.id), ['2']);
      expect(filterDocuments(docs, query: 'FICTICIO').map((d) => d.id), ['1']);
      expect(filterDocuments(docs, query: 'TÓRAX').map((d) => d.id), ['2']);
    });

    test('también busca en el contenido extraído del documento (Fase 3.1)', () {
      final withText = MedicalDocument(
        id: '9', personId: 'p1', title: 'Examen de sangre', category: 'laboratorio',
        examDate: DateTime(2026, 1, 1), status: DocumentStatus.ready, files: const [],
        searchText: 'hemoglobina 13.5 g/dl hematocrito 40 %');
      expect(filterDocuments([withText], query: 'Hemoglobina').map((d) => d.id), ['9']);
      expect(filterDocuments([withText], query: 'colesterol'), isEmpty);
    });

    test('la papelera solo muestra los borrados', () {
      expect(filterDocuments(docs, trash: true).map((d) => d.id), ['3']);
    });
  });

  group('catálogo', () {
    test('salud mental y patología/genética son de sensibilidad alta', () {
      expect(categoryById('salud_mental').sensitivity, Sensitivity.high);
      expect(categoryById('patologia_genetica').sensitivity, Sensitivity.high);
      expect(categoryById('laboratorio').sensitivity, Sensitivity.normal);
    });

    test('los identificadores son únicos y una categoría desconocida cae en "Otro"', () {
      final ids = documentCatalog.map((c) => c.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(categoryById('no-existe').id, 'otro');
    });
  });
}
