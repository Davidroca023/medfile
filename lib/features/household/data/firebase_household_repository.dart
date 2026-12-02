import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../domain/household.dart';

/// Lectura directa de Firestore; las escrituras pasan por Cloud Functions,
/// porque solo el servidor crea personas y consentimientos (arquitectura §6).
class FirebaseHouseholdRepository implements HouseholdRepository {
  FirebaseHouseholdRepository({FirebaseFirestore? firestore, FirebaseFunctions? functions})
      : _db = firestore ?? FirebaseFirestore.instance,
        _functions = functions ?? FirebaseFunctions.instanceFor(region: 'us-east1');

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  @override
  Stream<String?> watchHouseholdId(String uid) =>
      _db.doc('users/$uid').snapshots().map((snap) {
        final ids = (snap.data()?['householdIds'] as List?)?.cast<String>() ?? const [];
        return ids.isEmpty ? null : ids.first;
      });

  @override
  Stream<List<HouseholdMember>> watchMembers(String householdId) => _db
      .collection('households/$householdId/memberships')
      .snapshots()
      .map((snap) => snap.docs.map((d) {
            final data = d.data();
            return HouseholdMember(
              personId: d.id,
              displayName: (data['displayName'] as String?) ?? '',
              role: MemberRole.values.asNameMap()[data['role']] ?? MemberRole.dependent,
            );
          }).toList()
            ..sort((a, b) => a.role.index != b.role.index
                ? a.role.index.compareTo(b.role.index)
                : a.displayName.compareTo(b.displayName)));

  Future<void> _call(String name, Map<String, Object> data) async {
    try {
      await _functions.httpsCallable(name).call<Object?>(data);
    } on FirebaseFunctionsException catch (e) {
      // Los mensajes del servidor ya están en español y no contienen datos médicos.
      throw HouseholdException(e.message ?? 'No se pudo completar la operación.');
    }
  }

  @override
  Future<void> createHousehold({required String name, required PersonInput self}) =>
      _call('createHousehold', {'name': name.trim(), 'self': self.toJson()});

  @override
  Future<void> addDependent({required String householdId, required PersonInput person}) =>
      _call('createPerson', {'householdId': householdId, 'person': person.toJson()});
}
