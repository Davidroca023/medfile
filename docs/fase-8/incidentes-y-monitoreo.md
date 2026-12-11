# Respuesta a incidentes y monitoreo (Fase 8.7)

> Plan corto para el equipo de `[APP]` (hoy, el PO). ⚖️ Los plazos legales los confirma el abogado.
> Las alertas de la sección 4 crean recursos en la nube: se configuran con tu aprobación, primero en
> `medfile-dev`.

## 1. Qué es un incidente

| Tipo | Ejemplos | Gravedad |
|---|---|---|
| **Fuga o acceso indebido** | Alguien ve datos de otra familia; una regla mal publicada; un enlace del médico que sigue abriendo tras revocarlo; cuenta de administrador comprometida; datos de salud en un log | **Crítica** |
| **Pérdida de datos** | Documentos o registros borrados por error del servidor | Alta |
| **Caída** | No se puede entrar, subir o abrir enlaces durante más de 1 hora | Media |
| **Costo inesperado** | Alerta de presupuesto, uso de IA fuera de lo normal | Media |
| **Error de la app** | Muchos cierres en una versión nueva | Media o baja |

## 2. Qué hacer (en orden)

1. **Contener** (primera hora). Según el caso:
   - Regla o función con error → volver a publicar la versión anterior desde `main`
     (`git checkout <commit bueno>` y `firebase.cmd deploy --only firestore,storage` o `--only functions:<nombre>`).
   - Abuso de un enlace o de un software → revocarlo desde la app o desde el portal.
   - Cuenta comprometida → deshabilitar el usuario en Authentication; si es administrador, borrar
     su `admins/{uid}`.
   - Clave filtrada (Resend o Anthropic) → rotarla: `firebase.cmd functions:secrets:set ...` y
     volver a publicar las funciones; revocar la anterior en el proveedor.
   - Costo → apagar la función que lo causa (`AI_EXTRACTION=off` o `MAIL_ENABLED=off` y publicar).
2. **Preservar evidencia** sin copiar datos médicos: fecha y hora, funciones o reglas afectadas,
   identificadores (no nombres), `accessLog`, `adminActions`, `deletionLog` y los registros de Cloud
   Logging (que no tienen datos médicos, D40).
3. **Evaluar** a quién afectó: qué personas, qué tipo de dato, si incluye menores o documentos
   sensibles, y desde cuándo.
4. **Avisar** (sección 3).
5. **Corregir** con un PR que incluya la prueba que lo habría detectado (reglas en el emulador,
   funciones o app), y publicarlo.
6. **Cerrar**: registrar el incidente en `docs/incidentes/AAAA-MM-DD.md` (sin datos médicos ni
   nombres) con causa, impacto, acciones y lo que se cambia para que no vuelva a pasar.

## 3. A quién avisar y en qué plazo

| A quién | Cuándo | Cómo |
|---|---|---|
| PO / responsable del tratamiento | De inmediato | Teléfono o mensaje |
| **Superintendencia de Industria y Comercio** | En los **15 días hábiles** siguientes a detectar un incidente de seguridad con datos personales ⚖️ (reporte de novedades en el Registro Nacional de Bases de Datos; si no aplica el RNBD, confirmar el canal) | Sitio de la SIC |
| **Titulares afectados** | Tan pronto se conozca el alcance, sin esperar al reporte a la SIC ⚖️ | Correo a la cuenta y aviso en la app; texto claro, sin tecnicismos: qué pasó, qué datos, qué hicimos, qué pueden hacer |
| Encargados (Google, Resend, Anthropic) | Si el incidente viene de ellos o los involucra | Canales de soporte de cada uno |
| Software médico conectado | Si se usó su acceso | Contacto registrado en el portal |

Referencias: [instructivo de la SIC sobre incidentes](https://sigi.sic.gov.co/SIGI/files/mod_documentos/documentos/PD01-I01/versiones//PD01-I01_V2_copia_no_controlada.pdf)
y [Circular Externa 001 de 2016 (RNBD)](https://normograma.dian.gov.co/dian/compilacion/docs/circular_superindustria_0001_2016.htm).

## 4. Monitoreo y alertas (sin datos médicos)

Todas mandan correo al PO. Ninguna incluye contenido: solo nombre de la función, conteos o tipo de error.

| Alerta | Dónde se configura | Umbral sugerido |
|---|---|---|
| Presupuesto | Facturación → Presupuestos (lista de producción, paso 1) | 50 %, 90 %, 100 % |
| Nuevos cierres o aumento de cierres | Crashlytics → Alertas (velocidad y problemas nuevos) | Por defecto de Crashlytics |
| Errores en funciones | Cloud Monitoring → política sobre `cloudfunctions.googleapis.com/function/execution_count` con estado ≠ ok | > 10 en 5 min |
| Solicitudes rechazadas por App Check | App Check → Métricas (revisión semanal) | Subida brusca |
| Límite de solicitudes (429) | Cloud Logging, métrica basada en registros sobre respuestas 429 de `fhirApi` y `openShareLink` | > 50 en 10 min |
| Uso de IA | Portal → IA y costos (D36), cuando la IA esté activa | Familias en el límite diario |

Revisión semanal (10 minutos): Crashlytics, métricas de App Check, tablero de IA y costos,
y que la copia de seguridad del lunes exista.

## 5. Simulacro en dev (para hacer juntos)

Con datos ficticios en `medfile-dev`:

1. **Enlace abusado**: crear un enlace al médico, abrirlo, revocarlo y comprobar que deja de abrir y
   que el acceso quedó en el registro.
2. **Clave filtrada**: rotar `MAIL_API_KEY` en dev, publicar y enviar una invitación de prueba.
3. **Regla mala**: en el emulador, cambiar una regla para abrir una colección y ver que
   `isolation.test.js` falla (sin publicarla).
4. **Restaurar**: restaurar la última copia de seguridad semanal de dev en una base de datos nueva
   (no en `(default)`), revisar que tenga los datos y borrarla.
   ```
   gcloud firestore backups list --project=medfile-dev
   gcloud firestore databases restore --project=medfile-dev --source-backup=<ruta> --destination-database=restauracion-prueba
   gcloud firestore databases delete --project=medfile-dev --database=restauracion-prueba
   ```
5. **Alerta**: provocar un error controlado en una función de dev y ver que llega el correo.
6. Anotar cuánto tardó cada paso y qué faltó en este plan.
