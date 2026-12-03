// Se usan los tokens clásicos de FCM (getToken/onTokenRefresh), que firebase-admin envía con
// sendEachForMulticast. El registro nuevo por FID (register/onRegistered) exige otro envío en el servidor;
// se migrará cuando firebase-admin lo soporte.
// ignore_for_file: deprecated_member_use
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../household/presentation/household_providers.dart';

/// Notificaciones al teléfono (D20). Guarda el token de este teléfono en users/{uid}.fcmTokens
/// para que el servidor avise (mayoría de edad, revisión del cuidado). Los mensajes nunca llevan
/// nombres ni datos médicos: solo invitan a abrir la app.
class PushService {
  PushService({FirebaseMessaging? messaging, FirebaseFirestore? firestore})
      : _messaging = messaging ?? FirebaseMessaging.instance,
        _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseMessaging _messaging;
  final FirebaseFirestore _db;

  Future<void> register(String uid) async {
    final settings = await _messaging.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) return;
    final token = await _messaging.getToken();
    if (token != null) await _save(uid, token);
    _messaging.onTokenRefresh.listen((t) => _save(uid, t));
  }

  Future<void> _save(String uid, String token) =>
      _db.doc('users/$uid').update({'fcmTokens': FieldValue.arrayUnion([token])});

  /// Al cerrar sesión: este teléfono deja de recibir avisos de esa cuenta.
  Future<void> unregister(String uid) async {
    try {
      final token = await _messaging.getToken();
      if (token != null) {
        await _db.doc('users/$uid').update({'fcmTokens': FieldValue.arrayRemove([token])});
      }
      await _messaging.deleteToken();
    } catch (e) {
      debugPrint('No se pudo quitar el token de avisos: ${e.runtimeType}');
    }
  }
}

final pushServiceProvider = Provider<PushService>((ref) => PushService());

/// Registra el teléfono una vez por cuenta (se observa desde el inicio).
final pushRegistrationProvider = FutureProvider<void>((ref) async {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return;
  try {
    await ref.read(pushServiceProvider).register(uid);
  } catch (e) {
    debugPrint('No se pudo registrar el teléfono para avisos: ${e.runtimeType}');
  }
});
