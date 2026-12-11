# Lista para preparar `medfile-prod` (Fase 8.5a)

> **Nada de esta lista se ejecuta sin tu aprobación (8.5b).** Cada paso crea un recurso o cambia
> algo en la nube; los comandos los corres tú en tu PC (`C:\MedFile\Dev`, con `firebase.cmd` y
> `gcloud`). Lo marcado con 💲 tiene costo o lo puede tener. Lo marcado con ⛔ no se puede deshacer.
>
> Hoy `medfile-prod` existe (la app Android `co.medfile.app` ya está registrada y su configuración
> está en el repo, D10), pero no tiene base de datos, reglas, funciones ni Hosting.

## 0. Antes de empezar (decisiones)

- [ ] Responsable del tratamiento definido y textos legales aprobados por el abogado (8.4).
- [ ] Nombre público decidido (MedFile o MyHealth). Cambia la ficha de Play y los textos, no el
      `applicationId` (D9).
- [ ] Pentest contratado (8.3b), para hacerlo contra prod antes de la prueba cerrada.
- [ ] Correo de soporte (7.4) y remitente de invitaciones (dominio verificado en Resend).
- [ ] Monto de la alerta de presupuesto (hoy D7 dice US$5; con familias reales conviene revisarlo).

## 1. Proyecto y facturación 💲

- [ ] En la consola de Firebase, `medfile-prod` → pasar a plan **Blaze** con la cuenta de
      facturación de `[RESPONSABLE]` (no la personal, si es empresa).
- [ ] Google Cloud → Facturación → **Presupuestos y alertas**: alerta al 50 %, 90 % y 100 % del
      monto decidido, con correo al PO. (La alerta avisa; no corta el servicio.)
- [ ] Aceptar los términos de tratamiento de datos de Google Cloud/Firebase para la misma cuenta
      (Consola → Configuración del proyecto → Privacidad).

## 2. Base de datos y archivos ⛔ (la ubicación no se puede cambiar)

- [ ] Firestore: crear la base `(default)` en **`us-east1`**, modo producción.
- [ ] Storage: crear el depósito por defecto en **`us-east1`**.
- [ ] Publicar reglas e índices (desde la raíz del repo, en `main`):
      ```
      firebase.cmd deploy --only firestore,storage --project medfile-prod
      ```
- [ ] Copias de seguridad de Firestore, igual que en dev (D24): semanal los lunes, 8 días.
      ```
      gcloud firestore backups schedules create --project=medfile-prod --database="(default)" --recurrence=weekly --day-of-week=MON --retention=8d
      ```

## 3. Inicio de sesión

- [ ] Authentication → habilitar **Google**. Correo de soporte del proyecto = `[CORREO DE SOPORTE]`.
- [ ] Agregar en la app Android de prod las huellas **SHA-1 y SHA-256** de la firma de Play
      (Play Console → Integridad de la app → Firma) y de la clave de subida. Sin ellas, Google
      Sign-In falla en la app publicada.
- [ ] Pantalla de consentimiento de OAuth: nombre público, logo, correo y enlace a la política.

## 4. Funciones

- [ ] Crear `functions/.env.medfile-prod` **solo en tu PC** (no se sube al repo), con:
      ```
      AI_EXTRACTION=off
      APP_CHECK_ENFORCE=on
      MAIL_ENABLED=off
      ```
      Desde D42 App Check ya es obligatorio aunque falte el archivo; ponerlo explícito evita dudas.
- [ ] Correo de invitaciones (cuando esté el dominio): secreto y luego `MAIL_ENABLED=on`,
      `MAIL_FROM=...` y `APP_DOWNLOAD_URL=...` (D28).
      ```
      firebase.cmd functions:secrets:set MAIL_API_KEY --project medfile-prod
      ```
- [ ] Publicar:
      ```
      cd functions
      npm.cmd ci
      cd ..
      firebase.cmd deploy --only functions --project medfile-prod
      ```
- [ ] Revisar en la consola que estén las mismas funciones que en dev (menos las de IA, que solo se
      crean con `AI_EXTRACTION=on`), todas en `us-east1`, y que las tareas programadas aparezcan en
      Cloud Scheduler.
- [ ] IA: **no** en esta fase. Requiere la cuenta de Anthropic de `[RESPONSABLE]`, su DPA y la
      evaluación de impacto.

## 5. App Check (que en producción sea obligatorio)

- [ ] App Check → app Android de prod → proveedor **Play Integrity** (requiere la app en Play
      Console y la huella SHA-256 de la firma de Play).
- [ ] Dejar en **observación** Firestore y Storage hasta ver que casi todas las solicitudes llegan
      verificadas desde la prueba cerrada.
- [ ] Activar **aplicar (enforce)** en Firestore y Storage. Las callable ya lo exigen (D42).
- [ ] No registrar tokens de depuración en prod.
- [ ] En dev: revocar el token de depuración actual y crear uno nuevo (pendiente de la Fase 6.4).

## 6. Hosting (página del médico, autorización de software y `/eliminar-cuenta`)

- [ ] Publicar: `firebase.cmd deploy --only hosting --project medfile-prod`.
- [ ] Probar con datos ficticios creados en prod por ti y borrados al final: abrir un enlace,
      PIN, vencimiento, `/eliminar-cuenta`.
- [ ] El portal de administración web (5.4) va en otro sitio de Hosting, con App Check web: queda
      para cuando lo decidas.

## 7. Administración y avisos

- [ ] Crear tu documento `admins/{tu uid de prod}` a mano en la consola (D33).
- [ ] Mensajería en la nube (FCM): no necesita configuración extra. Probar un aviso real.
- [ ] Crashlytics: abrir el panel una vez para activarlo y revisar que los reportes no traen
      mensajes (D24, D40).

## 8. App para Play Store

- [ ] Crear la **clave de subida** y configurar la firma de release (hoy `release` usa la firma
      de depuración). Se hace en un cambio aparte, con tu aprobación; la clave nunca va al repo.
- [ ] Construir: `flutter build appbundle --flavor prod`.
- [ ] Subirla a **prueba interna** primero, luego a prueba cerrada (8.6b).

## 9. Antes de invitar familias

- [ ] Pentest sin hallazgos críticos ni altos abiertos.
- [ ] Política y términos publicados y enlazados en la app; pantalla de autorización (8.4b).
- [ ] Simulacro del plan de incidentes hecho en dev (`docs/fase-8/incidentes-y-monitoreo.md`).
- [ ] Lista de pruebas de las fases 5–7 repetida contra prod con datos ficticios, y esos datos
      borrados con "Eliminar mi cuenta".
