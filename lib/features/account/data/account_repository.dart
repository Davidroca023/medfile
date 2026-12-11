import 'package:cloud_functions/cloud_functions.dart';
import '../../../core/errors.dart';

/// Una historia en el plan de borrado (D27).
class DeletionEntry {
  const DeletionEntry({required this.personId, required this.fullName, this.reason});
  final String personId;
  final String fullName;

  /// 'self' (la propia), 'dependent' (menor) o 'cared' (adulto a cargo).
  final String? reason;

  String get reasonLabel => switch (reason) {
        'self' => 'Tu historia',
        'dependent' => 'Menor sin otro acudiente',
        'cared' => 'Adulto a cargo sin otro responsable',
        _ => '',
      };
}

class DeletionPlan {
  const DeletionPlan({required this.deleted, required this.kept});
  final List<DeletionEntry> deleted;
  final List<DeletionEntry> kept;
}

class AccountException implements Exception {
  const AccountException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Eliminar la cuenta lo hace el servidor (D27): la app nunca borra historias directamente.
class AccountRepository {
  AccountRepository({FirebaseFunctions? functions})
      : _functions = functions ?? FirebaseFunctions.instanceFor(region: 'us-east1');

  final FirebaseFunctions _functions;

  Future<Map<String, dynamic>> _call(String name, Map<String, Object?> data) async {
    try {
      final r = await _functions.httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(minutes: 5)))
          .call<Object?>(data);
      return Map<String, dynamic>.from((r.data as Map?) ?? const {});
    } on FirebaseFunctionsException catch (e) {
      throw AccountException(callableErrorMessage(e.code, e.message));
    }
  }

  static List<DeletionEntry> _entries(Object? raw) => [
        for (final e in (raw as List?) ?? const [])
          if (e is Map)
            DeletionEntry(
              personId: e['personId'] as String? ?? '',
              fullName: e['fullName'] as String? ?? '',
              reason: e['reason'] as String?,
            ),
      ];

  Future<DeletionPlan> plan() async {
    final d = await _call('planAccountDeletion', const {});
    return DeletionPlan(deleted: _entries(d['deleted']), kept: _entries(d['kept']));
  }

  Future<void> deleteAccount() => _call('deleteAccount', const {'confirm': 'ELIMINAR'});
}
