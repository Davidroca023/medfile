# Borradores legales (Fase 8.4a) — PARA REVISIÓN DEL ABOGADO

> **No es asesoría legal ni un texto final.** Son borradores escritos a partir de lo que la app hace
> hoy (código y `docs/arquitectura.md` al 2026-12-11), para que el abogado de protección de datos los
> corrija. **No se publican ni se enlazan en la app sin el visto bueno del PO y del abogado.**
>
> Marcadores que faltan por decidir:
> - `[RESPONSABLE]`: persona natural o empresa responsable del tratamiento (nombre, NIT o cédula).
> - `[DIRECCIÓN]`, `[CORREO DE PRIVACIDAD]`, `[CORREO DE SOPORTE]` (7.4), `[TELÉFONO]`.
> - `[APP]`: nombre público, MedFile o MyHealth.
> - `[FECHA DE VIGENCIA]`.
>
> Puntos que el abogado debe confirmar están marcados con **⚖️**.

---

## 1. Política de tratamiento de datos personales

### 1.1 Responsable

`[RESPONSABLE]`, con domicilio en `[DIRECCIÓN]`, correo `[CORREO DE PRIVACIDAD]` y teléfono
`[TELÉFONO]`, es responsable del tratamiento de los datos personales que se registran en `[APP]`,
en los términos de la Ley 1581 de 2012 y el Decreto 1377 de 2013 (compilado en el Decreto 1074 de 2015).

### 1.2 Qué es `[APP]` y qué no es

`[APP]` es una aplicación para que una familia guarde y organice su propia información de salud
(documentos, exámenes, diagnósticos, medicamentos, alergias, vacunas, síntomas) y la comparta cuando
lo decida. **No es la historia clínica oficial** de ningún prestador de salud, **no presta servicios
de salud** y **no reemplaza la consulta con un médico**. ⚖️ Confirmar que no le aplican la Resolución
1995 de 1999 ni la Ley 2015 de 2020.

### 1.3 Datos que se tratan

| Tipo | Ejemplos | De dónde vienen |
|---|---|---|
| Identificación y contacto | Nombre, correo de la cuenta de Google, fecha de nacimiento, sexo al nacer, tipo y número de documento, EPS | Los registra el usuario |
| **Datos sensibles de salud** | Documentos médicos (fotos y PDF), resultados de laboratorio, diagnósticos, procedimientos, medicamentos, alergias, vacunas, antecedentes familiares, síntomas y notas de voz, peso y talla | Los registra el usuario |
| Datos de menores de edad | Los mismos, de hijos o menores a cargo | Los registra su acudiente |
| Verificación de identidad (opcional) | Foto del documento por ambas caras y una selfie | Los sube el usuario; se borran al decidir la verificación |
| Datos técnicos | Identificador de instalación para avisos al teléfono, reportes de errores (tipo de error y ubicación en el código, **sin** mensajes, nombres ni datos de salud), registro de accesos a la historia | Generados por la app |

`[APP]` **no** usa analítica de comportamiento ni publicidad, y no vende datos.

### 1.4 Finalidades

1. Guardar y mostrar la información de salud de cada persona a quien tiene acceso autorizado.
2. Permitir compartir, por decisión del titular o su representante, partes de la historia con un
   médico (enlace temporal con vencimiento de 1 hora a 7 días, máximo 30 aperturas y PIN opcional) o
   con el software de un consultorio (autorización con alcance y vigencia definidos).
3. Enviar avisos al teléfono (por ejemplo, la mayoría de edad de un hijo o la revisión anual de un
   cuidado), con un texto genérico que no incluye nombres ni datos de salud.
4. Enviar correos de invitación a familiares que el usuario invita.
5. Verificar la identidad de una cuenta cuando el usuario lo solicita.
6. Si el usuario lo activa: leer documentos con inteligencia artificial para proponer datos que el
   usuario confirma (ver sección 3).
7. Seguridad, prevención de fraude y corrección de errores.

### 1.5 Autorización

- Para datos sensibles de salud se pide **autorización previa, expresa e informada**. Se informa que
  **no es obligatorio** autorizar el tratamiento de datos sensibles; sin embargo, sin ellos la app no
  puede cumplir su función principal. ⚖️ Revisar cómo redactar esto sin condicionar el servicio de forma
  indebida (art. 6 Ley 1581).
- **Menores de edad:** autoriza su representante legal (acudiente), respetando el interés superior
  del menor (art. 7 Ley 1581). Al cumplir 18 años, la persona recibe una invitación para hacerse
  cargo de su propia historia y decide si sus acudientes conservan el acceso. Si no la acepta, los
  acudientes conservan solo lectura durante 90 días.
- **Adultos a cargo** (por ejemplo, un abuelo sin cuenta): el cuidador registra el respaldo
  (consentimiento firmado o acuerdo de apoyo de la Ley 1996 de 2019), que se revisa cada año.
- **Inteligencia artificial:** autorización **separada y opcional** (sección 3).

### 1.6 Quién ve los datos

- Solo las cuentas a las que el titular (o su acudiente) da acceso. Entre adultos de una familia el
  acceso es de ver y editar; solo el dueño de una historia adulta da o quita accesos.
- Los médicos y consultorios ven solo lo que se comparte con ellos, por el tiempo indicado. Los
  documentos de **sensibilidad alta** (salud mental, sexual, genética) **se excluyen por defecto**.
- Cada acceso de terceros queda registrado y el titular puede verlo.
- El administrador de `[APP]` revisa solicitudes de verificación de identidad y de entidades; no
  tiene una pantalla para leer historias clínicas. ⚖️ Describir el acceso técnico de soporte.

### 1.7 Encargados y transferencias internacionales

| Encargado | Para qué | Dónde |
|---|---|---|
| Google LLC (Firebase y Google Cloud: autenticación, base de datos, archivos, funciones, avisos, reportes de errores, copias de seguridad) | Toda la operación | Estados Unidos (región us-east1) |
| Resend | Envío de los correos de invitación (correo del invitado y texto del correo; sin datos de salud) | Estados Unidos ⚖️ confirmar |
| Anthropic PBC (solo si el usuario activa la IA) | Leer el texto de un documento y proponer datos | Estados Unidos |

Son **transmisiones** a encargados que tratan los datos solo por instrucción de `[RESPONSABLE]`,
con contrato de transmisión (acuerdos de tratamiento de datos de cada proveedor). ⚖️ Confirmar la
vigencia de la Circular Externa 005 de 2017 sobre Estados Unidos como país adecuado y el texto del
contrato de transmisión (art. 25 del Decreto 1377).

### 1.8 Seguridad

Cifrado en tránsito (TLS) y en reposo (gestionado por Google; no es cifrado de extremo a extremo),
reglas de acceso por persona probadas automáticamente, protección para que solo la app legítima use
el servidor (App Check), bloqueo con huella o PIN, fotos guardadas fuera de la galería, límite de
solicitudes en los enlaces públicos y copias de seguridad semanales con retención de 8 días.

### 1.9 Conservación

- Mientras la cuenta exista. Los documentos enviados a la papelera se borran definitivamente a los
  **30 días**.
- Al **eliminar la cuenta** el borrado es inmediato: la historia propia y las de personas a cargo que
  no tengan otra cuenta responsable. Las copias de seguridad se renuevan en un máximo de **8 días**.
- Se guarda un registro de la eliminación sin nombre, correo ni datos de salud (un código cifrado de
  la cuenta, la fecha y conteos).
- Fotos de verificación de identidad: se borran al aprobar o rechazar.
- IA: Anthropic borra entradas y salidas a los 30 días (contenido marcado por seguridad, hasta 2 años).

### 1.10 Derechos del titular

Conocer, actualizar y rectificar sus datos; pedir prueba de la autorización; ser informado del uso;
presentar quejas ante la Superintendencia de Industria y Comercio; revocar la autorización y pedir la
supresión; acceder gratis a sus datos.

En la app: **Mis datos y cuenta → Descargar mis datos** (archivo .zip con resumen PDF, historia en
formato FHIR, documentos originales, notas de voz y registro de accesos) y **Eliminar mi cuenta**.
También en `https://[dominio]/eliminar-cuenta` y por correo a `[CORREO DE PRIVACIDAD]`.

**Plazos** (arts. 14 y 15 Ley 1581): consultas en 10 días hábiles (prorrogables 5); reclamos en 15
días hábiles (prorrogables 8).

### 1.11 Vigencia

Desde `[FECHA DE VIGENCIA]`. Los cambios sustanciales se informan en la app antes de aplicarse.

---

## 2. Términos de uso

1. **Objeto.** `[APP]` permite guardar, organizar y compartir información de salud personal y
   familiar. Se usa con una cuenta de Google.
2. **No es un servicio médico.** La información y las propuestas de la IA no son diagnóstico ni
   tratamiento. Ante una urgencia, acuda a un servicio de salud.
3. **Responsabilidad del usuario.** Registrar información veraz; registrar datos de terceros
   (familiares) solo con su autorización o como su representante legal; proteger el acceso a su
   cuenta de Google (se recomienda la verificación en dos pasos) y a su teléfono.
4. **Compartir.** El usuario decide qué comparte, con quién y por cuánto tiempo, y puede revocarlo.
   Lo que el médico descarga mientras el enlace está vigente queda bajo su responsabilidad.
5. **Familia.** Cada cuenta pertenece a un núcleo familiar. Entre adultos el acceso se puede retirar
   en cualquier momento. Al cumplir 18 años, el menor puede hacerse cargo de su historia.
6. **Disponibilidad.** Se hace lo razonable para que la app funcione, sin garantizar disponibilidad
   permanente. Se recomienda conservar los originales importantes.
7. **Costo.** `[Gratis / condiciones]`. ⚖️ Pendiente de la decisión de modelo de negocio (fuera de
   esta fase).
8. **Terminación.** El usuario puede eliminar su cuenta cuando quiera. `[RESPONSABLE]` puede suspender
   cuentas que hagan uso indebido, con aviso previo salvo riesgo de seguridad.
9. **Ley y jurisdicción.** Colombia. ⚖️ Revisar el Estatuto del Consumidor (Ley 1480 de 2011).
10. **Contacto.** `[CORREO DE SOPORTE]`.

---

## 3. Aviso y autorización de inteligencia artificial

> Este texto describe cómo funciona hoy (Fase 3, en pausa hasta tener la cuenta de Anthropic de
> `[RESPONSABLE]`). Lo que dice la pantalla de la app (`WelcomeAiPage` y el interruptor de IA) debe
> coincidir con él.

**Leer documentos con inteligencia artificial (opcional)**

- Está **apagado** por defecto. Lo activa un adulto de la familia y se puede apagar cuando quiera.
  Sin él, la app funciona igual.
- Al activarlo, cuando subes un documento se envía **solo el texto** (nunca la foto ni el archivo) a
  Anthropic, que actúa como encargado en Estados Unidos.
- Antes de enviarlo se reemplazan los nombres de la familia, números de documento, teléfonos,
  correos y direcciones por marcadores.
- Los documentos de **sensibilidad alta no se envían**, salvo que lo pidas para ese documento.
- La IA **solo propone** datos (por ejemplo, resultados de laboratorio). Nada se guarda en la
  historia hasta que una persona lo revisa y confirma. Las propuestas se marcan como hechas con IA.
- Anthropic no usa estos datos para entrenar sus modelos y los borra a los 30 días (el contenido que
  sus sistemas marquen por seguridad puede guardarse hasta 2 años).
- Hay un límite diario de lecturas por familia.

☐ Autorizo el uso de inteligencia artificial para leer el texto de los documentos de mi familia, en
las condiciones anteriores.

⚖️ Confirmar con el abogado: texto según la Circular Externa 002 de 2024 de la SIC, evaluación de
impacto antes de activar la IA en producción, y el acuerdo comercial y de tratamiento con Anthropic
a nombre de `[RESPONSABLE]`.
