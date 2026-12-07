import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../auth/presentation/auth_providers.dart';
import '../../household/presentation/household_providers.dart';
import '../data/firebase_symptom_repository.dart';
import '../domain/symptom.dart';
import '../../../core/design/components/app_date_picker.dart';
import '../../../core/design/components/confirm_dialog.dart';
import '../../../core/design/components/async_view.dart';
import '../../../core/design/components/record_tile.dart';
import '../../../core/design/components/inline_error.dart';

final symptomRepositoryProvider = Provider<SymptomRepository>((ref) => FirebaseSymptomRepository());

final symptomsProvider = StreamProvider.autoDispose.family<List<Symptom>, String>((ref, personId) {
  if (ref.watch(currentUidProvider) == null) return Stream.value(const []);
  return ref.watch(symptomRepositoryProvider).watch(personId);
});

String _fmt(DateTime d) => '${d.day}/${d.month}/${d.year}';

/// Síntomas de una persona, con nota de voz opcional (Fase 2.4).
class SymptomsPage extends ConsumerWidget {
  const SymptomsPage({super.key, required this.personId});
  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider(personId)).value;
    final symptoms = ref.watch(symptomsProvider(personId));
    return Scaffold(
      appBar: AppBar(title: Text('Síntomas${person == null ? '' : ' · ${person.fullName}'}')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showNewSymptomSheet(context, personId),
        icon: const Icon(Symbols.add),
        label: const Text('Registrar síntoma'),
      ),
      body: AsyncView(
        value: symptoms,
        errorMessage: 'No se pudieron cargar los síntomas.',
        onRetry: () => ref.invalidate(symptomsProvider(personId)),
        isEmpty: (list) => list.isEmpty,
        emptyMessage: 'Aún no hay síntomas registrados.',
        data: (list) => ListView(
                padding: const EdgeInsets.only(bottom: 96),
                children: [
                  for (final s in list) _SymptomTile(personId: personId, symptom: s),
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Ante señales de alarma (dificultad para respirar, fiebre muy alta, '
                        'convulsiones, decaimiento marcado) acude a urgencias. MedFile no reemplaza a un médico.'),
                  ),
                ],
              ),
      ),
    );
  }
}

class _SymptomTile extends ConsumerStatefulWidget {
  const _SymptomTile({required this.personId, required this.symptom});
  final String personId;
  final Symptom symptom;

  @override
  ConsumerState<_SymptomTile> createState() => _SymptomTileState();
}

class _SymptomTileState extends ConsumerState<_SymptomTile> {
  AudioPlayer? _player;
  bool _loadingAudio = false;
  bool _playing = false;

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    if (_playing) {
      await _player?.stop();
      setState(() => _playing = false);
      return;
    }
    setState(() => _loadingAudio = true);
    try {
      // Se reproduce desde memoria; no se guarda en el teléfono.
      final bytes = await ref.read(symptomRepositoryProvider).downloadAudio(widget.symptom.audioPath!);
      _player ??= AudioPlayer()..onPlayerComplete.listen((_) => mounted ? setState(() => _playing = false) : null);
      await _player!.play(BytesSource(bytes, mimeType: 'audio/mp4'));
      setState(() => _playing = true);
    } on SymptomException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _loadingAudio = false);
    }
  }

  Future<void> _menu(String action) async {
    final repo = ref.read(symptomRepositoryProvider);
    try {
      if (action == 'end') {
        await repo.markEnded(widget.personId, widget.symptom.id, DateTime.now());
      } else if (action == 'delete') {
        final ok = await showConfirmDialog(
          context,
          title: '¿Eliminar este síntoma?',
          message: 'También se eliminará su nota de voz.',
          confirmLabel: 'Eliminar',
          destructive: true,
        );
        if (ok) await repo.delete(widget.personId, widget.symptom);
      }
    } on SymptomException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.symptom;
    return RecordTile(
      icon: Symbols.sick,
      leading: s.audioPath == null
          ? null
          : IconButton(
              tooltip: _playing ? 'Detener' : 'Escuchar nota de voz',
              icon: _loadingAudio
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(_playing ? Symbols.stop_circle : Symbols.play_circle),
              onPressed: _loadingAudio ? null : _togglePlay,
            ),
      title: s.description.isEmpty ? 'Nota de voz' : s.description,
      statusLabel: s.severity.label,
      subtitleParts: [
        'desde ${_fmt(s.onset)}',
        s.ongoing ? 'en curso' : 'hasta ${_fmt(s.endDate!)}',
        if (s.audioSeconds != null) '🎤 ${s.audioSeconds} s',
      ],
      trailing: PopupMenuButton<String>(
        onSelected: _menu,
        itemBuilder: (_) => [
          if (s.ongoing) const PopupMenuItem(value: 'end', child: Text('Marcar como terminado hoy')),
          const PopupMenuItem(value: 'delete', child: Text('Eliminar')),
        ],
      ),
    );
  }
}

/// Abre el formulario de síntoma (también desde el botón + de la barra, Fase 4).
Future<void> showNewSymptomSheet(BuildContext context, String personId) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _NewSymptomSheet(personId: personId),
    );

class _NewSymptomSheet extends ConsumerStatefulWidget {
  const _NewSymptomSheet({required this.personId});
  final String personId;

  @override
  ConsumerState<_NewSymptomSheet> createState() => _NewSymptomSheetState();
}

class _NewSymptomSheetState extends ConsumerState<_NewSymptomSheet> {
  final _description = TextEditingController();
  final _recorder = AudioRecorder();
  Severity _severity = Severity.mild;
  DateTime _onset = DateTime.now();
  String? _audioFile;
  int _seconds = 0;
  bool _recording = false;
  Timer? _timer;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    _description.dispose();
    _deleteTemp();
    super.dispose();
  }

  void _deleteTemp() {
    final f = _audioFile;
    if (f != null) {
      File(f).delete().catchError((_) => File(f));
    }
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      await _recorder.stop();
      _timer?.cancel();
      setState(() => _recording = false);
      return;
    }
    if (!await ref.read(appLockProvider.notifier).withoutAutoLock(_recorder.hasPermission)) {
      setState(() => _error = 'Sin permiso de micrófono. Actívalo en los ajustes del teléfono.');
      return;
    }
    _deleteTemp();
    // Carpeta temporal privada de la app (no la galería ni el almacenamiento compartido).
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/sintoma_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000), path: path);
    setState(() {
      _audioFile = path;
      _recording = true;
      _seconds = 0;
      _error = null;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) async {
      setState(() => _seconds++);
      if (_seconds >= maxAudioSeconds) await _toggleRecording();
    });
  }

  Future<void> _save() async {
    if (_recording) await _toggleRecording();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final audio = _audioFile == null ? null : await File(_audioFile!).readAsBytes();
      await ref.read(symptomRepositoryProvider).add(
            widget.personId,
            NewSymptom(
              description: _description.text,
              severity: _severity,
              onset: _onset,
              audio: audio,
              audioSeconds: audio == null ? null : _seconds,
            ),
          );
      if (mounted) Navigator.pop(context);
    } on SymptomException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Registrar síntoma', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _description,
              maxLines: 3,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: '¿Qué siente?',
                hintText: 'p. ej. dolor de garganta y fiebre de 38 °C',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<Severity>(
              segments: [for (final s in Severity.values) ButtonSegment(value: s, label: Text(s.label))],
              selected: {_severity},
              onSelectionChanged: (v) => setState(() => _severity = v.first),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Symbols.event),
              label: Text('Empezó: ${_fmt(_onset)}'),
              onPressed: () async {
                final d = await showAppDatePicker(context, initialDate: _onset, yearsBack: 5);
                if (d != null) setState(() => _onset = d);
              },
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : _toggleRecording,
              icon: Icon(_recording ? Symbols.stop : Symbols.mic_none),
              label: Text(_recording
                  ? 'Detener grabación ($_seconds s / $maxAudioSeconds s)'
                  : _audioFile == null
                      ? 'Grabar nota de voz (opcional)'
                      : 'Volver a grabar (nota de $_seconds s)'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              InlineError(_error!),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}
