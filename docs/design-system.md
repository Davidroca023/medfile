# Sistema de diseño MyHealth — guía de uso

Guía corta para escribir pantallas con el sistema de diseño (Fase 3, decisión D31 en `arquitectura.md`).
Todo vive en `lib/core/design/` y se importa con una sola línea:

```dart
import '../../../core/design/design.dart';
```

Para ver todos los componentes en el teléfono: compilación dev, menú ⋮ de Inicio → **Galería de diseño (dev)**.
Ahí se puede cambiar entre claro y oscuro y subir el texto hasta el 200 %.

## Reglas

1. **Nada escrito a mano.** Ni `Colors.x`, ni `Color(0x…)`, ni `fontSize`, ni `Icons.x` en las pantallas.
   La prueba `test/design_guard_test.dart` falla si aparece alguno.
2. **El texto va en tinta.** Cobalto para acciones y enlaces; coral solo para acentos y avisos, siempre con
   texto en tinta encima (el blanco sobre coral no cumple contraste).
3. **El color nunca va solo.** Un estado lleva texto ("Grave", "Vence pronto") y, si ayuda, un icono.
4. **Objetivos táctiles de 48 dp.** Los botones del tema ya lo cumplen; un `InkWell` propio también debe.
5. **Todo lo que se toca o se anuncia tiene etiqueta.** Iconos sueltos con `semanticLabel`, avatares y
   decoraciones con `ExcludeSemantics`.

## Qué usar para cada caso

| Necesito… | Uso |
|---|---|
| Un color de fondo, texto o borde | `Theme.of(context).colorScheme` (`primary`, `onSurface`, `onSurfaceVariant`, `outlineVariant`…) |
| Éxito, alerta, error o información | `AppStatusColors.of(context).success` (`.color`, `.onColor`, `.container`, `.onContainer`) |
| El color de una persona | `PersonAvatar(name:, colorIndex:)` o `PersonColors.forIndex(i)` / `forId(id)` |
| Un tamaño de letra | `Theme.of(context).textTheme` (`titleLarge` pantalla, `titleMedium` tarjeta, `bodyMedium` texto, `bodySmall` nota, `labelSmall` ejes de gráficas) |
| Márgenes y separaciones | `AppSpacing` (`xs` 4, `sm` 8, `md` 12, `lg` 16, `xl` 24, `xxl` 32; `screen` = margen lateral) |
| Esquinas | `AppRadii` (`sm` 8, `md` 12, `lg` 16, `xl` 24, `full`) |
| Un icono | `Symbols.nombre` de `package:material_symbols_icons/symbols.dart` (Outlined; `fill: 1` para el estado activo) |

## Componentes

| Componente | Para qué |
|---|---|
| `AppButton` | Botón `primary`, `secondary`, `text` o `destructive`, con `icon`, `busy` (evita repetir la acción) y `expand` |
| `AppTextField` | Campo con `required` ("*" visual y "Obligatorio" al lector), ayuda y error |
| `InlineError` | Mensaje de error en un formulario; se anuncia al aparecer |
| `PersonCard` / `PersonAvatar` | Persona con iniciales en su color, contexto y etiquetas; `selected` en selectores |
| `RecordTile` | Fila de registro clínico, síntoma o documento (candado si es sensible, clip si tiene adjunto) |
| `ProposalCard` | Dato propuesto por la IA o importado, con Confirmar, Corregir y Descartar |
| `StatusChip` | Estado corto con tono `success`, `warning`, `error`, `info` o `neutral` |
| `AiSuggestBadge` | Marca "IA sugiere" para un dato sin confirmar |
| `SectionHeader` | Título de sección con acción opcional ("Ver todo") |
| `EmptyState`, `ErrorState`, `LoadingState` | Pantalla sin datos, con error o cargando |
| `AsyncView` | Muestra un `AsyncValue` con los tres estados anteriores |
| `showAppBottomSheet` | Hoja inferior con título, asa y margen para el teclado |
| `showConfirmDialog` | Confirmación sí/no; `destructive: true` pinta el botón en rojo |
| `showAppDatePicker` | Selector de fecha en español con límites |
| `AppNavigationBar` | Barra inferior con el "+" central (Inicio, Salud, +, Documentos, Por revisar) |

## Agregar un componente

1. Crea el archivo en `lib/core/design/components/` y expórtalo en `design.dart`.
2. Toma colores, textos y medidas solo del tema y de `tokens.dart`.
3. Ponle `Semantics` (etiqueta, `button`, `header` o `liveRegion` según el caso) y 48 dp si se toca.
4. Escribe su prueba en `test/design_components_test.dart` y agrégalo a la lista de "Texto grande y modo oscuro".
5. Muéstralo en la galería (`gallery_page.dart`).

## Agregar o cambiar un color

Cámbialo solo en `tokens.dart`, en claro y en oscuro. `test/design_tokens_test.dart` comprueba que cada par
texto/fondo tenga contraste AA (4.5:1); si un color nuevo se usa para texto, agrega su par a la prueba.
