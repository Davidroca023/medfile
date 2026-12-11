# Trazabilidad: requisito → prueba (Fase 8.2)

Cada historia del backlog del roadmap con la prueba que demuestra que está cumplida. Todas las
pruebas automáticas corren en CI (`.github/workflows/ci.yml`) en cada push a `main` y en cada PR.
Actualizado: 2026-12-11.

Estados: **Automática** (corre en CI) · **Manual** (la haces tú en el teléfono o el portal) ·
**Pendiente** (espera una decisión o un recurso).

| Req. | Historia (resumen) | Prueba que lo valida | Estado |
|---|---|---|---|
| R01, R02 | Barra inferior y vista por persona | `test/app_flows_test.dart` (flujos 1–5), `test/shell_test.dart` (barra, hoja +, detalle encima de la barra) | Automática |
| R03 | Enlaces viejos abren la pantalla correcta | `test/shell_test.dart` (rutas `/persona/:pid/...` dentro y fuera de la barra), `test/widget_test.dart` (`resolveRedirect`) | Automática |
| R04 | Severidad con las mismas palabras | `test/symptoms_test.dart` (valor guardado `severe` se lee como Grave), `test/clinical_test.dart` | Automática |
| R05 | Laboratorio a mano | `test/lab_form_test.dart`, `test/labs_test.dart` | Automática |
| R06 | Componentes compartidos | `test/design_components_test.dart`, `test/shared_widgets_test.dart` | Automática |
| R07 | Tema con tokens | `test/design_tokens_test.dart` (contraste AA), `test/design_guard_test.dart` (sin colores, tamaños ni iconos a mano) | Automática |
| R08 | Texto grande y lector de pantalla | `test/design_components_test.dart` (200 % en claro y oscuro, semántica); TalkBack en el teléfono | Automática + Manual |
| R09, R10 | Inicio con lo urgente; nuevo diseño sin perder funciones | `test/home_panel_test.dart`, `test/health_summary_test.dart`, `test/health_page_test.dart`, `test/family_views_test.dart`, `test/paging_test.dart`; lista de pruebas de la Fase 4 | Automática + Manual |
| R11, R12 | Portal con bandeja y registro de acciones | `test/admin_portal_test.dart`; `functions/test/identity.test.ts` (registro sin nombres); `firebase/test/firestore.test.js` (solo el administrador lee `adminActions`) | Automática; publicación pendiente (5.4) |
| R13 | Consentimiento de IA por separado | `functions/test/extract.test.ts` (con la IA apagada no se llama al modelo ni se registra uso) | Automática |
| R14 | La IA propone y nada se guarda sin confirmar | `functions/test/extract.test.ts` (propuestas `pending`, texto seudonimizado), `test/review_page_test.dart` | Automática; IA real pendiente (cuenta de Anthropic) |
| R15 | Uso y costo de IA por día | `functions/test/extract.test.ts` (tokens, costo, límite diario), `test/admin_portal_test.dart` (sumas y tablero), reglas de `aiUsageDaily` | Automática |
| R16, R17 | Voz y resumen para el médico | — | Pendiente (6.5, cuenta de Anthropic) |
| R18 | Familia nueva empieza sola | `test/onboarding_test.dart` (tres pasos, redirección, sin huella en el primer uso); prueba con 3 personas | Automática + Manual |
| R19 | Una familia no ve datos de otra | `firebase/test/isolation.test.js` (todas las colecciones y Storage) | Automática |
| R20 | Cuotas en el servidor | IA: `functions/test/extract.test.ts` (límite diario). Archivos, documentos y personas: — | Parcial; resto pendiente (7.5) |
| R21 | Pruebas en CI | CI con tres trabajos: app Flutter, reglas y Cloud Functions | Automática |
| R22 | Pendientes de seguridad | Sin datos médicos: `functions/test/privacy-guard.test.ts`, `test/privacy_guard_test.dart` (D40). App Check obligatorio por defecto: `functions/test/app-check.test.ts` (D42). Pentest: — | Parcial; pentest pendiente |
| R23 | Legal y marca | Borradores en `docs/fase-8/legal-borradores.md`; revisión del abogado | Pendiente |
| R24 | Play Store | Borradores en `docs/fase-8/play-store-borradores.md`; lista `docs/fase-8/lista-produccion.md`; prueba cerrada aprobada | Pendiente |
| R25 | Correo de invitación | `functions/test/invitation-mail.test.ts`, `functions/test/mail-template.test.ts`, `test/invitation_test.dart`; reglas: el cliente no escribe el estado | Automática + Manual |

## Flujos críticos de punta a punta

| Flujo | Prueba |
|---|---|
| Compartir con el médico (lo sensible excluido por defecto, token en el `#`) | `test/critical_flows_test.dart`, `functions/test/share.test.ts`, `test/share_test.dart` |
| Revisar una propuesta (Confirmar, Corregir, Descartar) | `test/review_page_test.dart` |
| Exportar la historia (sin sensibles ni papelera) | `test/export_test.dart` |
| Invitar a un adulto y reenviar el correo | `functions/test/invitations.test.ts`, `test/invitation_test.dart` |
| Subir un documento | Manual en el teléfono: el selector de archivos y la cámara son nativos y no corren en las pruebas de widgets |
| Eliminar la cuenta y descargar los datos | `functions/test/account.test.ts`, `test/my_data_test.dart` |
| Aviso al teléfono por FID y por token clásico (D41) | `functions/test/notify.test.ts` (envía a ambos, limpia cada campo), `firebase/test/firestore.test.js` (`fcmFids` solo del propio usuario); llegada real: manual |

## Lo que sigue siendo manual

- Subir un documento con cámara, galería o PDF.
- TalkBack recorriendo Inicio.
- Prueba con 3 personas que no conocen la app (R18).
- Correo real de invitación (R25).
- Aviso real en el teléfono tras actualizar la app (D41): el registro nuevo llega y el aviso no se duplica.
