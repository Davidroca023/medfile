# MedFile — Uso comercial de IA y datos de salud

> **Fecha:** 2026-12-02 · **Estado:** análisis preliminar para decidir el diseño de la Fase 3.
> **No es asesoría legal.** Antes de abrir MedFile a otras familias (etapa 1 de la §12) hay que
> validarlo con un abogado de protección de datos en Colombia. Las fuentes se consultaron en la
> fecha indicada; los términos cambian, hay que volver a revisarlos antes del lanzamiento.

## 1. Conclusión

Usar la API de Claude en un producto comercial con datos de salud de terceros **es viable**, pero
**no** con la configuración actual de "cuenta personal en modo dev". Antes de producción hacen falta:
una persona jurídica responsable, el acuerdo comercial y de tratamiento de datos (DPA) con Anthropic
a nombre de ella, autorización explícita y separada de cada titular para el uso de IA, una
evaluación de impacto, y medidas técnicas de minimización (solo texto, sin sensibles, seudonimizado).
Varias de esas medidas técnicas conviene construirlas **desde ya** en la Fase 3 (sección 5).

## 2. Anthropic (proveedor de IA)

| Tema | Lo que dicen sus términos | Implicación para MedFile |
|---|---|---|
| Rol | En productos comerciales el cliente es **responsable** de los datos y Anthropic actúa como **encargado** (procesa solo según instrucciones). | MedFile (la empresa) es responsable; Anthropic, encargado. |
| DPA | El Data Processing Addendum (con cláusulas contractuales tipo) está **incorporado** en los Commercial Terms. | Sirve como contrato de transmisión; aceptarlo con la cuenta de la empresa. |
| Entrenamiento | Por defecto **no** entrenan con datos de productos comerciales (API). | No participar en programas de "Development Partner". |
| Retención | Entradas y salidas se borran a los **30 días** (Batch: 29). Contenido marcado por seguridad: hasta 2 años. | Aceptable con minimización; documentarlo en la política de privacidad. |
| Retención cero (ZDR) | Disponible **por acuerdo** para organizaciones aprobadas; no aplica a los "Covered Models" (que exigen 30 días). | Solicitarlo al pasar a producción y elegir un modelo elegible. |
| HIPAA / BAA | Existe configuración "HIPAA-ready" con BAA. HIPAA es ley de EE. UU. | No es requisito en Colombia; relevante solo si se atiende a pacientes de EE. UU. |
| Política de uso: alto riesgo (salud) | Usos que afectan la salud (diagnóstico, cambios de tratamiento o dosis, salud mental) exigen **revisión humana calificada** y **avisar al usuario que intervino IA**. Contenido educativo o de bienestar queda fuera. | La extracción (Fase 3) ya exige confirmación humana. El asistente (Fase 4) no diagnostica ni cambia dosis, y debe mostrar siempre que la respuesta es de IA. Revisar el texto vigente antes de la Fase 4. |

Fuentes: [API and data retention](https://platform.claude.com/docs/en/manage-claude/api-and-data-retention) ·
[¿Cuánto tiempo guardan los datos de la organización?](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data) ·
[DPA](https://privacy.claude.com/en/articles/7996862-how-do-i-view-and-sign-your-data-processing-addendum-dpa) ·
[Responsable o encargado](https://privacy.claude.com/en/articles/9267385-does-anthropic-act-as-a-data-processor-or-controller) ·
[ZDR](https://privacy.claude.com/en/articles/8956058-i-have-a-zero-data-retention-agreement-with-anthropic-what-products-does-it-apply-to) ·
[BAA](https://privacy.claude.com/en/articles/8114513-business-associate-agreements-baa-for-commercial-customers) ·
[Usage Policy 2026](https://www.anthropic.com/news/2026-usage-policy-update) ·
[Legal Center](https://www.anthropic.com/legal)

## 3. Colombia

| Norma | Qué exige | Implicación |
|---|---|---|
| Ley 1581 de 2012 — datos sensibles | Los datos de salud son **sensibles**: solo con **autorización explícita**, informando que no es obligatorio darla y para qué se usan; ningún servicio puede condicionarse a entregarlos. | Autorización explícita en el registro y **otra, separada y opcional, para la IA**. La app debe funcionar sin IA. |
| Ley 1581, art. 7 — menores | Prevalece el interés superior del menor; autorizan los representantes legales. | El acudiente autoriza por las hijas; revisar al cumplir 18 (§2.5). |
| Ley 1581, art. 26 y Circular Externa 005 de 2017 (SIC) | Transferencias internacionales solo a países con nivel adecuado u otras garantías. La circular incluyó a **EE. UU.** en la lista de países adecuados (verificar si sigue vigente). | Anthropic y Google Cloud (`us-east1`) están en EE. UU. Además, al ser **encargados**, se trata de *transmisión*: requiere contrato de transmisión (DPA). |
| Circular Externa 002 de 2024 (SIC) — IA | Lineamientos para tratar datos personales con IA: minimización, seguridad, privacidad desde el diseño, análisis de riesgos y **evaluación de impacto** cuando la IA pueda afectar derechos. | Hacer y documentar una evaluación de impacto (EIPD) antes del lanzamiento. |
| Habeas data | Derechos a conocer, actualizar, rectificar y suprimir. | Exportar y borrar la historia (Fase 5) deben existir antes de abrir a terceros. |
| Registro Nacional de Bases de Datos | Obligatorio para ciertas sociedades según umbral de activos (verificar). | Revisar con el abogado al constituir la empresa. |
| Historia clínica (Res. 1995 de 1999, Ley 2015 de 2020) | Rigen a los prestadores de servicios de salud. | MedFile es un registro personal del paciente, **no** la historia clínica oficial: no presentarlo como tal. Confirmar con el abogado. |

Fuentes: [Ley 1581 de 2012](https://cancilleria.gov.co/sites/default/files/Normograma/docs/ley_1581_2012.htm) ·
[Decreto 1377 de 2013](https://cancilleria.gov.co/sites/default/files/Normograma/docs/decreto_1377_2013.htm) ·
[Circular Externa 005 de 2017](https://cancilleria.gov.co/sites/default/files/Normograma/docs/circular_superindustria_0005_2017.htm) ·
[Circular Externa 002 de 2024](https://cancilleria.gov.co/sites/default/files/Normograma/docs/circular_superindustria_0002_2024.htm)

**Sin verificar aún:** el texto del artículo 25 del Decreto 1377 (contrato de transmisión), el umbral
vigente del RNBD y si la Circular 005 de 2017 sigue vigente o fue modificada.

## 4. Lista antes de producción (etapa 1)

- [ ] Constituir la persona jurídica responsable del tratamiento.
- [ ] Política de tratamiento de datos y aviso de privacidad (incluye a Anthropic y Google como encargados en EE. UU.).
- [ ] Autorización explícita de datos sensibles en el registro, y autorización **separada y opcional** para IA.
- [ ] Cuenta de Anthropic **de la empresa**, con Commercial Terms y DPA aceptados; solicitar ZDR.
- [ ] Revisar los términos de Google Cloud / Firebase (DPA) para la misma empresa.
- [ ] Evaluación de impacto (Circular 002 de 2024) y registro de decisiones.
- [ ] Exportar y borrar la historia (derechos del titular).
- [ ] Revisión con abogado de protección de datos; verificar RNBD.

## 5. Decisiones de diseño que se aplican desde la Fase 3

1. **IA opcional por núcleo familiar** (opt-in explícito, desactivada por defecto); sin ella la app funciona igual.
2. **Solo texto**, nunca imágenes ni archivos.
3. **Sin documentos de sensibilidad alta**, salvo pedido explícito por documento.
4. **Seudonimización antes de enviar:** se reemplazan en el texto los nombres de las personas del núcleo, números de documento, teléfonos, correos y direcciones por marcadores.
5. **Lo que propone la IA queda "sin verificar"** hasta que una persona lo confirma (revisión humana).
6. **Aviso visible** de que el contenido fue propuesto por IA.
7. **Registros sin contenido:** solo se registra qué documento se procesó, cuándo, con qué modelo y cuántos tokens; nunca el texto.
8. **Límite de gasto** en la cuenta de Anthropic y cuotas por familia (etapa 1).
