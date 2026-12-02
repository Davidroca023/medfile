import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/kinship.dart';

/// Lee y escribe persons/{pid}.kinship. Las reglas permiten cambiarlo a quien tiene
/// permiso de escritura sobre esa persona.
class FirebaseKinshipRepository {
  FirebaseKinshipRepository({FirebaseFirestore? firestore}) : _db = firestore ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  Stream<List<KinshipLink>> watch(String personId) => _db.doc('persons/$personId').snapshots().map((s) =>
      ((s.data()?['kinship'] as List?) ?? const []).map(KinshipLink.fromJson).whereType<KinshipLink>().toList());

  Future<List<KinshipLink>> _read(String personId) async {
    final s = await _db.doc('persons/$personId').get();
    return ((s.data()?['kinship'] as List?) ?? const []).map(KinshipLink.fromJson).whereType<KinshipLink>().toList();
  }

  Future<void> _write(String personId, List<KinshipLink> links) =>
      _db.doc('persons/$personId').update({'kinship': links.map((l) => l.toJson()).toList()});

  /// Guarda el vínculo en [personId] y, si se puede, el inverso en la otra persona.
  /// Devuelve false si el inverso no se pudo guardar (sin permiso sobre la otra persona).
  Future<bool> link({
    required String personId,
    required String sexOfPerson,
    required KinshipLink link,
  }) async {
    await _write(personId, upsertLink(await _read(personId), link));
    try {
      final other = await _read(link.personId);
      await _write(
        link.personId,
        upsertLink(other, KinshipLink(
          personId: personId,
          relation: inverseOf(link.relation, sexOfPerson),
          biological: link.biological,
        )),
      );
      return true;
    } on FirebaseException {
      return false;
    }
  }

  Future<void> unlink({required String personId, required String otherId}) async {
    await _write(personId, removeLink(await _read(personId), otherId));
    try {
      await _write(otherId, removeLink(await _read(otherId), personId));
    } on FirebaseException {
      // Sin permiso sobre la otra persona: su lado queda como está.
    }
  }
}
