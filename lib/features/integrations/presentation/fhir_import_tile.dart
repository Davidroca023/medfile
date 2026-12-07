import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../ai/domain/ai_proposal.dart';
import '../../ai/presentation/review_page.dart' show proposalsRepositoryProvider;
import '../../household/domain/household.dart';
import '../domain/fhir_import.dart';

/// "Importar archivo FHIR" (D26): lee el archivo en el teléfono y deja cada dato en "Por revisar".
class FhirImportTile extends ConsumerStatefulWidget {
  const FhirImportTile({super.key, required this.person});
  final PersonSummary person;

  @override
  ConsumerState<FhirImportTile> createState() => _FhirImportTileState();
}

class _FhirImportTileState extends ConsumerState<FhirImportTile> {
  bool _busy = false;

  void _say(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _import() async {
    setState(() => _busy = true);
    try {
      final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['json']);
      if (file == null) return;
      final size = await file.length();
      if (size != null && size > maxImportBytes) {
        _say('El archivo supera 5 MB. Pide a la clínica uno más corto.');
        return;
      }
      final name = file.name;
      final FhirImportResult result;
      try {
        result = parseFhirForImport(jsonDecode(utf8.decode(await file.readAsBytes())));
      } on FormatException {
        _say('El archivo no es un JSON válido.');
        return;
      } on FhirImportException catch (e) {
        _say(e.message);
        return;
      }
      if (!mounted) return;
      if (result.items.isEmpty) {
        _say('No encontramos alergias, medicamentos, diagnósticos, vacunas ni laboratorios en ese archivo.');
        return;
      }
      final ok = await showDialog<bool>(context: context, builder: (_) => _Summary(result: result, person: widget.person));
      if (ok != true) return;
      final n = await ref.read(proposalsRepositoryProvider).addImported(widget.person.personId, result, name);
      if (!mounted) return;
      _say('$n datos quedaron en "Por revisar". Confirma solo los correctos.');
      context.push('/persona/${widget.person.personId}/por-revisar');
    } catch (e) {
      // Solo el tipo de error, nunca el contenido del archivo (invariante 4).
      debugPrint('Importar FHIR falló: ${e.runtimeType}');
      _say('No se pudo importar (${e.runtimeType}).');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
        leading: const Icon(Symbols.file_download),
        title: const Text('Importar archivo FHIR'),
        subtitle: const Text('El que te entregue una clínica o laboratorio. Revisas cada dato antes de guardarlo.'),
        trailing: _busy
            ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Symbols.chevron_right),
        onTap: _busy ? null : _import,
      );
}

class _Summary extends StatelessWidget {
  const _Summary({required this.result, required this.person});
  final FhirImportResult result;
  final PersonSummary person;

  @override
  Widget build(BuildContext context) {
    final counts = <ProposalType, int>{};
    for (final i in result.items) {
      counts[i.type] = (counts[i.type] ?? 0) + 1;
    }
    final skipped = result.skipped.values.fold(0, (a, b) => a + b);
    return AlertDialog(
      title: const Text('¿Importar este archivo?'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (result.patientName != null) ...[
          Text('El archivo es de: ${result.patientName}', style: Theme.of(context).textTheme.titleSmall),
          Text('Verifica que sea ${person.fullName}.'),
          const SizedBox(height: 12),
        ],
        for (final e in counts.entries) Text('• ${e.key.label}: ${e.value}'),
        if (skipped > 0) ...[
          const SizedBox(height: 8),
          Text('$skipped datos de otros tipos no se importan.', style: Theme.of(context).textTheme.bodySmall),
        ],
        const SizedBox(height: 12),
        const Text('Nada se guarda en la historia hasta que lo confirmes en "Por revisar".'),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Importar para revisar')),
      ],
    );
  }
}
