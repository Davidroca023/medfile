import 'package:cloud_functions/cloud_functions.dart';

import '../domain/software_access.dart';
import '../../../core/errors.dart';

/// Todo pasa por Cloud Functions: la app nunca lee proveedores, códigos ni tokens (D23).
class SoftwareRepository {
  SoftwareRepository({FirebaseFunctions? functions})
      : _functions = functions ?? FirebaseFunctions.instanceFor(region: 'us-east1');

  final FirebaseFunctions _functions;

  Future<Map<String, dynamic>> _call(String name, Map<String, Object?> data) async {
    try {
      final r = await _functions.httpsCallable(name).call<Object?>(data);
      return Map<String, dynamic>.from((r.data as Map?) ?? const {});
    } on FirebaseFunctionsException catch (e) {
      // Los mensajes del servidor están en español y no contienen datos médicos.
      throw SoftwareException(callableErrorMessage(e.code, e.message));
    }
  }

  Future<SoftwareRequest> lookup(String code) async {
    final d = await _call('lookupDeviceGrant', {'userCode': code});
    return SoftwareRequest(
      clientName: d['clientName'] as String? ?? 'Software',
      nit: d['nit'] as String?,
      verified: d['verified'] == true,
      organization: SoftwareOrganization.fromJson(d['organization']),
    );
  }

  Future<DateTime?> approve({
    required String code,
    required String personId,
    required List<String> sections,
    required bool files,
    required bool includeSensitive,
    required int days,
  }) async {
    final d = await _call('approveDeviceGrant', {
      'userCode': code,
      'personId': personId,
      'sections': sections,
      'files': files,
      'includeSensitive': includeSensitive,
      'days': days,
    });
    return DateTime.tryParse(d['validUntil'] as String? ?? '');
  }

  Future<void> deny(String code) => _call('denyDeviceGrant', {'userCode': code});

  Future<List<SoftwareAccess>> list(String personId) async {
    final d = await _call('listClientAccess', {'personId': personId});
    return [
      for (final a in (d['accesses'] as List? ?? const []).cast<Map>())
        SoftwareAccess(
          consentId: a['consentId'] as String,
          clientName: a['clientName'] as String? ?? 'Software',
          sections: (a['sections'] as List? ?? const []).cast<String>(),
          files: a['files'] == true,
          organization: SoftwareOrganization.fromJson(a['organization']),
          validUntil: DateTime.tryParse(a['validUntil'] as String? ?? '')?.toLocal(),
        ),
    ];
  }

  Future<void> revoke(String personId, String consentId) =>
      _call('revokeClientAccess', {'personId': personId, 'consentId': consentId});

  Future<List<AccessLogEntry>> accessLog(String personId) async {
    final d = await _call('listAccessLog', {'personId': personId});
    return [
      for (final e in (d['entries'] as List? ?? const []).cast<Map>())
        AccessLogEntry(
          who: e['who'] as String? ?? '',
          kind: e['kind'] as String? ?? 'link',
          at: DateTime.tryParse(e['at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
          what: (e['what'] as List? ?? const []).cast<String>(),
        ),
    ];
  }
}
