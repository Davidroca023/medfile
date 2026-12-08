import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medfile/core/design/components/app_date_picker.dart';
import 'package:medfile/core/design/components/async_view.dart';
import 'package:medfile/core/design/components/confirm_dialog.dart';

Widget app(Widget child) => MaterialApp(home: Scaffold(body: child));

/// Botón que abre el diálogo y guarda el resultado.
class _Opener extends StatelessWidget {
  const _Opener(this.open);
  final Future<void> Function(BuildContext) open;
  @override
  Widget build(BuildContext context) => Center(
    child: ElevatedButton(onPressed: () => open(context), child: const Text('Abrir')),
  );
}

void main() {
  group('showConfirmDialog', () {
    Future<bool?> run(WidgetTester tester, {bool destructive = false, String? message = 'Mensaje'}) async {
      bool? result;
      await tester.pumpWidget(
        app(
          _Opener((ctx) async {
            result = await showConfirmDialog(
              ctx,
              title: '¿Eliminar esto?',
              message: message,
              confirmLabel: 'Eliminar',
              destructive: destructive,
            );
          }),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('muestra título, mensaje y botones; confirmar devuelve true', (tester) async {
      bool? result;
      await tester.pumpWidget(
        app(
          _Opener((ctx) async {
            result = await showConfirmDialog(
              ctx,
              title: '¿Eliminar esto?',
              message: 'Mensaje',
              confirmLabel: 'Eliminar',
            );
          }),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('¿Eliminar esto?'), findsOneWidget);
      expect(find.text('Mensaje'), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(find.text('¿Eliminar esto?'), findsNothing);
    });

    testWidgets('cancelar o tocar fuera devuelve false', (tester) async {
      bool? result;
      await tester.pumpWidget(
        app(
          _Opener((ctx) async {
            result = await showConfirmDialog(ctx, title: 'T', confirmLabel: 'Sí', cancelLabel: 'No, gracias');
          }),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No, gracias'));
      await tester.pumpAndSettle();
      expect(result, isFalse);

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5)); // fuera del diálogo
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets('accesibilidad: el diálogo se anuncia con su título y la acción destructiva lo avisa', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await run(tester, destructive: true);
      expect(find.bySemanticsLabel('¿Eliminar esto?'), findsWidgets);
      final button = tester.getSemantics(find.widgetWithText(FilledButton, 'Eliminar'));
      expect(button.getSemanticsData().hint, 'Esta acción borra o quita algo');
      handle.dispose();
    });

    testWidgets('sin mensaje: solo título y botones', (tester) async {
      await run(tester, message: null);
      expect(find.byType(SingleChildScrollView), findsNothing);
      expect(find.text('Eliminar'), findsOneWidget);
    });
  });

  group('showAppDatePicker', () {
    testWidgets('no permite fechas futuras por defecto y respeta los años hacia atrás', (tester) async {
      await tester.pumpWidget(
        app(
          _Opener((ctx) async {
            await showAppDatePicker(
              ctx,
              initialDate: DateTime.now().add(const Duration(days: 400)),
              yearsBack: 5,
            );
          }),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      final dialog = tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
      final now = DateTime.now();
      expect(dialog.firstDate, DateTime(now.year - 5));
      expect(DateUtils.isSameDay(dialog.lastDate, now), isTrue);
      // Una fecha inicial fuera de rango se ajusta en vez de fallar.
      expect(DateUtils.isSameDay(dialog.initialDate, now), isTrue);
    });

    testWidgets('con yearsAhead permite fechas futuras y muestra el texto de ayuda', (tester) async {
      await tester.pumpWidget(
        app(
          _Opener((ctx) async {
            await showAppDatePicker(ctx, yearsAhead: 5, helpText: 'Fecha de aplicación');
          }),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      final dialog = tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
      expect(dialog.lastDate, DateTime(DateTime.now().year + 5));
      expect(dialog.firstDate, DateTime(DateTime.now().year - 110));
      expect(find.text('Fecha de aplicación'), findsOneWidget);
    });
  });

  group('AppDateField', () {
    testWidgets('muestra la fecha, abre el calendario y se puede quitar', (tester) async {
      var picks = 0;
      var cleared = false;
      await tester.pumpWidget(
        app(
          AppDateField(
            label: 'Fecha del examen',
            value: DateTime(2026, 3, 9),
            required: true,
            onPick: () => picks++,
            onClear: () => cleared = true,
          ),
        ),
      );
      expect(find.text('9/3/2026'), findsOneWidget);
      expect(find.bySemanticsLabel('Fecha del examen: 9/3/2026'), findsOneWidget);
      await tester.tap(find.text('9/3/2026'));
      expect(picks, 1);
      await tester.tap(find.byTooltip('Quitar fecha'));
      expect(cleared, isTrue);
    });

    testWidgets('sin fecha muestra la invitación a elegir', (tester) async {
      await tester.pumpWidget(app(AppDateField(label: 'Fecha', value: null, onPick: () {})));
      expect(find.bySemanticsLabel('Fecha: sin fecha'), findsOneWidget);
      expect(find.byTooltip('Quitar fecha'), findsNothing);
    });
  });

  group('AsyncView', () {
    Widget view(AsyncValue<List<int>> v, {VoidCallback? onRetry}) => app(
      AsyncView<List<int>>(
        value: v,
        errorMessage: 'No se pudieron cargar los datos.',
        onRetry: onRetry,
        isEmpty: (l) => l.isEmpty,
        emptyMessage: 'Aún no hay datos.',
        data: (l) => Text('${l.length} datos'),
      ),
    );

    testWidgets('cargando: indicador con etiqueta accesible', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(view(const AsyncValue.loading()));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.bySemanticsLabel('Cargando'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('datos y vacío', (tester) async {
      await tester.pumpWidget(view(const AsyncValue.data([1, 2])));
      expect(find.text('2 datos'), findsOneWidget);
      await tester.pumpWidget(view(const AsyncValue.data([])));
      expect(find.text('Aún no hay datos.'), findsOneWidget);
    });

    testWidgets('error: mensaje en español, sin detalles técnicos, y Reintentar si aplica', (tester) async {
      var retried = 0;
      await tester.pumpWidget(
        view(AsyncValue.error(StateError('detalle interno'), StackTrace.empty), onRetry: () => retried++),
      );
      expect(find.text('No se pudieron cargar los datos.'), findsOneWidget);
      expect(find.textContaining('detalle interno'), findsNothing);
      await tester.tap(find.text('Reintentar'));
      expect(retried, 1);

      await tester.pumpWidget(view(AsyncValue.error(StateError('x'), StackTrace.empty)));
      expect(find.text('Reintentar'), findsNothing);
    });

    testWidgets('estado vacío propio y mensaje de error por tipo', (tester) async {
      await tester.pumpWidget(
        app(
          AsyncView<List<int>>(
            value: const AsyncValue.data([]),
            errorMessage: 'x',
            isEmpty: (l) => l.isEmpty,
            empty: () => const Text('Vacío propio'),
            data: (_) => const Text('datos'),
          ),
        ),
      );
      expect(find.text('Vacío propio'), findsOneWidget);
      await tester.pumpWidget(
        app(
          AsyncView<int>(
            value: AsyncValue.error(ArgumentError('x'), StackTrace.empty),
            errorMessage: 'genérico',
            errorMessageFor: (e) => 'No se pudo cargar (${e.runtimeType}).',
            data: (_) => const Text('datos'),
          ),
        ),
      );
      expect(find.text('No se pudo cargar (ArgumentError).'), findsOneWidget);
    });
  });
}
