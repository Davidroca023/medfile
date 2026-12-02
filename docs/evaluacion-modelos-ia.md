# MedFile — ¿Claude o una IA open source para leer documentos?

> **Fecha:** 2026-12-02 · **Estado:** análisis para decidir; no se ha cambiado código.
> Precios de lista consultados en la fecha indicada (cambian a menudo). Las cifras de costo por
> documento son **estimaciones** con supuestos explícitos; la calidad **no** está medida todavía
> (eso es el paso 3.5).

## 1. Supuestos

- Un documento típico (examen, fórmula, epicrisis corta) tras el OCR: ~**2.500 tokens** de texto
  + ~600 de instrucciones → **~3.000 tokens de entrada**.
- Salida estructurada: ~500 tokens, más el razonamiento interno del modelo cuando lo tiene
  (Claude Opus 5.5 piensa siempre; se estima ~1.500 tokens extra) → **0,5k a 2k tokens de salida**.
- Uso familiar: **20 documentos/mes**. Escala: **100.000 familias × 20 = 2 millones de documentos/mes**.

## 2. Opciones y costo estimado

| Opción | Precio de lista (entrada / salida por millón de tokens) | ≈ por documento | Familia (20/mes) | Escala (2 M/mes) |
|---|---|---|---|---|
| **Claude Opus 5.5** (actual en el código) | US$4 / US$20 | US$0,03–0,05 | US$0,60–1,00 | US$60.000–100.000 |
| **Claude Haiku 5.5** | US$0,10 / US$0,50 | ≈ US$0,001–0,002 | ≈ US$0,03 | ≈ US$2.000–3.000 |
| **Qwen3-32B** (open source, alojado en DeepInfra) | US$0,08 / US$0,28 | ≈ US$0,001 | ≈ US$0,02 | ≈ US$1.500–2.000 |
| **Gemma 3 27B** (open source, alojado) | US$0,08 / US$0,16 | ≈ US$0,0005–0,001 | ≈ US$0,02 | ≈ US$1.000–1.500 |
| **Open source autoalojado** (Cloud Run con GPU L4) | ≈ US$0,67/hora de GPU encendida | depende del volumen | **más caro**: arranques en frío de minutos y horas de GPU encendida aunque se lea 1 documento | puede bajar del alojado, pero con operación propia (modelo, actualizaciones, escalado, seguridad) |
| **Gemma 4 E2B en el teléfono** (open source, LiteRT-LM / AICore) | US$0 | US$0 | US$0 | US$0 |

**Lectura principal:** la diferencia grande es **Opus contra todo lo demás**. Entre **Claude Haiku 5.5**
y un modelo abierto alojado la diferencia es de **centavos al mes por familia** y de unos pocos miles
de dólares al mes a gran escala: del mismo orden.

## 3. Privacidad y cumplimiento (Ley 1581)

| Opción | ¿Salen datos del teléfono? | Encargado nuevo | Retención | Notas |
|---|---|---|---|---|
| Claude (Haiku u Opus) | Sí, texto seudonimizado | No: ya revisado (DPA incluido) | 30 días; ZDR por acuerdo | Términos ya analizados en `cumplimiento-ia-y-datos.md` |
| Proveedor de modelos abiertos (DeepInfra, Together…) | Sí | **Sí**: otro contrato, otra transmisión internacional (EE. UU.), otra revisión | DeepInfra: dice no guardar el contenido en inferencia en tiempo real. Together: retención cero por defecto en cuentas nuevas | Together reportó en 2026 una **fuga de prompts almacenados** (junio–julio) antes de cambiar su política: hay que pedir garantías por escrito |
| Autoalojado en nuestro Google Cloud | Sí, pero queda en nuestra nube (mismo encargado que Firebase) | No | La controlamos nosotros | Menos terceros, más trabajo de operación y seguridad |
| En el teléfono (Gemma) | **No** | No | No aplica | Máxima privacidad: **no hay transferencia internacional** para esta función |

## 4. Calidad (por medir en 3.5)

- No hay medición propia todavía. Los modelos abiertos pequeños suelen fallar más en tablas de
  laboratorio, unidades y rangos de referencia, y en español médico con errores de OCR.
- Gemma en el teléfono implica una descarga de ~2,6 GB (Gemma 4 E2B), memoria de ~1,7 GB y
  segundos o minutos por documento según el teléfono. Hay que medir si llena bien el formulario.
- El código ya está preparado para cambiar de modelo: la extracción recibe una función
  `CallModel`, así que probar otra opción no obliga a rehacer la app.

## 5. Recomendación

1. **Ya mismo:** cambiar el modelo por defecto de Claude Opus 5.5 a **Claude Haiku 5.5**. Baja el
   costo ~20–30 veces, queda al nivel de los modelos abiertos alojados y no agrega proveedores ni
   trabajo legal.
2. **En el 3.5 medir con los mismos documentos ficticios:** Haiku 5.5, Opus 5.5 (como techo de
   calidad), un modelo abierto alojado (Qwen3) y **Gemma en el teléfono**. Decidir con aciertos por
   campo, errores graves (valores o unidades equivocadas) y costo.
3. **Modelo abierto alojado por un tercero:** solo si la medición muestra una ventaja clara, porque
   ahorra poco frente a Haiku y suma un encargado más.
4. **Gemma en el teléfono:** es la opción open source que más vale la pena explorar, por privacidad
   (nada sale del teléfono) y no por costo. Si su calidad alcanza para casos simples (vacunas,
   fórmulas), puede ser la primera opción y Claude el respaldo.

## 6. Decisión y cómo cambiar de modelo o de IA (2026-12-02)

**Decisión del PO:** modelo por defecto **Claude Haiku 5.5**. Requisito: poder cambiar de modelo y
de proveedor de IA fácilmente.

**Cómo está construido** (`functions/src/ai/providers.ts`):
- La extracción solo conoce una función `CallModel(texto) → datos`. Cada proveedor la implementa.
- Proveedores incluidos: `anthropic` (Claude, aprobado) y `openai_compatible` (cualquier servidor con
  API compatible: vLLM/Ollama propio, DeepInfra, Together…; **no aprobado para datos reales**
  hasta que el PO lo apruebe y se firme el contrato con ese encargado).
- Un modelo en el teléfono (Gemma) se integraría en la app con la misma idea.

**Cambiar el modelo sin publicar de nuevo:** en la consola de Firebase → Firestore → crear o editar
el documento `config/ai` con los campos:
- `provider`: `"anthropic"`
- `model`: p. ej. `"claude-haiku-5-5"`, `"claude-sonnet-5-5"` u `"claude-opus-5-5"`
- `effort` (opcional): `"low"`, `"medium"` o `"high"`

Si el documento no existe se usa Claude Haiku 5.5. La app no puede leer ni escribir `config/`.

**Cambiar de proveedor:** agregar su clave a Secret Manager, enlazarla en `aiProvider()`
(`functions/src/index.ts`), agregarlo a `APPROVED_PROVIDERS` **solo con aprobación del PO**, publicar,
y poner `provider: "openai_compatible"`, `model` y `baseUrl` en `config/ai`.

## 7. Banco de pruebas (paso 3.5)

- 12 documentos **ficticios** en `functions/eval/casos.json` (hemograma, química, orina, fórmula,
  vacunas, epicrisis, OCR con errores, nota sin datos, alergias, perfil lipídico, orden médica,
  certificado de vacuna), cada uno con lo que se espera extraer.
- `functions/scripts/eval-extraction.mjs` corre un modelo sobre todos los casos y mide: elementos
  encontrados, campos correctos, **errores graves** (valor, unidad, dosis, fecha de vacuna o CIE-10
  equivocados), elementos **inventados**, tokens, **costo** y tiempo. Sin `--confirmar` solo estima el
  costo y no llama a ninguna API.
- Informe en `functions/eval/resultados/<fecha>_<modelo>.md`.

## Fuentes

- Precios de Claude: tabla de modelos de la documentación de Anthropic (consultada el 2026-12-02).
- [DeepInfra — precios](https://deepinfra.com/pricing) · [DeepInfra — privacidad de datos](https://docs.deepinfra.com/account/data-privacy)
- [Together AI — retención cero](https://docs.together.ai/docs/zero-data-retention) · [Together AI — incidente de seguridad 2026](https://www.together.ai/blog/security-event-prompt-leakage-for-requests-in-june-and-july-of-2026)
- [Cloud Run — precios (GPU)](https://cloud.google.com/run/pricing)
- [LiteRT-LM (Gemma en el dispositivo)](https://ai.google.dev/edge/litert-lm/overview) · [Gemma 4 E2B para LiteRT-LM](https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm)
