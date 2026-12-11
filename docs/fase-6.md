# Fase 6: todo lo que falta (pedido del PO, 2026-12-03)

Por pedido del PO, todas las funcionalidades pendientes forman la **Fase 6**. Están agrupadas en
bloques con un orden sugerido. ⚠️ marca lo que tiene costo, exige instalar algo o necesita una
decisión o acción del PO antes de empezar.

## 6.0 Publicar y probar lo ya construido (corto, primero)

- [x] Publicar la API FHIR (`fhirApi` + 6 funciones callable), Hosting e índice de `accessLog` en `medfile-dev`.
- [x] Registrar un proveedor ficticio (`functions/scripts/new-api-client.mjs`) y probar el flujo completo con
      `functions/scripts/software-de-prueba.mjs` y la pantalla "Software del consultorio".
- [ ] Probar la app desde un segundo teléfono físico (pendiente desde la Fase 1).

## 6.1 Inteligencia artificial (retoma Fases 3 y 4) ⚠️ cuenta de Anthropic

- [ ] 3.5 Crear la cuenta y la clave de Anthropic (PO), guardar la clave en Secret Manager, activar
      `AI_EXTRACTION`, publicar la extracción y correr el banco de pruebas con Claude Haiku 5.5.
- [ ] Transcripción de las notas de voz de síntomas.
- [ ] Fase 4, asistente: preguntas sobre el historial, nutrición (OMS/RIEN/GABA), riesgos hereditarios
      con los antecedentes familiares, y límites de seguridad (no diagnostica, deriva al médico).
- [ ] Decidir dónde se aloja el agente (Functions/Cloud Run o Managed Agents) y medir costos.

## 6.2 Integración con software médico (continúa D22/D23)

- [x] Escanear el QR del consultorio desde la app (`mobile_scanner`, aprobado; D26).
- [x] Entidades (IPS, EPS, laboratorios) como beneficiarias de acceso, verificadas por NIT/RUES (D26).
- [ ] Perfiles **HL7 Colombia Core / RDA**: el documento de identidad ya se guarda (D25). Falta declarar los
      perfiles del RDA (`minsalud.fhir.co.rda`): sus páginas no se pudieron leer; se hará con el paquete oficial.
- [x] Código ATC opcional en medicamentos (D26). SNOMED CT queda para después.
- [x] Incluir síntomas y notas de voz en las exportaciones y en la API (D26).
- [x] Importar a MedFile un archivo FHIR que entregue una clínica u otro sistema, con revisión (D26).
- [ ] (Más adelante) que el software del médico pueda escribir en la historia (notas, órdenes),
      y conexión con el RDA nacional cuando el Ministerio lo permita a apps de pacientes.

## 6.3 Identidad y verificación

- [x] Nivel 2: documento de identidad y selfie, revisión manual por el administrador (D25). Opcional;
      decidir en 6.5 si se vuelve obligatorio para cuidadores.
- [x] Nivel 3: entidades (NIT/RUES) y proveedores de software en el panel de administrador (D25).
      Sin cuentas de médicos (entran por su software).
- [x] Guardar el documento de identidad de cada persona; va en FHIR como Patient.identifier (D25).

## 6.4 Seguridad y operación (obligatorio antes de datos reales)

- [x] **App Check** (Play Integrity) en Firestore, Storage y Functions (D24). En dev usa el token de
      depuración; revocarlo y crear uno nuevo al cerrar la fase.
- [x] Reporte de errores (Crashlytics) sin datos médicos (D24).
- [x] Límite de solicitudes en la API pública y en los enlaces del médico (D24).
- [x] Copias de seguridad de Firestore: semanal (lunes), retención 8 días (D24).
- [x] Migrar los avisos push al registro nuevo de firebase_messaging (FID) (D41, Fase 8.3a). App Check
      obligatorio por defecto en las callable (D42).
- [ ] Prueba de penetración externa antes de crecer. ⚠️ costo.

## 6.5 Lanzamiento para otras familias (producción) ⚠️ costos y legal

- [ ] Preparar `medfile-prod` (plan Blaze, alerta de presupuesto, Firestore/Storage en `us-east1`,
      reglas, funciones, Hosting).
- [ ] **Legal (Ley 1581):** política de tratamiento de datos, términos de uso, pantalla de
      autorización previa y expresa (datos sensibles y de menores), aviso de uso de IA, acuerdo de
      tratamiento de datos con cada proveedor de software. Revisión por abogado.
- [x] Derechos del titular en la app: descargar todos sus datos y **eliminar la cuenta y la historia** (D27),
      con la página pública `/eliminar-cuenta` que pide Google Play. Falta el correo de soporte (ficha de Play).
- [ ] Google Play: cuenta de desarrollador (⚠️ US$25 una vez), ficha, sección de seguridad de datos,
      firma de la app y pruebas cerradas.
- [ ] Registro de la marca "MedFile" y revisión de la licencia de las tablas de crecimiento de la OMS
      para uso comercial.
- [ ] Primer uso guiado (onboarding) y ayuda dentro de la app.

## 6.6 iOS ⚠️ Mac y cuenta de Apple Developer (US$99/año)

- [ ] Configurar el flavor iOS, Firebase iOS, biometría (Face ID), notificaciones (APNs) y publicar
      en App Store.

## 6.7 Producto (etapa 2, cuando haya usuarios)

- [ ] Modelo freemium (la IA es costo variable).
- [ ] Analítica agregada y anonimizada (BigQuery).
