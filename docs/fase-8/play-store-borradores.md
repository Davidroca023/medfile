# Borradores para Google Play (Fase 8.6a)

> Borradores para que los revises. Deben coincidir con la política de datos (8.4) y con lo que la
> app hace; si cambia el código, se revisa esta hoja. `[APP]` = nombre público pendiente (MedFile o
> MyHealth). Nada se sube a Play Console sin tu aprobación (8.6b).
>
> Referencias de Google: [sección de seguridad de los datos](https://support.google.com/googleplay/android-developer/answer/10787469)
> y [lo que ve el usuario](https://support.google.com/googleplay/answer/11416267). Las categorías de
> Play cambian; verificarlas en el formulario el día que se llene.

## 1. Ficha

**Nombre (máx. 30):** `[APP]: historia de salud familiar`

**Descripción corta (máx. 80):**
La salud de tu familia en un solo lugar: exámenes, documentos y más, en privado.

**Descripción completa (máx. 4000):**

`[APP]` reúne la información de salud de tu familia en tu teléfono: exámenes, fórmulas,
diagnósticos, vacunas, alergias, medicamentos y síntomas, de cada persona por separado.

**Guarda y encuentra**
• Toma una foto o sube un PDF de tus exámenes y documentos. Las fotos no se guardan en la galería.
• Organiza por persona, categoría y fecha; busca y filtra.
• Mira la evolución de tus resultados de laboratorio, peso y talla en gráficas.
• Anota síntomas, también con una nota de voz.

**Para toda la familia**
• Un núcleo familiar con acudientes, hijos y adultos a cargo.
• Avisos cuando un hijo se acerca a los 18 años, para que se haga cargo de su propia historia.
• Cada adulto decide quién ve su historia.

**Comparte cuando tú decidas**
• Crea un enlace o un código QR temporal para tu médico, con PIN opcional y vencimiento.
• Los documentos más delicados (salud mental, sexual, genética) quedan fuera por defecto.
• Conecta el software de tu consultorio con un código, solo por el tiempo que elijas.
• Ves quién abrió lo que compartiste.

**Privacidad**
• Protegida con huella o PIN.
• Descarga todos tus datos o elimina tu cuenta cuando quieras, desde la app.
• Sin publicidad y sin venta de datos.

`[APP]` no reemplaza a tu médico ni es la historia clínica oficial de tu EPS o IPS.

**Categoría:** Medicina ⚖️ (o Salud y bienestar; revisar cuál pide menos requisitos para una app que
no presta servicios de salud).
**Correo de contacto:** `[CORREO DE SOPORTE]` · **Política de privacidad:** `https://[dominio]/privacidad`

## 2. Sección de seguridad de los datos

### Preguntas generales

| Pregunta | Respuesta | Por qué |
|---|---|---|
| ¿La app recopila o comparte datos de usuario? | Sí | |
| ¿Los datos se encriptan en tránsito? | Sí | Todo va por TLS (Firebase, Resend, Anthropic). |
| ¿El usuario puede pedir que se borren sus datos? | Sí | En la app (Mis datos y cuenta → Eliminar mi cuenta) y en `https://[dominio]/eliminar-cuenta` (D27). |
| ¿Cumple la política de Familias? | No aplica | La app no está dirigida a niños; la usan adultos que registran datos de sus hijos. ⚖️ Confirmar el público objetivo declarado (18+). |

### Datos recopilados

"Compartido" en Play excluye lo que va a **proveedores de servicio** que procesan por nuestra cuenta
(Google, Resend, Anthropic) y lo que el **usuario decide compartir** (enlace al médico, software del
consultorio). Por eso la respuesta es "no se comparte" en todas las filas. ⚖️ Revisarlo.

| Categoría de Play | Tipo | ¿Obligatorio? | Finalidad declarada |
|---|---|---|---|
| Información personal | Nombre | Sí | Funcionalidad de la app; administración de la cuenta |
| Información personal | Dirección de correo | Sí | Administración de la cuenta (cuenta de Google); invitaciones |
| Información personal | Otra información (documento de identidad, fecha de nacimiento, sexo al nacer, EPS) | Opcional | Funcionalidad de la app |
| Información de salud y actividad física | Información de salud | Sí (es la función principal) | Funcionalidad de la app |
| Fotos y videos | Fotos | Opcional | Funcionalidad de la app (documentos y verificación de identidad) |
| Audio | Grabaciones de voz | Opcional | Funcionalidad de la app (notas de voz de síntomas) |
| Archivos y documentos | Archivos y documentos | Opcional | Funcionalidad de la app (PDF de exámenes) |
| Información y rendimiento de la app | Registros de fallas | Sí | Análisis (corregir errores). Sin mensajes ni datos de salud (D24, D40) |
| ID del dispositivo u otros ID | ID de instalación | Sí | Funcionalidad de la app (avisos al teléfono, D41) |

**No se recopila:** ubicación, contactos, mensajes, calendario, historial web, información financiera,
actividad en apps, ni identificadores de publicidad.

**Procesamiento efímero:** no aplica a ninguna fila (los datos se guardan).

### Permisos que pide la app

| Permiso | Para qué |
|---|---|
| Cámara | Fotografiar documentos y escanear el QR del consultorio |
| Micrófono (`RECORD_AUDIO`) | Notas de voz de síntomas |
| Notificaciones (`POST_NOTIFICATIONS`) | Avisos de mayoría de edad y revisión del cuidado |
| Biometría | Desbloquear la app con huella |

## 3. Otras declaraciones en Play Console

- [ ] **Declaración de apps de salud**: marcar las funciones que aplican (registros de salud
      personales) y dejar claro que no es un dispositivo médico ni diagnostica. ⚖️
- [ ] **Clasificación de contenido**: cuestionario IARC (sin contenido sensible).
- [ ] **Público objetivo**: 18+.
- [ ] **Anuncios**: no tiene.
- [ ] **Acceso para revisión**: cuenta de Google de prueba con un núcleo de datos ficticios, para que
      el revisor de Google pueda entrar.
- [ ] **Capturas**: tomarlas de la app con datos ficticios (nunca con datos reales).
