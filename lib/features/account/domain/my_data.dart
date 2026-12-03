// "Descargar mis datos" (Fase 6.5, D27): derecho de acceso del titular (Ley 1581).
// Puro: nombres de archivos dentro del .zip y el texto que lo acompaña. Sin Firebase.

/// Nombre seguro para carpetas y archivos dentro del .zip (sin tildes problemáticas ni separadores).
String safeFileName(String raw, {int max = 60}) {
  const from = 'áéíóúÁÉÍÓÚñÑüÜ';
  const to = 'aeiouAEIOUnNuU';
  final b = StringBuffer();
  for (final ch in raw.trim().split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  final s = b.toString().replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_').replaceAll(RegExp('_+'), '_');
  final cut = s.length > max ? s.substring(0, max) : s;
  final clean = cut.replaceAll(RegExp(r'^[_.]+|[_.]+$'), '');
  return clean.isEmpty ? 'sin_nombre' : clean;
}

/// Extensión del archivo según su tipo.
String extensionFor(String mimeType) => switch (mimeType) {
      'application/pdf' => 'pdf',
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/heic' => 'heic',
      'audio/mp4' || 'audio/m4a' || 'audio/aac' => 'm4a',
      _ => 'bin',
    };

/// Evita nombres repetidos dentro de una carpeta: "a.pdf", "a_2.pdf", "a_3.pdf"…
class UniqueNames {
  final _used = <String>{};

  String take(String name) {
    if (_used.add(name)) return name;
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    for (var n = 2;; n++) {
      final candidate = '${base}_$n$ext';
      if (_used.add(candidate)) return candidate;
    }
  }
}

String _two(int n) => n.toString().padLeft(2, '0');
String fileDate(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// LEEME.txt del .zip: qué contiene y cómo usarlo.
String readmeText({required DateTime generatedAt, required List<String> people, required bool includesSensitive}) => '''
MedFile: copia de tus datos
Generada el ${fileDate(generatedAt)} ${_two(generatedAt.hour)}:${_two(generatedAt.minute)}.

Contiene una carpeta por cada historia que administras:
${people.map((p) => '  - $p').join('\n')}

En cada carpeta:
  - resumen.pdf: la historia en un formato fácil de leer e imprimir.
  - historia-fhir.json: la historia completa en FHIR R4, el formato que leen los sistemas de salud.
  - documentos/: los archivos originales (PDF e imágenes) de cada documento.
  - notas-de-voz/: las notas de voz de los síntomas.
  - accesos.json: quién tiene acceso a la historia y quién la consultó.

cuenta.json tiene los datos de tu cuenta (correo y nombre) y las historias a las que tienes acceso.
${includesSensitive ? '\nIncluye documentos de sensibilidad alta (salud mental, genética, etc.). Guarda este archivo en un lugar seguro.\n' : ''}
Esta copia es tuya: MedFile no guarda otra. Si la compartes, compártela solo con quien confíes.
''';
