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
    // Escucha en vivo FirebaseAuth + el documento users/{uid} en Firestore
    // para que coupleId y la Guardería en Pausa se reflejen al instante en AppRouter.
    late StreamController<UserModel?> combined;
    StreamSubscription<User?>? authSub;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? docSub;

    combined = StreamController<UserModel?>(
      onListen: () {
        authSub = _auth!.authStateChanges().listen((User? user) {
          docSub?.cancel();
          docSub = null;
          if (user == null) {
            _currentMockUser = null;
            if (!combined.isClosed) combined.add(null);
            return;
          }
          final docRef = _firestore!.collection('users').doc(user.uid);
          docSub = docRef.snapshots().listen(
            (snap) async {
              if (snap.exists && snap.data() != null) {
                final model = UserModel.fromMap(snap.data()!, user.uid);
                _currentMockUser = model;
                if (!combined.isClosed) combined.add(model);
              } else {
                final fallbackUser = UserModel(
                  id: user.uid,
                  name: (user.displayName != null && user.displayName!.isNotEmpty)
                      ? user.displayName!
                      : (user.email?.split('@').first ?? 'Usuario'),
                  email: user.email ?? '',
                  age: 18,
                  createdAt: DateTime.now().toUtc(),
                );
                _currentMockUser = fallbackUser;
                unawaited(
                  docRef.set(fallbackUser.toMap(), SetOptions(merge: true)).catchError((_) {}),
                );
                if (!combined.isClosed) combined.add(fallbackUser);
              }
            },
            onError: (e) {
              debugPrint('Error escuchando perfil: $e');
              if (_currentMockUser != null && !combined.isClosed) {
                combined.add(_currentMockUser);
              }
            },
          );
        });
      },
      onCancel: () async {
        await docSub?.cancel();
        await authSub?.cancel();
      },
    );
    return combined.stream;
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
      _currentMockUser = _currentMockUser!.copyWith(
        coupleId: coupleId,
        clearCoupleId: coupleId == null,
      );
      _controller.add(_currentMockUser);
    }
  }

  /// Guardería en Pausa: archiva el Garabu personal de un usuario soltero (sin borrarlo)
  /// y enlaza su cuenta al nuevo `newCoupleId` (pareja o visita 24h).
  Future<void> archiveSoloAndSwitchToCouple({
    required String userId,
    required String soloCoupleId,
    String? soloPetId,
    String? soloPetName,
    required String newCoupleId,
  }) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    if (_firestore != null) {
      if (soloPetId != null && soloPetId.isNotEmpty) {
        // Congelar los vitales del Garabu en pausa para que nunca pase hambre ni sueño
        try {
          await _firestore!.collection('pets').doc(soloPetId).set({
            'isArchivedPaused': true,
            'updatedAt': nowIso,
          }, SetOptions(merge: true));
        } catch (_) {}
      }
      await _firestore!.collection('users').doc(userId).set({
        'coupleId': newCoupleId,
        'archivedSoloCoupleId': soloCoupleId,
        'archivedSoloPetId': soloPetId,
        'archivedSoloPetName': soloPetName,
      }, SetOptions(merge: true));
    }
    if (_currentMockUser != null && _currentMockUser!.id == userId) {
      _currentMockUser = _currentMockUser!.copyWith(
        coupleId: newCoupleId,
        archivedSoloCoupleId: soloCoupleId,
        archivedSoloPetId: soloPetId,
        archivedSoloPetName: soloPetName,
      );
      _controller.add(_currentMockUser);
    }
  }

  /// Recupera el Garabu personal guardado en la Guardería en Pausa (y reactiva sus vitales).
  /// Devuelve el `coupleId` restaurado o `null` si no había ninguno archivado.
  Future<String?> restoreArchivedSoloIfAny(String userId) async {
    String? archivedCoupleId;
    String? archivedPetId;

    if (_firestore != null) {
      final doc = await _firestore!.collection('users').doc(userId).get();
      final data = doc.data();
      archivedCoupleId = data?['archivedSoloCoupleId'] as String?;
      archivedPetId = data?['archivedSoloPetId'] as String?;
      if (archivedCoupleId == null || archivedCoupleId.isEmpty) return null;

      final nowIso = DateTime.now().toUtc().toIso8601String();
      if (archivedPetId != null && archivedPetId.isNotEmpty) {
        try {
          await _firestore!.collection('pets').doc(archivedPetId).set({
            'isArchivedPaused': false,
            'lastFedAt': nowIso,
            'lastWateredAt': nowIso,
            'lastPettedAt': nowIso,
            'lastSleptAt': nowIso,
            'updatedAt': nowIso,
          }, SetOptions(merge: true));
        } catch (_) {}
      }
      await _firestore!.collection('users').doc(userId).set({
        'coupleId': archivedCoupleId,
        'archivedSoloCoupleId': null,
        'archivedSoloPetId': null,
        'archivedSoloPetName': null,
      }, SetOptions(merge: true));
    } else if (_currentMockUser != null && _currentMockUser!.id == userId) {
      archivedCoupleId = _currentMockUser!.archivedSoloCoupleId;
      if (archivedCoupleId == null || archivedCoupleId.isEmpty) return null;
    }

    if (_currentMockUser != null && _currentMockUser!.id == userId && archivedCoupleId != null) {
      _currentMockUser = _currentMockUser!.copyWith(
        coupleId: archivedCoupleId,
        clearArchivedSolo: true,
      );
      _controller.add(_currentMockUser);
    }
    return archivedCoupleId;
  }

  /// Limpia `coupleId`; si `restoreArchivedSolo` es true y tenía un Garabu en Guardería en Pausa,
  /// lo restaura automáticamente en lugar de dejarlo sin mascota.
  Future<String?> clearUserCoupleId(
    String userId, {
    bool restoreArchivedSolo = true,
  }) async {
    await HomeWidgetService.clearPetWidget();
    if (restoreArchivedSolo) {
      final restored = await restoreArchivedSoloIfAny(userId);
      if (restored != null) return restored;
    }
    await updateUserCoupleId(userId, null);
    return null;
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

  /// Elimina la cuenta de forma segura:
  /// 1) Verifica inicio de sesión reciente (< 5 min).
  /// 2) Transfiere la custodia limpia a la pareja sobreviviente (si existe) para no dejarla atrapada.
  /// 3) Respalda `users/{uid}` antes de borrar y lo restaura automáticamente si FirebaseAuth rechaza `delete()`.
  Future<void> deleteAccount() async {
    final currentUid = _auth?.currentUser?.uid ?? _currentMockUser?.id;
    if (_auth != null && _auth!.currentUser != null) {
      final lastSignIn = _auth!.currentUser!.metadata.lastSignInTime;
      if (lastSignIn == null ||
          DateTime.now().toUtc().difference(lastSignIn.toUtc()) > const Duration(minutes: 5)) {
        throw FirebaseAuthException(code: 'requires-recent-login');
      }

      Map<String, dynamic>? userBackup;
      if (_firestore != null && currentUid != null) {
        final userRef = _firestore!.collection('users').doc(currentUid);
        final userSnap = await userRef.get();
        userBackup = userSnap.data();

        // Liberar a la pareja sobreviviente para que conserve la mascota y siga su racha sin bloqueos
        final coupleId = userBackup?['coupleId'] as String?;
        if (coupleId != null && coupleId.isNotEmpty) {
          try {
            final coupleRef = _firestore!.collection('couples').doc(coupleId);
            final coupleSnap = await coupleRef.get();
            final cData = coupleSnap.data();
            if (cData != null) {
              final u1 = cData['user1Id'] as String?;
              final u2 = cData['user2Id'] as String?;
              final guest = cData['guestVisitUserId'] as String?;
              final nowIso = DateTime.now().toUtc().toIso8601String();
              if (guest == currentUid) {
                await coupleRef.set({
                  'guestVisitUserId': null,
                  'guestVisitUserName': null,
                  'guestVisitCode': null,
                  'guestVisitExpiresAt': null,
                  'lastInteraction': nowIso,
                }, SetOptions(merge: true));
              } else if (u1 == currentUid && u2 != null && u2.isNotEmpty) {
                await coupleRef.set({
                  'user1Id': u2,
                  'user1Name': cData['user2Name'] ?? 'Usuario',
                  'user2Id': null,
                  'user2Name': null,
                  'memberIds': [u2],
                  'originMode': 'solo',
                  'creatorUserId': u2,
                  'activeCustodyRequest': null,
                  'lastInteraction': nowIso,
                }, SetOptions(merge: true));
              } else if (u2 == currentUid && u1 != null && u1.isNotEmpty) {
                await coupleRef.set({
                  'user2Id': null,
                  'user2Name': null,
                  'memberIds': [u1],
                  'originMode': 'solo',
                  'creatorUserId': u1,
                  'activeCustodyRequest': null,
                  'lastInteraction': nowIso,
                }, SetOptions(merge: true));
              }
            }
          } catch (e) {
            debugPrint('Aviso limpiando sala en deleteAccount: $e');
          }
        }

        await userRef.delete();
        try {
          await _auth!.currentUser!.delete();
        } catch (e) {
          // Si FirebaseAuth rechazó el borrado, restaurar inmediatamente el documento del usuario
          if (userBackup != null) {
            try {
              await userRef.set(userBackup);
            } catch (_) {}
          }
          rethrow;
        }
      } else {
        await _auth!.currentUser!.delete();
      }
    }
    await HomeWidgetService.clearPetWidget();
    _currentMockUser = null;
    _controller.add(null);
  }
}
