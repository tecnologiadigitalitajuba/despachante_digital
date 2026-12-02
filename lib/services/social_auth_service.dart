import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

class SocialAuthService {
  SocialAuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Future<UserCredential> signInWithGoogle() async {
    if (kIsWeb) {
      return _signIn(GoogleAuthProvider());
    }

    // Mobile (Android / iOS) using google_sign_in package
    final googleSignIn = GoogleSignIn();
    final googleUser = await googleSignIn.signIn();
    if (googleUser == null) {
      throw StateError('Login com Google cancelado pelo usuário.');
    }
    final googleAuth = await googleUser.authentication;
    final accessToken = googleAuth.accessToken;
    final idToken = googleAuth.idToken;

    if (idToken == null && accessToken == null) {
      throw StateError('Não foi possível obter as credenciais do Google.');
    }

    final credential = GoogleAuthProvider.credential(
      accessToken: accessToken,
      idToken: idToken,
    );

    final currentUser = _auth.currentUser;
    UserCredential userCredential;
    if (currentUser?.isAnonymous == true) {
      try {
        userCredential = await currentUser!.linkWithCredential(credential);
      } on FirebaseAuthException catch (error) {
        if (error.code != 'credential-already-in-use') rethrow;
        userCredential = await _auth.signInWithCredential(credential);
      }
    } else {
      userCredential = await _auth.signInWithCredential(credential);
    }

    final user = userCredential.user;
    if (user != null) {
      final userReference = _firestore.collection('usuarios').doc(user.uid);
      final userSnapshot = await userReference.get();
      await userReference.set({
        'nome': user.displayName ?? googleUser.displayName ?? '',
        'email': user.email ?? googleUser.email,
        'provedor': 'google.com',
        'atualizadoEm': FieldValue.serverTimestamp(),
        if (!userSnapshot.exists) ...{
          'papel': 'cliente',
          'criadoEm': FieldValue.serverTimestamp(),
        },
      }, SetOptions(merge: true));
    }

    return userCredential;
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
        credential = kIsWeb
            ? await currentUser!.linkWithPopup(provider)
            : await currentUser!.linkWithProvider(provider);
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
