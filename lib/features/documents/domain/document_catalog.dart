// Catálogo de tipos de documento (arquitectura §8, decisión D11).
// Vive en la app; en el futuro puede sobrescribirse desde Firestore (catalogs/documentTypes).

enum Sensitivity { normal, high }

class DocumentCategory {
  const DocumentCategory(this.id, this.label, this.subtypes, {this.sensitivity = Sensitivity.normal});

  /// Identificador estable que se guarda en Firestore (y que usan las reglas de alcance).
  final String id;
  final String label;
  final List<String> subtypes;
  final Sensitivity sensitivity;
}

const documentCatalog = <DocumentCategory>[
  DocumentCategory('laboratorio', 'Laboratorio clínico',
      ['Hemograma', 'Química sanguínea', 'Orina', 'Coprológico', 'Microbiología']),
  DocumentCategory('imagenes', 'Imágenes diagnósticas',
      ['Radiografía', 'Ecografía', 'TAC', 'Resonancia', 'Densitometría', 'Informe de lectura']),
  DocumentCategory('patologia_genetica', 'Patología y genética',
      ['Biopsia', 'Citología', 'Prueba genética'], sensitivity: Sensitivity.high),
  DocumentCategory('pruebas_funcionales', 'Pruebas funcionales',
      ['ECG', 'Ecocardiograma', 'Espirometría', 'EEG', 'Audiometría']),
  DocumentCategory('consulta', 'Consulta',
      ['Nota de consulta', 'Valoración por especialista', 'Interconsulta', 'Teleconsulta']),
  DocumentCategory('urgencias', 'Urgencias', ['Atención de urgencias']),
  DocumentCategory('hospitalizacion', 'Hospitalización', ['Epicrisis', 'Nota de ingreso', 'Nota de egreso']),
  DocumentCategory('cirugias_procedimientos', 'Cirugías y procedimientos',
      ['Descripción quirúrgica', 'Procedimiento ambulatorio', 'Anestesia']),
  DocumentCategory('diagnosticos', 'Diagnósticos', ['Diagnóstico (CIE-10)']),
  DocumentCategory('medicamentos', 'Medicamentos', ['Fórmula médica', 'Plan de tratamiento']),
  DocumentCategory('ordenes_autorizaciones', 'Órdenes y autorizaciones',
      ['Orden médica', 'Autorización EPS', 'Remisión']),
  DocumentCategory('vacunacion', 'Vacunación', ['Carné de vacunas', 'Certificado']),
  DocumentCategory('crecimiento_desarrollo', 'Crecimiento y desarrollo',
      ['Control CyD', 'Valoración primera infancia']),
  DocumentCategory('salud_oral', 'Salud oral', ['Odontología', 'Ortodoncia']),
  DocumentCategory('vision_audicion', 'Visión y audición', ['Optometría', 'Oftalmología']),
  DocumentCategory('terapias', 'Terapias y rehabilitación', ['Física', 'Lenguaje', 'Ocupacional']),
  DocumentCategory('salud_mental', 'Salud mental', ['Psicología', 'Psiquiatría'],
      sensitivity: Sensitivity.high),
  DocumentCategory('nutricion', 'Nutrición', ['Valoración nutricional', 'Plan alimentario']),
  DocumentCategory('certificados', 'Certificados e incapacidades',
      ['Incapacidad', 'Certificado médico', 'Discapacidad']),
  DocumentCategory('consentimientos_informados', 'Consentimientos informados', ['Consentimiento informado']),
  // Respaldo de un cuidador de adulto (D19): consentimiento firmado o acuerdo de apoyo (Ley 1996).
  DocumentCategory('respaldo_cuidado', 'Respaldo de cuidado', ['Consentimiento firmado', 'Acuerdo de apoyo'],
      sensitivity: Sensitivity.high),
  DocumentCategory('otro', 'Otro', []),
];

DocumentCategory categoryById(String id) =>
    documentCatalog.firstWhere((c) => c.id == id, orElse: () => documentCatalog.last);
