import 'package:flutter_test/flutter_test.dart';

import 'package:medfile/features/household/domain/kinship.dart';

void main() {
  test('relación inversa', () {
    // Mamá es "madre" de la hija → la hija es "hija" de mamá.
    expect(inverseOf(Relation.mother, 'female'), Relation.child);
    // La hija (A) dice que B es su "hijo/hija"... no aplica; caso real: papá (A) registra a la hija como "child".
    expect(inverseOf(Relation.child, 'male'), Relation.father);
    expect(inverseOf(Relation.child, 'female'), Relation.mother);
    expect(inverseOf(Relation.child, 'other'), Relation.other);
    expect(inverseOf(Relation.spouse, 'male'), Relation.spouse);
    expect(inverseOf(Relation.grandparent, 'female'), Relation.grandchild);
  });

  test('la pareja no es biológica por defecto; madre y hermanos sí', () {
    expect(Relation.spouse.defaultBiological, isFalse);
    expect(Relation.mother.defaultBiological, isTrue);
    expect(Relation.sibling.defaultBiological, isTrue);
  });

  test('un solo vínculo por persona: agregar reemplaza, quitar elimina', () {
    var links = upsertLink(const [], const KinshipLink(personId: 'p2', relation: Relation.sibling, biological: true));
    links = upsertLink(links, const KinshipLink(personId: 'p2', relation: Relation.other, biological: false));
    expect(links.single.relation, Relation.other);
    expect(removeLink(links, 'p2'), isEmpty);
  });

  test('ida y vuelta JSON; datos inválidos se ignoran', () {
    const l = KinshipLink(personId: 'p3', relation: Relation.father, biological: true);
    final back = KinshipLink.fromJson(l.toJson())!;
    expect((back.personId, back.relation, back.biological), ('p3', Relation.father, true));
    expect(KinshipLink.fromJson({'personId': 'x', 'relation': 'nope'}), isNull);
  });
}
