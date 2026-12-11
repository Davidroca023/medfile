// Registro nuevo de FCM por identificador de instalación (FID, D41): register/onRegistered, y el
// servidor envía con `fids`. Los teléfonos con la versión anterior siguen en users/{uid}.fcmTokens hasta
// que actualicen; al actualizar, este teléfono quita su token clásico para no recibir el aviso dos veces.
// getToken solo se usa para esa limpieza (no se llama deleteToken, que es del registro clásico).
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../household/presentation/household_providers.dart';

/// Notificaciones al teléfono (D20, D41). Guarda el FID de este teléfono en users/{uid}.fcmFids
/// para que el servidor avise (mayoría de edad, revisión del cuidado). Los mensajes nunca llevan
/// nombres ni datos médicos: solo invitan a abrir la app.
class PushService {
  PushService({FirebaseMessaging? messaging, FirebaseFirestore? firestore})
    : _messaging = messaging ?? FirebaseMessaging.instance,
      _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseMessaging _messaging;
  final FirebaseFirestore _db;
  StreamSubscription<String>? _registered;
  String? _fid;

  Future<void> register(String uid) async {
    final settings = await _messaging.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) return;
    await _registered?.cancel();
    _registered = _messaging.onRegistered.listen((fid) {
      _fid = fid;
      _update(uid, 'fcmFids', FieldValue.arrayUnion([fid]));
    });
    await _messaging.register();
    await _dropLegacyToken(uid);
  }

  /// Si la cuenta aún tiene tokens clásicos, quita el de este teléfono (ya avisa por FID).
  Future<void> _dropLegacyToken(String uid) async {
    final legacy = (await _db.doc('users/$uid').get()).data()?['fcmTokens'];
    if (legacy is! List || legacy.isEmpty) return;
    final token = await _messaging.getToken();
    if (token != null && legacy.contains(token)) {
      await _update(uid, 'fcmTokens', FieldValue.arrayRemove([token]));
    }
  }

  Future<void> _update(String uid, String field, FieldValue value) async {
    try {
      await _db.doc('users/$uid').update({field: value});
    } catch (e) {
      debugPrint('No se pudo guardar el registro de avisos: ${e.runtimeType}');
    }
  }

  /// Al cerrar sesión: este teléfono deja de recibir avisos de esa cuenta.
  Future<void> unregister(String uid) async {
    try {
      await _registered?.cancel();
      _registered = null;
      await _dropLegacyToken(uid);
      // El error de espera se atiende de una vez: si ya se conoce el FID, este futuro no se usa.
      final unregistered = _messaging.onUnregistered.first
          .timeout(const Duration(seconds: 5))
          .catchError((Object _) => '');
      await _messaging.unregister();
      final fid = _fid ?? await unregistered;
      _fid = null;
      if (fid.isNotEmpty) await _update(uid, 'fcmFids', FieldValue.arrayRemove([fid]));
    } catch (e) {
      debugPrint('No se pudo quitar el registro de avisos: ${e.runtimeType}');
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
