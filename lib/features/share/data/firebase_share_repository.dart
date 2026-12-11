import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../domain/share_link.dart';
import '../../../core/errors.dart';

class FirebaseShareRepository implements ShareRepository {
  FirebaseShareRepository({FirebaseFirestore? firestore, FirebaseFunctions? functions})
      : _db = firestore ?? FirebaseFirestore.instance,
        _functions = functions ?? FirebaseFunctions.instanceFor(region: 'us-east1');

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  @override
  Stream<List<ShareLinkInfo>> watch(String personId) =>
      _db.collection('persons/$personId/shareLinks').snapshots().map((s) {
        final list = s.docs.map((d) {
          final x = d.data();
          final scope = (x['scope'] as Map?) ?? const {};
          return ShareLinkInfo(
            id: d.id,
            expiresAt: (x['expiresAt'] as Timestamp).toDate(),
            uses: (x['uses'] as num?)?.toInt() ?? 0,
            maxUses: (x['maxUses'] as num?)?.toInt() ?? 0,
            revoked: x['revoked'] == true,
            categories: ((scope['categories'] as List?) ?? const []).cast<String>(),
            includeRecords: scope['includeRecords'] == true,
            hasPin: x['pinHash'] != null,
            lastOpenedAt: (x['lastOpenedAt'] as Timestamp?)?.toDate(),
          );
        }).toList()
          ..sort((a, b) => b.expiresAt.compareTo(a.expiresAt));
        return list;
      });

  Future<Object?> _call(String name, Map<String, Object?> data) async {
    try {
      return (await _functions.httpsCallable(name).call<Object?>(data)).data;
    } on FirebaseFunctionsException catch (e) {
      throw ShareException(callableErrorMessage(e.code, e.message));
    }
  }

  @override
  Future<String> create(String personId, NewShareLink link) async {
    final error = validateShare(link);
    if (error != null) throw ShareException(error);
    final data = await _call('createShareLink', {
      'personId': personId,
      'categories': link.categories,
      'includeRecords': link.includeRecords,
      'includeSensitive': link.includeSensitive,
      'hours': link.hours,
      'pin': (link.pin ?? '').isEmpty ? null : link.pin,
    });
    final token = data is Map ? data['token'] as String? : null;
    if (token == null) throw const ShareException('No se pudo crear el enlace.');
    return token;
  }

  @override
  Future<void> revoke(String personId, String linkId) =>
      _call('revokeShareLink', {'personId': personId, 'linkId': linkId});
}
