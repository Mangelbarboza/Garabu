import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:google_sign_in/google_sign_in.dart';
import '../../../core/services/home_widget_service.dart';
import '../domain/user_model.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

final authStateProvider = StreamProvider<UserModel?>((ref) {
  final repo = ref.watch(authRepositoryProvider);
  return repo.authStateChanges;
});

final currentUserProvider = StateProvider<UserModel?>((ref) {
  final authState = ref.watch(authStateProvider);
  return authState.value;
});

class AuthRepository {
  final FirebaseAuth? _auth;
  final FirebaseFirestore? _firestore;

  // StreamController para soporte reactivo con Firebase o modo de prueba local
  final _controller = StreamController<UserModel?>.broadcast();
  UserModel? _currentMockUser;

  AuthRepository()
      : _auth = Firebase.apps.isNotEmpty ? FirebaseAuth.instance : null,
        _firestore = Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null;

  Stream<UserModel?> get authStateChanges {
    if (_auth == null || _firestore == null) {
      return _controller.stream;
    }
    return _auth!.authStateChanges().asyncMap((User? user) async {
      if (user == null) {
        _currentMockUser = null;
        return null;
      }
      try {
        final userDoc = await _firestore!.collection('users').doc(user.uid).get();
        if (userDoc.exists && userDoc.data() != null) {
          final model = UserModel.fromMap(userDoc.data()!, user.uid);
          _currentMockUser = model;
          return model;
        }
        final fallbackUser = UserModel(
          id: user.uid,
          name: (user.displayName != null && user.displayName!.isNotEmpty)
              ? user.displayName!
              : (user.email?.split('@').first ?? 'Usuario'),
          email: user.email ?? '',
          age: 18,
          createdAt: DateTime.now(),
        );
        await _firestore!.collection('users').doc(user.uid).set(
          fallbackUser.toMap(),
          SetOptions(merge: true),
        );
        _currentMockUser = fallbackUser;
        return fallbackUser;
      } catch (e) {
        debugPrint('Error obteniendo perfil: $e');
        return UserModel(
          id: user.uid,
          name: user.displayName ?? 'Usuario',
          email: user.email ?? '',
          age: 18,
          createdAt: DateTime.now(),
        );
      }
    });
  }

  UserModel? get currentUser {
    if (_auth != null && _auth!.currentUser != null) {
      return _currentMockUser ?? UserModel(
        id: _auth!.currentUser!.uid,
        name: _auth!.currentUser!.displayName ?? 'Usuario',
        email: _auth!.currentUser!.email ?? '',
        age: 18,
        createdAt: DateTime.now(),
      );
    }
    return _currentMockUser;
  }

  Future<UserModel> registerWithEmail({
    required String email,
    required String password,
    required String name,
    required int age,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanName = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    final safeAge = age.clamp(13, 110);
    if (_auth != null && _firestore != null) {
      final credential = await _auth!.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );
      await credential.user?.updateDisplayName(cleanName);

      final newUser = UserModel(
        id: credential.user!.uid,
        name: cleanName,
        email: cleanEmail,
        age: safeAge,
        createdAt: DateTime.now(),
      );

      await _firestore!.collection('users').doc(newUser.id).set(newUser.toMap());
      _currentMockUser = newUser;
      _controller.add(newUser);
      return newUser;
    } else {
      // Modo local / Fallback para ejecución inmediata sin configuración de Firebase
      final newUser = UserModel(
        id: 'usr_${DateTime.now().millisecondsSinceEpoch}',
        name: cleanName,
        email: cleanEmail,
        age: safeAge,
        createdAt: DateTime.now(),
      );
      _currentMockUser = newUser;
      _controller.add(newUser);
      return newUser;
    }
  }

  Future<UserModel?> signIn({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (_auth != null && _firestore != null) {
      final credential = await _auth!.signInWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );
      final doc = await _firestore!.collection('users').doc(credential.user!.uid).get();
      if (doc.exists && doc.data() != null) {
        final user = UserModel.fromMap(doc.data()!, doc.id);
        _currentMockUser = user;
        _controller.add(user);
        return user;
      } else {
        final fallback = UserModel(
          id: credential.user!.uid,
          name: (credential.user!.displayName != null && credential.user!.displayName!.isNotEmpty)
              ? credential.user!.displayName!
              : (credential.user!.email?.split('@').first ?? 'Usuario'),
          email: credential.user!.email ?? cleanEmail,
          age: 18,
          createdAt: DateTime.now(),
        );
        await _firestore!.collection('users').doc(credential.user!.uid).set(
          fallback.toMap(),
          SetOptions(merge: true),
        );
        _currentMockUser = fallback;
        _controller.add(fallback);
        return fallback;
      }
    } else {
      final mock = UserModel(
        id: 'usr_demo_1',
        name: cleanEmail.split('@').first,
        email: cleanEmail,
        age: 20,
        createdAt: DateTime.now(),
      );
      _currentMockUser = mock;
      _controller.add(mock);
      return mock;
    }
  }

  Future<UserModel?> signInWithGoogle() async {
    if (_auth != null && _firestore != null) {
      UserCredential credential;
      if (kIsWeb) {
        final googleProvider = GoogleAuthProvider()
          ..addScope('email')
          ..addScope('profile')
          ..setCustomParameters({'prompt': 'select_account'});
        try {
          credential = await _auth!.signInWithPopup(googleProvider);
        } on FirebaseAuthException catch (e) {
          if (e.code == 'popup-blocked' ||
              e.code == 'operation-not-supported-in-this-environment') {
            await _auth!.signInWithRedirect(googleProvider);
            return null;
          }
          rethrow;
        }
      } else {
        // Android / iOS: selector nativo oficial de cuentas Google (sin pestañas externas rotas)
        final googleSignIn = GoogleSignIn(scopes: const ['email', 'profile']);
        final googleUser = await googleSignIn.signIn();
        if (googleUser == null) {
          return null; // El usuario cerró el selector
        }
        final googleAuth = await googleUser.authentication;
        if (googleAuth.idToken == null && googleAuth.accessToken == null) {
          throw FirebaseAuthException(
            code: 'google-missing-token',
            message: 'No se recibió token de Google.',
          );
        }
        final oauthCred = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );
        credential = await _auth!.signInWithCredential(oauthCred);
      }

      final user = credential.user;
      if (user == null) return null;

      final doc = await _firestore!.collection('users').doc(user.uid).get();
      if (doc.exists && doc.data() != null) {
        final userModel = UserModel.fromMap(doc.data()!, user.uid);
        _currentMockUser = userModel;
        _controller.add(userModel);
        return userModel;
      } else {
        final newUser = UserModel(
          id: user.uid,
          name: (user.displayName != null && user.displayName!.isNotEmpty)
              ? user.displayName!.trim()
              : (user.email?.split('@').first ?? 'Usuario'),
          email: (user.email ?? '').trim().toLowerCase(),
          age: 18,
          createdAt: DateTime.now(),
        );
        await _firestore!.collection('users').doc(user.uid).set(
          newUser.toMap(),
          SetOptions(merge: true),
        );
        _currentMockUser = newUser;
        _controller.add(newUser);
        return newUser;
      }
    } else {
      final mock = UserModel(
        id: 'usr_google_demo',
        name: 'Google User',
        email: 'user@gmail.com',
        age: 21,
        createdAt: DateTime.now(),
      );
      _currentMockUser = mock;
      _controller.add(mock);
      return mock;
    }
  }

  Future<void> updateUserCoupleId(String userId, String? coupleId) async {
    if (_firestore != null) {
      await _firestore!.collection('users').doc(userId).set(
        {'coupleId': coupleId},
        SetOptions(merge: true),
      );
    }
    if (_currentMockUser != null && _currentMockUser!.id == userId) {
      _currentMockUser = UserModel(
        id: _currentMockUser!.id,
        name: _currentMockUser!.name,
        email: _currentMockUser!.email,
        age: _currentMockUser!.age,
        coupleId: coupleId,
        createdAt: _currentMockUser!.createdAt,
      );
      _controller.add(_currentMockUser);
    }
  }

  Future<void> clearUserCoupleId(String userId) async {
    await updateUserCoupleId(userId, null);
    await HomeWidgetService.clearPetWidget();
  }

  Future<void> signOut() async {
    await HomeWidgetService.clearPetWidget();
    if (!kIsWeb) {
      try {
        await GoogleSignIn().signOut();
      } catch (_) {}
    }
    if (_auth != null) {
      await _auth!.signOut();
    }
    _currentMockUser = null;
    _controller.add(null);
  }

  Future<void> deleteAccount() async {
    final currentUid = _auth?.currentUser?.uid ?? _currentMockUser?.id;
    if (_auth != null && _auth!.currentUser != null) {
      final lastSignIn = _auth!.currentUser!.metadata.lastSignInTime;
      if (lastSignIn == null ||
          DateTime.now().difference(lastSignIn) > const Duration(minutes: 5)) {
        throw FirebaseAuthException(code: 'requires-recent-login');
      }
      if (_firestore != null && currentUid != null) {
        await _firestore!.collection('users').doc(currentUid).delete();
      }
      await _auth!.currentUser!.delete();
    }
    await HomeWidgetService.clearPetWidget();
    _currentMockUser = null;
    _controller.add(null);
  }
}
