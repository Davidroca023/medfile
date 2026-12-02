// Parentesco entre personas del núcleo (FHIR RelatedPerson). "biological" indica si
// cuenta para el análisis hereditario (arquitectura §2.1).

enum Relation {
  mother('Madre'),
  father('Padre'),
  child('Hijo o hija'),
  sibling('Hermano o hermana'),
  spouse('Pareja'),
  grandparent('Abuelo o abuela'),
  grandchild('Nieto o nieta'),
  other('Otro');

  const Relation(this.label);
  final String label;

  /// Si la relación suele ser biológica por defecto al registrarla.
  bool get defaultBiological => this != Relation.spouse && this != Relation.other;
}

class KinshipLink {
  const KinshipLink({required this.personId, required this.relation, required this.biological});

  /// La otra persona.
  final String personId;

  /// Qué es la otra persona para esta (p. ej. mother = la otra es su madre).
  final Relation relation;
  final bool biological;

  Map<String, Object> toJson() => {'personId': personId, 'relation': relation.name, 'biological': biological};

  static KinshipLink? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rel = Relation.values.asNameMap()[raw['relation']];
    final pid = raw['personId'];
    if (rel == null || pid is! String) return null;
    return KinshipLink(personId: pid, relation: rel, biological: raw['biological'] == true);
  }
}

/// Relación inversa: si B es [relation] de A, ¿qué es A para B?
/// [sexOfA] ('female'/'male'/otro) decide madre/padre cuando A es progenitor.
Relation inverseOf(Relation relation, String sexOfA) => switch (relation) {
      Relation.mother || Relation.father => Relation.child,
      Relation.child => sexOfA == 'female'
          ? Relation.mother
          : sexOfA == 'male'
              ? Relation.father
              : Relation.other,
      Relation.sibling => Relation.sibling,
      Relation.spouse => Relation.spouse,
      Relation.grandparent => Relation.grandchild,
      Relation.grandchild => Relation.grandparent,
      Relation.other => Relation.other,
    };

/// Reemplaza (o agrega) el vínculo con la misma persona.
List<KinshipLink> upsertLink(List<KinshipLink> links, KinshipLink link) =>
    [...links.where((l) => l.personId != link.personId), link];

List<KinshipLink> removeLink(List<KinshipLink> links, String personId) =>
    links.where((l) => l.personId != personId).toList();
