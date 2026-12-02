import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../domain/auth_repository.dart';
import '../domain/auth_user.dart';

/// Autenticación con Google sobre Firebase Auth.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    GoogleSignIn? googleSignIn,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _google = googleSignIn ?? GoogleSignIn.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final GoogleSignIn _google;
  Future<void>? _googleReady;

  static AuthUser? _map(User? user) => user == null
      ? null
      : AuthUser(uid: user.uid, displayName: user.displayName, email: user.email);

  @override
  Stream<AuthUser?> authStateChanges() => _auth.authStateChanges().map(_map);

  @override
  AuthUser? get currentUser => _map(_auth.currentUser);

  @override
  Future<AuthUser?> signInWithGoogle() async {
    // En Android el client id se toma de google-services.json (default_web_client_id).
    await (_googleReady ??= _google.initialize());

    final GoogleSignInAccount account;
    try {
      account = await _google.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }

    final credential = GoogleAuthProvider.credential(
      idToken: account.authentication.idToken,
    );
    final result = await _auth.signInWithCredential(credential);
    final user = result.user!;

    // Perfil de la cuenta: solo identidad, nunca datos médicos.
    await _firestore.doc('users/${user.uid}').set({
      'email': user.email,
      'displayName': user.displayName,
      'lastSignInAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    return _map(user);
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    await _google.signOut();
  }
}
