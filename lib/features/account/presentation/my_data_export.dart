import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../auth/presentation/auth_providers.dart';
import '../../documents/domain/document_catalog.dart';
import '../../documents/presentation/documents_providers.dart';
import '../../export/presentation/export_pdf.dart';
import '../../household/domain/household.dart';
import '../../household/presentation/household_providers.dart';
import '../../integrations/presentation/software_page.dart' show softwareRepositoryProvider;
import '../../symptoms/presentation/symptoms_page.dart' show symptomRepositoryProvider;
import '../domain/my_data.dart';

/// Progreso para la pantalla: (paso actual, total, texto).
typedef ExportProgress = void Function(int done, int total, String label);

/// Historias que el usuario puede descargar: la propia y las que administra.
Future<List<PersonSummary>> exportablePeople(WidgetRef ref) async {
  final repo = ref.read(householdRepositoryProvider);
  final members = await ref.read(householdMembersProvider.future);
  final out = <PersonSummary>[];
  for (final m in members) {
    final p = await repo.watchPerson(m.personId).first;
    if (p != null && (p.isMe || p.canManage)) out.add(p);
  }
  return out;
}

/// Arma el .zip en la caché privada de la app, abre "Compartir" y lo borra (D27).
/// Los archivos se escriben uno a uno en el .zip para no tener todo en memoria.
Future<void> exportMyData(WidgetRef ref, {ExportProgress? onProgress}) async {
  final now = DateTime.now();
  final people = await exportablePeople(ref);
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/MedFile_mis_datos_${fileDate(now).replaceAll('-', '')}.zip');
  if (await file.exists()) await file.delete();
  final zip = ZipFileEncoder()..create(file.path);
  var sensitive = false;
  try {
    final folders = UniqueNames();
    final user = ref.read(authStateProvider).value;
    final members = await ref.read(householdMembersProvider.future);
    String nameOf(String uid) =>
        members.where((m) => m.uid == uid).map((m) => m.displayName).firstOrNull ?? 'Otra cuenta de MedFile';

    for (final (i, person) in people.indexed) {
      onProgress?.call(i, people.length, person.fullName);
      final folder = folders.take(safeFileName(person.fullName));

      zip.addArchiveFile(ArchiveFile.bytes('$folder/historia-fhir.json', await buildFhirJson(ref, person, now)));
      final report = await loadHistoryReport(ref, person);
      zip.addArchiveFile(ArchiveFile.bytes('$folder/resumen.pdf', await renderHistoryPdf(report)));

      // Documentos originales (los de la papelera no).
      final docs = await ref.read(documentRepositoryProvider).watchDocuments(person.personId).first;
      final docNames = UniqueNames();
      for (final d in docs.where((d) => !d.isDeleted)) {
        if (d.categoryInfo.sensitivity == Sensitivity.high) sensitive = true;
        for (final (n, f) in d.files.indexed) {
          final bytes = await ref.read(documentRepositoryProvider).download(f);
          final base = '${fileDate(d.examDate)}_${safeFileName(d.title, max: 40)}${d.files.length > 1 ? '_${n + 1}' : ''}';
          zip.addArchiveFile(ArchiveFile.bytes('$folder/documentos/${docNames.take('$base.${extensionFor(f.mimeType)}')}', bytes));
        }
      }

      // Notas de voz de los síntomas.
      final symptoms = await ref.read(symptomRepositoryProvider).watch(person.personId).first;
      final audioNames = UniqueNames();
      for (final s in symptoms.where((s) => s.audioPath != null)) {
        final bytes = await ref.read(symptomRepositoryProvider).downloadAudio(s.audioPath!);
        final name = audioNames.take('${fileDate(s.onset)}_${safeFileName(s.description, max: 40)}.m4a');
        zip.addArchiveFile(ArchiveFile.bytes('$folder/notas-de-voz/$name', bytes));
      }

      // Quién tiene acceso y quién consultó la historia.
      final grants = await ref.read(householdRepositoryProvider)
          .watchAccess(person.personId, onlyMine: !person.canManage).first;
      final access = <String, Object?>{
        'personas': [
          for (final g in grants)
            {
              'quien': g.granteeUid == user?.uid ? 'Tú' : nameOf(g.granteeUid),
              'rol': g.role,
              'base': g.basis,
              'vigente': g.active,
              'hasta': g.validUntil?.toIso8601String(),
            },
        ],
      };
      if (person.canShare) {
        final software = await ref.read(softwareRepositoryProvider).list(person.personId);
        final log = await ref.read(softwareRepositoryProvider).accessLog(person.personId);
        access['software'] = [
          for (final a in software) {'nombre': a.title, 'que': a.sectionsLabel, 'hasta': a.validUntil?.toIso8601String()},
        ];
        access['consultas'] = [
          for (final e in log) {'quien': e.who, 'que': e.whatLabel, 'cuando': e.at.toIso8601String()},
        ];
      }
      zip.addArchiveFile(ArchiveFile.string('$folder/accesos.json', const JsonEncoder.withIndent('  ').convert(access)));
    }

    onProgress?.call(people.length, people.length, 'Terminando');
    zip.addArchiveFile(ArchiveFile.string('cuenta.json', const JsonEncoder.withIndent('  ').convert({
      'generado': now.toIso8601String(),
      'correo': user?.email,
      'nombre': user?.displayName,
      'historias': [
        for (final p in people) {'nombre': p.fullName, 'nacimiento': p.birthDate, 'esMia': p.isMe, 'administro': p.canManage},
      ],
    })));
    zip.addArchiveFile(ArchiveFile.string('LEEME.txt',
        readmeText(generatedAt: now, people: [for (final p in people) p.fullName], includesSensitive: sensitive)));
    await zip.close();
  } catch (_) {
    // Si algo falla, no queda una copia a medias en el teléfono.
    try {
      await zip.close();
    } catch (_) {}
    if (await file.exists()) await file.delete();
    rethrow;
  }
  await shareAndDeleteFile(ref, file, 'application/zip', 'Mis datos de MedFile');
}
