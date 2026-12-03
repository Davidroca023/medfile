import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../auth/presentation/auth_providers.dart';
import '../../clinical/domain/clinical_record.dart';
import '../../clinical/presentation/clinical_providers.dart';
import '../../documents/domain/medical_document.dart';
import '../../documents/presentation/documents_providers.dart';
import '../../growth/domain/growth.dart';
import '../../growth/presentation/growth_providers.dart';
import '../../household/domain/household.dart';
import '../../labs/domain/lab.dart';
import '../../labs/presentation/lab_providers.dart';
import '../../symptoms/presentation/symptoms_page.dart' show symptomRepositoryProvider;
import '../domain/fhir_bundle.dart';
import '../domain/history_report.dart';

/// Datos de la persona leídos una vez (lectura única de cada colección).
/// Lee de los repositorios y no de los providers autoDispose, que se descartan si nadie los escucha.
typedef _HistoryData = (
  Map<RecordType, List<ClinicalRecord>>,
  List<Measurement>,
  List<LabSeries>,
  List<MedicalDocument>,
);

Future<_HistoryData> _loadData(WidgetRef ref, String pid) async {
  final clinical = ref.read(clinicalRepositoryProvider);
  return (
    {for (final t in RecordType.values) t: await clinical.watch(pid, t).first},
    await ref.read(growthRepositoryProvider).watch(pid).first,
    groupLabResults(await ref.read(labRepositoryProvider).watch(pid).first),
    await ref.read(documentRepositoryProvider).watchDocuments(pid).first,
  );
}

Future<HistoryReport> loadHistoryReport(WidgetRef ref, PersonSummary person) async {
  final (records, measurements, labs, documents) = await _loadData(ref, person.personId);
  return buildHistoryReport(
      person: person, records: records, measurements: measurements, labs: labs, documents: documents);
}
/// Dibuja el resumen como PDF (A4/carta, fuentes estándar).
Future<Uint8List> renderHistoryPdf(HistoryReport report) {
  final doc = pw.Document(title: 'Historia clínica - MedFile', creator: 'MedFile');
  final accent = PdfColor.fromHex('#00695C');
  pw.Widget text(String s, {pw.TextStyle? style}) => pw.Text(pdfSafe(s), style: style);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.letter.copyWith(
          marginLeft: 36, marginRight: 36, marginTop: 36, marginBottom: 36),
      theme: pw.ThemeData.withFont(base: pw.Font.helvetica(), bold: pw.Font.helveticaBold()),
      header: (ctx) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 8),
        decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: accent, width: 1.5))),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          text('Resumen de historia clínica', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: accent)),
          text(report.personName, style: const pw.TextStyle(fontSize: 11)),
        ]),
      ),
      footer: (ctx) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        text(
          'Generado con MedFile el ${fmtDate(report.generatedAt)}. Datos registrados por la familia; '
          'no reemplaza la historia clínica oficial ni la valoración médica.',
          style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
        ),
        text('${ctx.pageNumber}/${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8)),
      ]),
      build: (ctx) => [
        for (final s in report.sections) ...[
          pw.SizedBox(height: 14),
          text(s.title, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: accent)),
          pw.SizedBox(height: 4),
          if (s.rows.isEmpty)
            text(s.empty, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700))
          else
            pw.TableHelper.fromTextArray(
              headers: [for (final h in s.headers) pdfSafe(h)],
              data: [
                for (final r in s.rows) [for (final c in r) pdfSafe(c)],
              ],
              headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
              cellAlignment: pw.Alignment.centerLeft,
            ),
          if (s.note != null) ...[
            pw.SizedBox(height: 3),
            text(s.note!, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
          ],
        ],
      ],
    ),
  );
  return doc.save();
}

/// Genera el PDF en la caché privada de la app, abre "Compartir" y luego lo borra.
Future<void> exportAndShareHistory(WidgetRef ref, PersonSummary person) async {
  final report = await loadHistoryReport(ref, person);
  final bytes = await renderHistoryPdf(report);
  await _shareTemp(ref, 'MedFile_historia_${_stamp(report.generatedAt)}.pdf', bytes, 'application/pdf',
      'Resumen de historia clínica');
}

/// Exporta la historia en FHIR R4 (D21): archivo .json para sistemas de salud.
Future<void> exportAndShareFhir(WidgetRef ref, PersonSummary person) async {
  final now = DateTime.now();
  final bytes = await buildFhirJson(ref, person, now);
  await _shareTemp(ref, 'MedFile_historia_FHIR_${_stamp(now)}.json', bytes, 'application/fhir+json',
      'Historia clínica (FHIR)');
}

/// La historia de una persona como Bundle FHIR R4 en JSON (también lo usa "Descargar mis datos", D27).
Future<List<int>> buildFhirJson(WidgetRef ref, PersonSummary person, DateTime now) async {
  final (records, measurements, labs, documents) = await _loadData(ref, person.personId);
  final symptoms = await ref.read(symptomRepositoryProvider).watch(person.personId).first; // D26
  final bundle = buildFhirBundle(
      person: person, records: records, measurements: measurements, labs: labs, documents: documents,
      symptoms: symptoms, now: now);
  return utf8.encode(const JsonEncoder.withIndent('  ').convert(bundle));
}

/// Abre "Compartir" con un archivo ya creado en la caché privada y lo borra al terminar.
Future<void> shareAndDeleteFile(WidgetRef ref, File file, String mime, String subject) async {
  try {
    await ref.read(appLockProvider.notifier).withoutAutoLock(() => SharePlus.instance.share(ShareParams(
          files: [XFile(file.path, mimeType: mime)],
          subject: subject,
        )));
  } finally {
    if (await file.exists()) await file.delete();
  }
}

String _stamp(DateTime d) =>
    '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

Future<void> _shareTemp(WidgetRef ref, String name, List<int> bytes, String mime, String subject) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(bytes, flush: true);
  await shareAndDeleteFile(ref, file, mime, subject);
}