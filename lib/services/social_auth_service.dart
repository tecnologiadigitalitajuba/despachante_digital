import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class SocialAuthService {
  SocialAuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Future<UserCredential> signInWithGoogle() {
    return _signIn(GoogleAuthProvider());
  }

  Future<UserCredential> signInWithApple() {
    final provider = AppleAuthProvider()
      ..addScope('email')
      ..addScope('name');
    return _signIn(provider);
  }

  Future<UserCredential> signInWithFacebook() {
    final provider = FacebookAuthProvider()..addScope('email');
    return _signIn(provider);
  }

  Future<UserCredential> _signIn(AuthProvider provider) async {
    final currentUser = _auth.currentUser;
    UserCredential credential;
    if (currentUser?.isAnonymous == true) {
      try {
        credential = await currentUser!.linkWithProvider(provider);
      } on FirebaseAuthException catch (error) {
        if (error.code != 'credential-already-in-use') rethrow;
        credential = kIsWeb
            ? await _auth.signInWithPopup(provider)
            : await _auth.signInWithProvider(provider);
      }
    } else {
      credential = kIsWeb
          ? await _auth.signInWithPopup(provider)
          : await _auth.signInWithProvider(provider);
    }
    final user = credential.user;
    if (user == null) {
      throw StateError('O provedor não retornou um usuário autenticado.');
    }

    final userReference = _firestore.collection('usuarios').doc(user.uid);
    final userSnapshot = await userReference.get();
    await userReference.set({
      'nome': user.displayName ?? '',
      'email': user.email ?? '',
      'provedor': provider.providerId,
      'atualizadoEm': FieldValue.serverTimestamp(),
      if (!userSnapshot.exists) ...{
        'papel': 'cliente',
        'criadoEm': FieldValue.serverTimestamp(),
      },
    }, SetOptions(merge: true));

    return credential;
  }
}
