import 'package:firebase_auth/firebase_auth.dart';

import '../features/auth/domain/auth_repository.dart';
import '../features/auth/domain/auth_user.dart';

/// Ingreso con Google en el navegador (ventana emergente de Firebase Auth), para el portal.
/// No escribe nada en Firestore: el portal solo lee y llama a las funciones del administrador.
class WebAuthRepository implements AuthRepository {
  WebAuthRepository({FirebaseAuth? auth}) : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  static AuthUser? _map(User? u) =>
      u == null ? null : AuthUser(uid: u.uid, displayName: u.displayName, email: u.email);

  @override
  Stream<AuthUser?> authStateChanges() => _auth.authStateChanges().map(_map);

  @override
  AuthUser? get currentUser => _map(_auth.currentUser);

  @override
  Future<AuthUser?> signInWithGoogle() async {
    try {
      final r = await _auth.signInWithPopup(
        GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'}),
      );
      return _map(r.user);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'popup-closed-by-user' || e.code == 'cancelled-popup-request') return null;
      rethrow;
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
