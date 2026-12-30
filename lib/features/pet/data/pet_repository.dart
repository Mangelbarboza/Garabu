import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import '../domain/food_catalog.dart';
import '../domain/pet_model.dart';

const int kMaxClosetSlots = 20;

final petRepositoryProvider = Provider<PetRepository>((ref) {
  return PetRepository();
});

final currentPetProvider = StreamProvider.family<PetModel?, String>((ref, petId) {
  final repo = ref.watch(petRepositoryProvider);
  return repo.watchPet(petId);
});

class PetRepository {
  final FirebaseFirestore? _firestore;

  // Almacén en memoria para modo sin credenciales o pruebas locales
  static final Map<String, PetModel> _mockPets = {};
  static final Map<String, StreamController<PetModel?>> _mockControllers = {};
  // Caché en memoria + stream optimista 0 ms para modo Offline-First (Android/iOS/Web)
  static final Map<String, PetModel> _lastKnownPets = {};
  static final Map<String, DateTime> _lastLocalWriteAt = {};
  static final Map<String, StreamController<PetModel?>> _optimisticControllers = {};

  PetRepository()
      : _firestore = Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null;

  bool get usesFirestore => _firestore != null;

  void _emitOptimistic(String petId, PetModel pet) {
    _lastKnownPets[petId] = pet;
    _lastLocalWriteAt[petId] = DateTime.now();
    final ctrl = _optimisticControllers[petId];
    if (ctrl != null && !ctrl.isClosed) {
      ctrl.add(pet);
    }
  }

  /// Ejecuta `.update()` sin bloquear la UI (compatible con modo offline + `FieldValue.increment` + dot-notation).
  void _fireUpdate(
    DocumentReference<Map<String, dynamic>> docRef,
    Map<String, dynamic> updateData, {
    Map<String, dynamic>? fallbackMergeData,
  }) {
    unawaited(
      docRef.update(updateData).catchError((_) {
        if (fallbackMergeData != null) {
          return docRef.set(fallbackMergeData, SetOptions(merge: true)).catchError((_) {});
        }
      }),
    );
  }

  void _fireMergeSet(
    DocumentReference<Map<String, dynamic>> docRef,
    Map<String, dynamic> data,
  ) {
    unawaited(
      docRef.set(data, SetOptions(merge: true)).catchError((_) {}),
    );
  }

  Stream<PetModel?> watchPet(String petId) {
    if (_firestore != null) {
      final optCtrl = _optimisticControllers.putIfAbsent(
        petId,
        () => StreamController<PetModel?>.broadcast(),
      );
      late StreamController<PetModel?> merged;
      StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? fsSub;
      StreamSubscription<PetModel?>? optSub;

      merged = StreamController<PetModel?>(
        onListen: () {
          final cached = _lastKnownPets[petId];
          if (cached != null && !merged.isClosed) {
            merged.add(cached);
          }
          optSub = optCtrl.stream.listen((pet) {
            if (!merged.isClosed) merged.add(pet);
          });
          fsSub = _firestore!.collection('pets').doc(petId).snapshots().listen(
            (doc) {
              if (!doc.exists || doc.data() == null) {
                if (_lastKnownPets[petId] == null && !merged.isClosed) {
                  merged.add(null);
                }
                return;
              }
              final pet = PetModel.fromMap(doc.data()!, doc.id);
              // Evitar eco obsoleto del servidor justo tras un toque optimista en redes lentas
              final lastLocal = _lastLocalWriteAt[petId];
              final prev = _lastKnownPets[petId];
              if (!doc.metadata.hasPendingWrites &&
                  lastLocal != null &&
                  prev != null &&
                  DateTime.now().difference(lastLocal) < const Duration(milliseconds: 1500) &&
                  pet.updatedAt.toUtc().isBefore(prev.updatedAt.toUtc())) {
                return;
              }
              _lastKnownPets[petId] = pet;
              if (!merged.isClosed) merged.add(pet);
            },
            onError: (_) {
              final fallback = _lastKnownPets[petId];
              if (fallback != null && !merged.isClosed) {
                merged.add(fallback);
              }
            },
          );
        },
        onCancel: () async {
          await fsSub?.cancel();
          await optSub?.cancel();
        },
      );
      return merged.stream;
    } else {
      if (!_mockControllers.containsKey(petId)) {
        _mockControllers[petId] = StreamController<PetModel?>.broadcast();
      }
      Future.microtask(() {
        if (_mockPets.containsKey(petId)) {
          _mockControllers[petId]?.add(_mockPets[petId]);
        }
      });
      return _mockControllers[petId]!.stream;
    }
  }

  Future<PetModel?> getPet(String petId) async {
    if (_firestore != null) {
      return _resolveLocalPet(petId, null);
    } else {
      return _mockPets[petId];
    }
  }

  /// Guarda la imagen como Data URI Base64 directa.
  /// Esto garantiza 100% de compatibilidad en Web y Móvil sin bloqueos de CORS,
  /// asegurando que las previews y miniaturas siempre se vean instantáneamente.
  Future<String> uploadImageBytes({
    required String coupleId,
    required String filename,
    required Uint8List bytes,
  }) async {
    final base64String = base64Encode(bytes);
    return 'data:image/png;base64,$base64String';
  }

  Future<PetModel> createPet({
    required String coupleId,
    required String name,
    required Uint8List bodyBytes,
    required EyesConfig eyesConfig,
  }) async {
    final now = DateTime.now();
    final petId = _firestore != null
        ? _firestore!.collection('pets').doc().id
        : 'pet_${DateTime.now().millisecondsSinceEpoch}';

    final bodyUrl = await uploadImageBytes(
      coupleId: coupleId,
      filename: 'body_$petId.png',
      bytes: bodyBytes,
    );

    final pet = PetModel(
      id: petId,
      coupleId: coupleId,
      name: name,
      bodyImageUrl: bodyUrl,
      eyesConfig: eyesConfig,
      closet: const [],
      drawnFruits: const {},
      createdAt: now,
      updatedAt: now,
    );

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set(pet.toMap());
    } else {
      _mockPets[petId] = pet;
      _mockControllers.putIfAbsent(petId, () => StreamController.broadcast()).add(pet);
    }

    return pet;
  }

  /// Flujo inicial de creación de la primera prenda
  Future<void> updateClothes({
    required String petId,
    required String coupleId,
    required Uint8List clothesBytes,
  }) async {
    final clothesUrl = await uploadImageBytes(
      coupleId: coupleId,
      filename: 'clothes_$petId.png',
      bytes: clothesBytes,
    );

    final now = DateTime.now();
    final initialGarment = GarmentItem(
      id: 'initial_garment',
      name: 'Prenda Inicial',
      imageUrl: clothesUrl,
      createdAt: now,
    );

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'clothesImageUrl': clothesUrl,
        'activeGarmentId': 'initial_garment',
        'closet': [initialGarment.toMap()],
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          clothesImageUrl: clothesUrl,
          activeGarmentId: 'initial_garment',
          closet: [initialGarment],
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Clóset: Agregar una nueva prenda (respeta maxSlots — 20 base o 22 con hito día 14)
  Future<void> addGarment({
    required String petId,
    required String coupleId,
    required Uint8List clothesBytes,
    required String name,
    String createdBy = '',
    int maxSlots = kMaxClosetSlots,
  }) async {
    final garmentId = 'garment_${DateTime.now().microsecondsSinceEpoch}';
    final imageUrl = await uploadImageBytes(
      coupleId: coupleId,
      filename: '${garmentId}_$petId.png',
      bytes: clothesBytes,
    );
    final now = DateTime.now().toUtc();

    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      final closet = List<GarmentItem>.from(current?.closet ?? []);
      if (closet.length >= maxSlots) {
        throw Exception('El clóset ya tiene el máximo de $maxSlots prendas.');
      }
      final newGarment = GarmentItem(
        id: garmentId,
        name: name.trim().isEmpty ? 'Prenda #${closet.length + 1}' : name.trim(),
        imageUrl: imageUrl,
        createdBy: createdBy,
        createdAt: now,
      );
      closet.add(newGarment);
      if (current != null) {
        _emitOptimistic(
          petId,
          current.copyWith(
            closet: closet,
            activeGarmentId: garmentId,
            clothesImageUrl: imageUrl,
            updatedAt: now,
          ),
        );
      }
      _fireMergeSet(
        _firestore!.collection('pets').doc(petId),
        {
          'closet': closet.map((g) => g.toMap()).toList(),
          'activeGarmentId': garmentId,
          'clothesImageUrl': imageUrl,
          'updatedAt': now.toIso8601String(),
        },
      );
    } else {
      final current = _mockPets[petId];
      final closet = List<GarmentItem>.from(current?.closet ?? []);
      if (closet.length >= maxSlots) {
        throw Exception('El clóset ya tiene el máximo de $maxSlots prendas.');
      }
      final newGarment = GarmentItem(
        id: garmentId,
        name: name.trim().isEmpty ? 'Prenda #${closet.length + 1}' : name.trim(),
        imageUrl: imageUrl,
        createdBy: createdBy,
        createdAt: now,
      );
      closet.add(newGarment);
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          closet: closet,
          activeGarmentId: garmentId,
          clothesImageUrl: imageUrl,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Clóset: Comprar y añadir prenda o accesorio al clóset (Offline-First 0 ms + delta atómico de monedas)
  Future<bool> buyGarment({
    required String petId,
    required GarmentItem garment,
    required int price,
    int maxSlots = kMaxClosetSlots,
  }) async {
    final now = DateTime.now().toUtc();

    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current == null) return false;
      final closet = List<GarmentItem>.from(current.closet);
      if (closet.any((g) => g.id == garment.id)) return false;
      if (closet.length >= maxSlots) {
        throw Exception('El clóset ya tiene el máximo de $maxSlots prendas.');
      }
      if (price > 0 && current.coins < price) return false;
      final newCoins = max(0, current.coins - price);
      closet.add(garment);
      _emitOptimistic(
        petId,
        current.copyWith(
          closet: closet,
          coins: newCoins,
          updatedAt: now,
        ),
      );
      final updateData = <String, dynamic>{
        'closet': closet.map((g) => g.toMap()).toList(),
        'updatedAt': now.toIso8601String(),
      };
      if (price > 0) {
        updateData['coins'] = FieldValue.increment(-price);
      }
      _fireUpdate(
        _firestore!.collection('pets').doc(petId),
        updateData,
        fallbackMergeData: {
          'closet': closet.map((g) => g.toMap()).toList(),
          'coins': newCoins,
          'updatedAt': now.toIso8601String(),
        },
      );
      return true;
    } else {
      final current = _mockPets[petId];
      if (current == null) return false;
      final closet = List<GarmentItem>.from(current.closet);
      if (closet.any((g) => g.id == garment.id)) return false;
      if (closet.length >= maxSlots) {
        throw Exception('El clóset ya tiene el máximo de $maxSlots prendas.');
      }
      if (price > 0 && current.coins < price) return false;
      final newCoins = max(0, current.coins - price);
      closet.add(garment);
      final updated = current.copyWith(
        closet: closet,
        coins: newCoins,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
      return true;
    }
  }

  /// Clóset: Equipar o Quitar prenda (retrocompatibilidad)
  Future<void> equipGarment({
    required String petId,
    required String? garmentId,
  }) async {
    if (garmentId == null) {
      final now = DateTime.now().toUtc();
      if (_firestore != null) {
        final current = await _resolveLocalPet(petId, null);
        if (current != null) {
          _emitOptimistic(
            petId,
            current.copyWith(
              activeGarmentId: null,
              equippedGarmentIds: [],
              clothesImageUrl: null,
              updatedAt: now,
            ),
          );
        }
        _fireMergeSet(_firestore!.collection('pets').doc(petId), {
          'activeGarmentId': null,
          'equippedGarmentIds': [],
          'clothesImageUrl': null,
          'updatedAt': now.toIso8601String(),
        });
      } else if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          activeGarmentId: null,
          equippedGarmentIds: [],
          clothesImageUrl: null,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    } else {
      await toggleEquipGarment(petId: petId, garmentId: garmentId);
    }
  }

  /// Clóset: Alternar equipamiento de prenda (hasta 5 prendas simultáneas, Offline-First 0 ms)
  Future<void> toggleEquipGarment({
    required String petId,
    required String garmentId,
  }) async {
    final now = DateTime.now().toUtc();
    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current == null) return;
      List<String> equipped = List.from(current.resolvedEquippedGarmentIds);
      if (equipped.contains(garmentId)) {
        equipped.remove(garmentId);
      } else {
        if (equipped.length < 5) {
          equipped.add(garmentId);
        } else {
          equipped = [...equipped.sublist(1), garmentId];
        }
      }
      String? primaryImageUrl;
      if (equipped.isNotEmpty) {
        final found = current.closet.firstWhere(
          (g) => g.id == equipped.first,
          orElse: () => GarmentItem(id: '', name: '', imageUrl: '', createdAt: now),
        );
        if (found.imageUrl.isNotEmpty) primaryImageUrl = found.imageUrl;
      }
      _emitOptimistic(
        petId,
        current.copyWith(
          equippedGarmentIds: equipped,
          activeGarmentId: equipped.isNotEmpty ? equipped.last : null,
          clothesImageUrl: primaryImageUrl,
          updatedAt: now,
        ),
      );
      _fireMergeSet(_firestore!.collection('pets').doc(petId), {
        'equippedGarmentIds': equipped,
        'activeGarmentId': equipped.isNotEmpty ? equipped.last : null,
        'clothesImageUrl': primaryImageUrl,
        'updatedAt': now.toIso8601String(),
      });
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      List<String> equipped = List.from(current.resolvedEquippedGarmentIds);
      if (equipped.contains(garmentId)) {
        equipped.remove(garmentId);
      } else {
        if (equipped.length < 5) {
          equipped.add(garmentId);
        } else {
          equipped = [...equipped.sublist(1), garmentId];
        }
      }
      String? primaryImageUrl;
      if (equipped.isNotEmpty) {
        final found = current.closet.firstWhere(
          (g) => g.id == equipped.first,
          orElse: () => GarmentItem(id: '', name: '', imageUrl: '', createdAt: now),
        );
        if (found.imageUrl.isNotEmpty) primaryImageUrl = found.imageUrl;
      }
      final updated = current.copyWith(
        equippedGarmentIds: equipped,
        activeGarmentId: equipped.isNotEmpty ? equipped.last : null,
        clothesImageUrl: primaryImageUrl,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  /// Clóset: Actualizar lista de prendas equipadas (hasta 5 prendas, Offline-First 0 ms)
  Future<void> updateEquippedGarments({
    required String petId,
    required List<String> garmentIds,
  }) async {
    final now = DateTime.now().toUtc();
    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current == null) return;
      final validIds = current.closet.map((g) => g.id).toSet();
      final equipped = garmentIds.where(validIds.contains).take(5).toList();
      String? primaryImageUrl;
      if (equipped.isNotEmpty) {
        final found = current.closet.firstWhere(
          (g) => g.id == equipped.first,
          orElse: () => GarmentItem(id: '', name: '', imageUrl: '', createdAt: now),
        );
        if (found.imageUrl.isNotEmpty) primaryImageUrl = found.imageUrl;
      }
      _emitOptimistic(
        petId,
        current.copyWith(
          equippedGarmentIds: equipped,
          activeGarmentId: equipped.isNotEmpty ? equipped.last : null,
          clothesImageUrl: primaryImageUrl,
          updatedAt: now,
        ),
      );
      _fireMergeSet(_firestore!.collection('pets').doc(petId), {
        'equippedGarmentIds': equipped,
        'activeGarmentId': equipped.isNotEmpty ? equipped.last : null,
        'clothesImageUrl': primaryImageUrl,
        'updatedAt': now.toIso8601String(),
      });
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      final equipped = garmentIds.take(5).toList();
      String? primaryImageUrl;
      if (equipped.isNotEmpty) {
        final found = current.closet.firstWhere(
          (g) => g.id == equipped.first,
          orElse: () => GarmentItem(id: '', name: '', imageUrl: '', createdAt: now),
        );
        if (found.imageUrl.isNotEmpty) primaryImageUrl = found.imageUrl;
      }
      final updated = current.copyWith(
        equippedGarmentIds: equipped,
        activeGarmentId: equipped.isNotEmpty ? equipped.last : null,
        clothesImageUrl: primaryImageUrl,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  /// Clóset: Ajustar posición (offset), escala y rotación de una prenda (Offline-First 0 ms)
  Future<void> updateGarmentTransform({
    required String petId,
    required String garmentId,
    required double offsetX,
    required double offsetY,
    double scale = 1.0,
    double rotation = 0.0,
  }) async {
    final now = DateTime.now().toUtc();
    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current == null) return;
      final closet = List<GarmentItem>.from(current.closet);
      final index = closet.indexWhere((g) => g.id == garmentId);
      if (index == -1) return;
      closet[index] = closet[index].copyWith(
        offsetX: offsetX,
        offsetY: offsetY,
        scale: scale,
        rotation: rotation,
      );
      _emitOptimistic(petId, current.copyWith(closet: closet, updatedAt: now));
      _fireMergeSet(_firestore!.collection('pets').doc(petId), {
        'closet': closet.map((g) => g.toMap()).toList(),
        'updatedAt': now.toIso8601String(),
      });
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      final closet = List<GarmentItem>.from(current.closet);
      final index = closet.indexWhere((g) => g.id == garmentId);
      if (index == -1) return;
      closet[index] = closet[index].copyWith(
        offsetX: offsetX,
        offsetY: offsetY,
        scale: scale,
        rotation: rotation,
      );
      final updated = current.copyWith(closet: closet, updatedAt: now);
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  /// Clóset: Ajustar posición (offset) de una prenda (retrocompatibilidad)
  Future<void> updateGarmentOffset({
    required String petId,
    required String garmentId,
    required double offsetX,
    required double offsetY,
  }) =>
      updateGarmentTransform(
        petId: petId,
        garmentId: garmentId,
        offsetX: offsetX,
        offsetY: offsetY,
      );

  /// Fondos: Guardar fondo en uno de los 3 slots (atómico, opcionalmente cobrando precio de tienda)
  Future<bool> updateBackgroundSlot({
    required String petId,
    required String coupleId,
    required int slotIndex,
    Uint8List? backgroundBytes,
    String? customUrl,
    int price = 0,
  }) async {
    final now = DateTime.now();
    String? newBgUrl;
    if (customUrl != null && customUrl.isNotEmpty) {
      newBgUrl = customUrl;
    } else if (backgroundBytes != null) {
      newBgUrl = await uploadImageBytes(
        coupleId: coupleId,
        filename: 'background_slot_${slotIndex}_$petId.png',
        bytes: backgroundBytes,
      );
    }

    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current == null) return false;
      if (price > 0 && current.coins < price) return false;
      final newCoins = max(0, current.coins - price);
      final slots = List<String?>.from(current.backgroundSlots);
      while (slots.length < 3) {
        slots.add(null);
      }
      slots[slotIndex] = newBgUrl;
      _emitOptimistic(
        petId,
        current.copyWith(
          backgroundSlots: slots,
          activeBackgroundSlotIndex: slotIndex,
          backgroundUrl: newBgUrl,
          coins: price > 0 ? newCoins : current.coins,
          updatedAt: now.toUtc(),
        ),
      );
      final Map<String, dynamic> updateData = {
        'backgroundSlots': slots,
        'activeBackgroundSlotIndex': slotIndex,
        'backgroundUrl': newBgUrl,
        'updatedAt': now.toUtc().toIso8601String(),
      };
      if (price > 0) {
        updateData['coins'] = FieldValue.increment(-price);
      }
      _fireUpdate(
        _firestore!.collection('pets').doc(petId),
        updateData,
        fallbackMergeData: {
          'backgroundSlots': slots,
          'activeBackgroundSlotIndex': slotIndex,
          'backgroundUrl': newBgUrl,
          if (price > 0) 'coins': newCoins,
          'updatedAt': now.toUtc().toIso8601String(),
        },
      );
      return true;
    } else {
      final current = _mockPets[petId];
      if (current == null) return false;
      if (price > 0 && current.coins < price) return false;
      final newCoins = max(0, current.coins - price);
      final slots = List<String?>.from(current.backgroundSlots);
      while (slots.length < 3) {
        slots.add(null);
      }
      slots[slotIndex] = newBgUrl;
      final updated = current.copyWith(
        backgroundSlots: slots,
        activeBackgroundSlotIndex: slotIndex,
        backgroundUrl: newBgUrl,
        coins: price > 0 ? newCoins : current.coins,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
      return true;
    }
  }

  /// Fondos: Cambiar slot de fondo activo
  Future<void> setActiveBackgroundSlot({
    required String petId,
    required int slotIndex,
  }) async {
    final current = await getPet(petId);
    if (current == null) return;
    final now = DateTime.now().toUtc();

    final slots = current.backgroundSlots;
    final bgUrl = (slotIndex >= 0 && slotIndex < slots.length) ? slots[slotIndex] : null;

    if (_firestore != null) {
      _emitOptimistic(
        petId,
        current.copyWith(
          activeBackgroundSlotIndex: slotIndex,
          backgroundUrl: bgUrl,
          updatedAt: now,
        ),
      );
      _fireMergeSet(_firestore!.collection('pets').doc(petId), {
        'activeBackgroundSlotIndex': slotIndex,
        'backgroundUrl': bgUrl,
        'updatedAt': now.toIso8601String(),
      });
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          activeBackgroundSlotIndex: slotIndex,
          backgroundUrl: bgUrl,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Clóset: Editar prenda existente (atómico)
  Future<void> updateGarment({
    required String petId,
    required String coupleId,
    required String garmentId,
    required Uint8List clothesBytes,
    String? newName,
  }) async {
    final imageUrl = await uploadImageBytes(
      coupleId: coupleId,
      filename: '${garmentId}_$petId.png',
      bytes: clothesBytes,
    );
    final now = DateTime.now().toUtc();

    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current == null) return;
      final closet = List<GarmentItem>.from(current.closet);
      final index = closet.indexWhere((g) => g.id == garmentId);
      if (index == -1) return;
      final existing = closet[index];
      closet[index] = existing.copyWith(
        name: (newName != null && newName.trim().isNotEmpty) ? newName.trim() : existing.name,
        imageUrl: imageUrl,
      );
      final isActive = current.activeGarmentId == garmentId;
      _emitOptimistic(
        petId,
        current.copyWith(
          closet: closet,
          clothesImageUrl: isActive ? imageUrl : current.clothesImageUrl,
          updatedAt: now,
        ),
      );
      final Map<String, dynamic> updateData = {
        'closet': closet.map((g) => g.toMap()).toList(),
        'updatedAt': now.toIso8601String(),
      };
      if (isActive) {
        updateData['clothesImageUrl'] = imageUrl;
      }
      _fireMergeSet(_firestore!.collection('pets').doc(petId), updateData);
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      final closet = List<GarmentItem>.from(current.closet);
      final index = closet.indexWhere((g) => g.id == garmentId);
      if (index == -1) return;
      final existing = closet[index];
      closet[index] = existing.copyWith(
        name: (newName != null && newName.trim().isNotEmpty) ? newName.trim() : existing.name,
        imageUrl: imageUrl,
      );
      final isActive = current.activeGarmentId == garmentId;
      final updated = current.copyWith(
        closet: closet,
        clothesImageUrl: isActive ? imageUrl : current.clothesImageUrl,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  /// Clóset: Eliminar prenda (Offline-First 0 ms — también la limpia de equippedGarmentIds)
  Future<void> deleteGarment({
    required String petId,
    required String garmentId,
  }) async {
    final now = DateTime.now().toUtc();
    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current == null) return;
      final closet = List<GarmentItem>.from(current.closet)
        ..removeWhere((g) => g.id == garmentId);
      final equipped = List<String>.from(current.resolvedEquippedGarmentIds)
        ..remove(garmentId);
      String? primaryImageUrl;
      if (equipped.isNotEmpty) {
        final found = closet.firstWhere(
          (g) => g.id == equipped.first,
          orElse: () => GarmentItem(id: '', name: '', imageUrl: '', createdAt: now),
        );
        if (found.imageUrl.isNotEmpty) primaryImageUrl = found.imageUrl;
      }
      _emitOptimistic(
        petId,
        current.copyWith(
          closet: closet,
          equippedGarmentIds: equipped,
          activeGarmentId: equipped.isNotEmpty ? equipped.last : null,
          clothesImageUrl: primaryImageUrl,
          updatedAt: now,
        ),
      );
      _fireMergeSet(_firestore!.collection('pets').doc(petId), {
        'closet': closet.map((g) => g.toMap()).toList(),
        'equippedGarmentIds': equipped,
        'activeGarmentId': equipped.isNotEmpty ? equipped.last : null,
        'clothesImageUrl': primaryImageUrl,
        'updatedAt': now.toIso8601String(),
      });
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      final closet = List<GarmentItem>.from(current.closet)
        ..removeWhere((g) => g.id == garmentId);
      final equipped = List<String>.from(current.resolvedEquippedGarmentIds)
        ..remove(garmentId);
      String? primaryImageUrl;
      if (equipped.isNotEmpty) {
        final found = closet.firstWhere(
          (g) => g.id == equipped.first,
          orElse: () => GarmentItem(id: '', name: '', imageUrl: '', createdAt: now),
        );
        if (found.imageUrl.isNotEmpty) primaryImageUrl = found.imageUrl;
      }
      final updated = current.copyWith(
        closet: closet,
        equippedGarmentIds: equipped,
        activeGarmentId: equipped.isNotEmpty ? equipped.last : null,
        clothesImageUrl: primaryImageUrl,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  /// Alimentación: Guardar fruta dibujada a mano (atómico por clave para no pisar a la pareja)
  Future<void> saveDrawnFruit({
    required String petId,
    required String coupleId,
    required String fruitKey,
    required Uint8List fruitBytes,
  }) async {
    final fruitUrl = await uploadImageBytes(
      coupleId: coupleId,
      filename: 'fruit_${fruitKey}_$petId.png',
      bytes: fruitBytes,
    );
    final now = DateTime.now().toUtc();

    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current != null) {
        final drawnFruits = Map<String, String>.from(current.drawnFruits);
        drawnFruits[fruitKey] = fruitUrl;
        _emitOptimistic(petId, current.copyWith(drawnFruits: drawnFruits, updatedAt: now));
      }
      _fireUpdate(
        _firestore!.collection('pets').doc(petId),
        {
          'drawnFruits.$fruitKey': fruitUrl,
          'updatedAt': now.toIso8601String(),
        },
        fallbackMergeData: {
          'drawnFruits': {fruitKey: fruitUrl},
          'updatedAt': now.toIso8601String(),
        },
      );
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      final drawnFruits = Map<String, String>.from(current.drawnFruits);
      drawnFruits[fruitKey] = fruitUrl;
      final updated = current.copyWith(drawnFruits: drawnFruits, updatedAt: now);
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  /// Tienda: Comprar / Adquirir fruta (Offline-First 0 ms + deltas atómicos para 2 jugadores)
  Future<bool> buyFruit({
    required String petId,
    required String fruitKey,
    int quantity = 1,
    int price = 0,
  }) async {
    if (quantity <= 0) return false;
    final now = DateTime.now().toUtc();

    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current == null) return false;
      if (price > 0 && current.coins < price) return false;
      final inventory = Map<String, int>.from(current.foodInventory);
      inventory[fruitKey] = (inventory[fruitKey] ?? 0) + quantity;
      final newCoins = (current.coins - price).clamp(0, 999999);
      _emitOptimistic(
        petId,
        current.copyWith(
          foodInventory: inventory,
          coins: newCoins,
          updatedAt: now,
        ),
      );
      final updateData = <String, dynamic>{
        'foodInventory.$fruitKey': FieldValue.increment(quantity),
        'updatedAt': now.toIso8601String(),
      };
      if (price > 0) {
        updateData['coins'] = FieldValue.increment(-price);
      }
      _fireUpdate(
        _firestore!.collection('pets').doc(petId),
        updateData,
        fallbackMergeData: {
          'foodInventory': inventory,
          'coins': newCoins,
          'updatedAt': now.toIso8601String(),
        },
      );
      return true;
    } else {
      final current = _mockPets[petId];
      if (current == null) return false;
      if (price > 0 && current.coins < price) return false;
      final inventory = Map<String, int>.from(current.foodInventory);
      inventory[fruitKey] = (inventory[fruitKey] ?? 0) + quantity;
      final newCoins = (current.coins - price).clamp(0, 999999);
      final updated = current.copyWith(
        foodInventory: inventory,
        coins: newCoins,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
      return true;
    }
  }

  /// Compra rápida por lote (Offline-First 0 ms + deltas atómicos — jamás pisa compras ni monedas de tu pareja).
  Future<bool> buyFoodBatch({
    required String petId,
    required Map<String, int> quantities,
    required int totalCost,
  }) async {
    if (quantities.isEmpty) return false;
    final now = DateTime.now().toUtc();

    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current == null) return false;
      if (totalCost > 0 && current.coins < totalCost) return false;
      final inventory = Map<String, int>.from(current.foodInventory);
      final updateData = <String, dynamic>{
        'updatedAt': now.toIso8601String(),
      };
      quantities.forEach((key, qty) {
        if (qty > 0) {
          inventory[key] = (inventory[key] ?? 0) + qty;
          updateData['foodInventory.$key'] = FieldValue.increment(qty);
        }
      });
      final cost = max(0, totalCost);
      final newCoins = (current.coins - cost).clamp(0, 999999).toInt();
      if (cost > 0) {
        updateData['coins'] = FieldValue.increment(-cost);
      }
      _emitOptimistic(
        petId,
        current.copyWith(
          foodInventory: inventory,
          coins: newCoins,
          updatedAt: now,
        ),
      );
      _fireUpdate(
        _firestore!.collection('pets').doc(petId),
        updateData,
        fallbackMergeData: {
          'foodInventory': inventory,
          'coins': newCoins,
          'updatedAt': now.toIso8601String(),
        },
      );
      return true;
    } else {
      final current = _mockPets[petId];
      if (current == null) return false;
      if (totalCost > 0 && current.coins < totalCost) return false;
      final inventory = Map<String, int>.from(current.foodInventory);
      quantities.forEach((key, qty) {
        if (qty > 0) {
          inventory[key] = (inventory[key] ?? 0) + qty;
        }
      });
      final newCoins = (current.coins - max(0, totalCost)).clamp(0, 999999).toInt();
      final updated = current.copyWith(
        foodInventory: inventory,
        coins: newCoins,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
      return true;
    }
  }

  /// Monedas: Agregar monedas de forma atómica (Offline-First 0 ms + FieldValue.increment)
  Future<void> addCoins({
    required String petId,
    required int amount,
  }) async {
    if (amount == 0) return;
    final now = DateTime.now().toUtc();

    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current != null) {
        final newCoins = (current.coins + amount).clamp(0, 999999);
        _emitOptimistic(petId, current.copyWith(coins: newCoins, updatedAt: now));
      }
      _fireUpdate(
        _firestore!.collection('pets').doc(petId),
        {
          'coins': FieldValue.increment(amount),
          'updatedAt': now.toIso8601String(),
        },
      );
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      final newCoins = (current.coins + amount).clamp(0, 999999);
      final updated = current.copyWith(coins: newCoins, updatedAt: now);
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  /// Premios (Concurso de Moda, hitos de racha, pregunta diaria): suma monedas y EXP sin drenar vitales (Offline-First 0 ms).
  Future<void> awardPrizeCoins({
    required String petId,
    required int coinsDelta,
    int expDelta = 0,
  }) async {
    final now = DateTime.now().toUtc();
    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      final updateData = <String, dynamic>{
        'updatedAt': now.toIso8601String(),
      };
      if (coinsDelta != 0) {
        updateData['coins'] = FieldValue.increment(coinsDelta);
      }
      if (current != null) {
        final newCoins = (current.coins + coinsDelta).clamp(0, 999999);
        int newLevel = current.level;
        int newExp = current.experience + expDelta;
        while (newExp >= (newLevel * 100)) {
          newExp -= (newLevel * 100);
          newLevel += 1;
        }
        updateData['level'] = newLevel;
        updateData['experience'] = newExp;
        _emitOptimistic(
          petId,
          current.copyWith(
            coins: newCoins,
            level: newLevel,
            experience: newExp,
            updatedAt: now,
          ),
        );
      }
      _fireUpdate(_firestore!.collection('pets').doc(petId), updateData);
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      final newCoins = (current.coins + coinsDelta).clamp(0, 999999);
      int newLevel = current.level;
      int newExp = current.experience + expDelta;
      while (newExp >= (newLevel * 100)) {
        newExp -= (newLevel * 100);
        newLevel += 1;
      }
      final updated = current.copyWith(
        coins: newCoins,
        level: newLevel,
        experience: newExp,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  /// Enseñar Lenguaje: Agregar frase a la mascota (máx 100 caracteres, atómico)
  Future<void> addCustomPhrase({
    required String petId,
    required String phrase,
  }) async {
    final clean = phrase.trim();
    if (clean.isEmpty) return;
    final text = clean.length > 100 ? clean.substring(0, 100) : clean;
    final now = DateTime.now().toUtc();

    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current != null) {
        final phrases = List<String>.from(current.customPhrases);
        if (!phrases.contains(text)) phrases.add(text);
        _emitOptimistic(petId, current.copyWith(customPhrases: phrases, updatedAt: now));
      }
      _fireUpdate(
        _firestore!.collection('pets').doc(petId),
        {
          'customPhrases': FieldValue.arrayUnion([text]),
          'updatedAt': now.toIso8601String(),
        },
      );
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      final phrases = List<String>.from(current.customPhrases);
      if (!phrases.contains(text)) phrases.add(text);
      final updated = current.copyWith(customPhrases: phrases, updatedAt: now);
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  /// Enseñar Lenguaje: Eliminar frase (atómico)
  Future<void> removeCustomPhrase({
    required String petId,
    required String phrase,
  }) async {
    final now = DateTime.now().toUtc();
    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current != null) {
        final phrases = List<String>.from(current.customPhrases)..remove(phrase);
        _emitOptimistic(petId, current.copyWith(customPhrases: phrases, updatedAt: now));
      }
      _fireUpdate(
        _firestore!.collection('pets').doc(petId),
        {
          'customPhrases': FieldValue.arrayRemove([phrase]),
          'updatedAt': now.toIso8601String(),
        },
      );
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      final phrases = List<String>.from(current.customPhrases)..remove(phrase);
      final updated = current.copyWith(customPhrases: phrases, updatedAt: now);
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  Future<PetModel?> _resolveLocalPet(String petId, PetModel? provided) async {
    if (provided != null) {
      _lastKnownPets[petId] = provided;
      return provided;
    }
    final cached = _lastKnownPets[petId];
    if (cached != null) return cached;
    if (_firestore != null) {
      try {
        final cacheDoc = await _firestore!
            .collection('pets')
            .doc(petId)
            .get(const GetOptions(source: Source.cache));
        if (cacheDoc.exists && cacheDoc.data() != null) {
          final pet = PetModel.fromMap(cacheDoc.data()!, cacheDoc.id);
          _lastKnownPets[petId] = pet;
          return pet;
        }
      } catch (_) {}
      try {
        final serverDoc = await _firestore!.collection('pets').doc(petId).get();
        if (serverDoc.exists && serverDoc.data() != null) {
          final pet = PetModel.fromMap(serverDoc.data()!, serverDoc.id);
          _lastKnownPets[petId] = pet;
          return pet;
        }
      } catch (_) {}
    }
    return _mockPets[petId];
  }

  /// Alimentación: Dar fruta, plato fuerte o bebida (optimista 0 ms — funciona offline y sincroniza luego).
  /// Usa `FieldValue.increment(-1)` en Firestore para jamás pisar compras simultáneas de tu pareja.
  /// Retorna `true` si había inventario disponible y se aplicó.
  Future<bool> feedPet({
    required String petId,
    required String fruitKey,
    PetModel? currentPet,
  }) async {
    final now = DateTime.now().toUtc();
    final nowIso = now.toIso8601String();
    final foodInfo = findFoodInfoByKey(fruitKey);
    final isEnergyPotion = foodInfo?.isEnergyPotion == true;
    final isDrink = foodInfo?.isDrink ?? (fruitKey == 'agua');
    final boost = foodInfo?.restoreAmount ??
        (isDrink ? PetModel.kWaterThirstBoost : PetModel.kFruitHungerBoost);

    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, currentPet);
      if (current == null) return false;
      final inventory = Map<String, int>.from(current.foodInventory);
      final currentCount = inventory[fruitKey] ?? 0;
      if (currentCount <= 0) return false;
      inventory[fruitKey] = currentCount - 1;

      final nextHunger = (isDrink || isEnergyPotion)
          ? current.hungerValue
          : (current.hungerAt(now) + boost).clamp(0.05, 1.0);
      final nextThirst = (isDrink && !isEnergyPotion)
          ? (current.thirstAt(now) + boost).clamp(0.05, 1.0)
          : current.thirstValue;

      final updateData = <String, dynamic>{
        'foodInventory.$fruitKey': FieldValue.increment(-1),
        'updatedAt': nowIso,
      };
      if (isEnergyPotion) {
        updateData['energyValue'] = 1.0;
        updateData['lastSleptAt'] = nowIso;
        updateData['isSleeping'] = false;
      } else if (isDrink) {
        updateData['thirstValue'] = nextThirst;
        updateData['lastWateredAt'] = nowIso;
      } else {
        updateData['hungerValue'] = nextHunger;
        updateData['lastFedAt'] = nowIso;
      }

      // Emitir optimista en 0 ms y encolar actualización atómica por campo sin esperar red
      _emitOptimistic(
        petId,
        current.copyWith(
          foodInventory: inventory,
          hungerValue: (isDrink || isEnergyPotion) ? current.hungerValue : nextHunger,
          lastFedAt: (isDrink || isEnergyPotion) ? current.lastFedAt : now,
          thirstValue: (isDrink && !isEnergyPotion) ? nextThirst : current.thirstValue,
          lastWateredAt: (isDrink && !isEnergyPotion) ? now : current.lastWateredAt,
          energyValue: isEnergyPotion ? 1.0 : current.energyValue,
          lastSleptAt: isEnergyPotion ? now : current.lastSleptAt,
          isSleeping: isEnergyPotion ? false : current.isSleeping,
          updatedAt: now,
        ),
      );
      _fireUpdate(
        _firestore!.collection('pets').doc(petId),
        updateData,
        fallbackMergeData: {
          'foodInventory': inventory,
          'updatedAt': nowIso,
          if (isEnergyPotion) ...{
            'energyValue': 1.0,
            'lastSleptAt': nowIso,
            'isSleeping': false,
          } else if (isDrink) ...{
            'thirstValue': nextThirst,
            'lastWateredAt': nowIso,
          } else ...{
            'hungerValue': nextHunger,
            'lastFedAt': nowIso,
          },
        },
      );
      return true;
    } else {
      final current = _mockPets[petId];
      if (current == null) return false;
      final inventory = Map<String, int>.from(current.foodInventory);
      final currentCount = inventory[fruitKey] ?? 0;
      if (currentCount <= 0) return false;
      inventory[fruitKey] = currentCount - 1;

      final nextHunger = (isDrink || isEnergyPotion)
          ? current.hungerValue
          : (current.hungerAt(now) + boost).clamp(0.05, 1.0);
      final nextThirst = (isDrink && !isEnergyPotion)
          ? (current.thirstAt(now) + boost).clamp(0.05, 1.0)
          : current.thirstValue;

      final updated = current.copyWith(
        foodInventory: inventory,
        hungerValue: (isDrink || isEnergyPotion) ? current.hungerValue : nextHunger,
        lastFedAt: (isDrink || isEnergyPotion) ? current.lastFedAt : now,
        thirstValue: (isDrink && !isEnergyPotion) ? nextThirst : current.thirstValue,
        lastWateredAt: (isDrink && !isEnergyPotion) ? now : current.lastWateredAt,
        energyValue: isEnergyPotion ? 1.0 : current.energyValue,
        lastSleptAt: isEnergyPotion ? now : current.lastSleptAt,
        isSleeping: isEnergyPotion ? false : current.isSleeping,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
      return true;
    }
  }

  /// Acariciar mascota: sube el ánimo (+25% bienestar, optimista 0 ms offline-first, UTC)
  Future<void> petAnimal({
    required String petId,
    PetModel? currentPet,
  }) async {
    final now = DateTime.now().toUtc();
    final nowIso = now.toIso8601String();
    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, currentPet);
      final nextHappiness = current != null
          ? (current.happinessAt(now) + PetModel.kPetHappinessBoost).clamp(0.05, 1.0)
          : 1.0;
      if (current != null) {
        _emitOptimistic(
          petId,
          current.copyWith(
            happinessValue: nextHappiness,
            lastPettedAt: now,
            updatedAt: now,
          ),
        );
      }
      _fireMergeSet(_firestore!.collection('pets').doc(petId), {
        'happinessValue': nextHappiness,
        'lastPettedAt': nowIso,
        'updatedAt': nowIso,
      });
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      final nextHappiness =
          (current.happinessAt(now) + PetModel.kPetHappinessBoost).clamp(0.05, 1.0);
      final updated = current.copyWith(
        happinessValue: nextHappiness,
        lastPettedAt: now,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  /// Sed: Dar agua a la mascota (+35% sed, optimista 0 ms offline-first, UTC)
  Future<void> waterPet({
    required String petId,
    PetModel? currentPet,
  }) async {
    final now = DateTime.now().toUtc();
    final nowIso = now.toIso8601String();
    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, currentPet);
      final nextThirst = current != null
          ? (current.thirstAt(now) + PetModel.kWaterThirstBoost).clamp(0.05, 1.0)
          : 1.0;
      if (current != null) {
        _emitOptimistic(
          petId,
          current.copyWith(
            thirstValue: nextThirst,
            lastWateredAt: now,
            updatedAt: now,
          ),
        );
      }
      _fireMergeSet(_firestore!.collection('pets').doc(petId), {
        'thirstValue': nextThirst,
        'lastWateredAt': nowIso,
        'updatedAt': nowIso,
      });
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      final nextThirst =
          (current.thirstAt(now) + PetModel.kWaterThirstBoost).clamp(0.05, 1.0);
      final updated = current.copyWith(
        thirstValue: nextThirst,
        lastWateredAt: now,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  /// Resultado consolidado de un minijuego en 0 ms (Offline-First + delta atómico de monedas).
  /// Funciona sin internet y sincroniza por cola FIFO persistente sin pisar las monedas de tu pareja.
  Future<void> applyMinigameOutcome({
    required String petId,
    required int coinsDelta,
    required int expDelta,
    double hungerDrain = PetModel.kGameHungerDrain,
    double thirstDrain = PetModel.kGameThirstDrain,
    double energyDrain = PetModel.kGameEnergyDrain,
    double happinessBoost = PetModel.kGameHappinessBoost,
  }) async {
    final now = DateTime.now().toUtc();
    final nowIso = now.toIso8601String();

    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      final updateData = <String, dynamic>{
        'updatedAt': nowIso,
      };
      if (coinsDelta != 0) {
        updateData['coins'] = FieldValue.increment(coinsDelta);
      }
      if (current != null) {
        final newCoins = (current.coins + coinsDelta).clamp(0, 999999);
        int newLevel = current.level;
        int newExp = current.experience + expDelta;
        while (newExp >= (newLevel * 100)) {
          newExp -= (newLevel * 100);
          newLevel += 1;
        }
        final nextHunger = (current.hungerAt(now) - hungerDrain).clamp(0.05, 1.0);
        final nextThirst = (current.thirstAt(now) - thirstDrain).clamp(0.05, 1.0);
        final nextEnergy = current.isSleeping
            ? current.energyAt(now)
            : (current.energyAt(now) - energyDrain).clamp(0.05, 1.0);
        final nextHappiness = (current.happinessAt(now) + happinessBoost).clamp(0.05, 1.0);

        updateData['level'] = newLevel;
        updateData['experience'] = newExp;
        updateData['hungerValue'] = nextHunger;
        updateData['lastFedAt'] = nowIso;
        updateData['thirstValue'] = nextThirst;
        updateData['lastWateredAt'] = nowIso;
        updateData['happinessValue'] = nextHappiness;
        updateData['lastPettedAt'] = nowIso;
        if (!current.isSleeping) {
          updateData['energyValue'] = nextEnergy;
          updateData['lastSleptAt'] = nowIso;
        }

        _emitOptimistic(
          petId,
          current.copyWith(
            coins: newCoins,
            level: newLevel,
            experience: newExp,
            hungerValue: nextHunger,
            lastFedAt: now,
            thirstValue: nextThirst,
            lastWateredAt: now,
            happinessValue: nextHappiness,
            lastPettedAt: now,
            energyValue: current.isSleeping ? current.energyValue : nextEnergy,
            lastSleptAt: current.isSleeping ? current.lastSleptAt : now,
            updatedAt: now,
          ),
        );
      }
      _fireUpdate(_firestore!.collection('pets').doc(petId), updateData);
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      final newCoins = (current.coins + coinsDelta).clamp(0, 999999);
      int newLevel = current.level;
      int newExp = current.experience + expDelta;
      while (newExp >= (newLevel * 100)) {
        newExp -= (newLevel * 100);
        newLevel += 1;
      }
      final nextHunger = (current.hungerAt(now) - hungerDrain).clamp(0.05, 1.0);
      final nextThirst = (current.thirstAt(now) - thirstDrain).clamp(0.05, 1.0);
      final nextEnergy = current.isSleeping
          ? current.energyAt(now)
          : (current.energyAt(now) - energyDrain).clamp(0.05, 1.0);
      final nextHappiness = (current.happinessAt(now) + happinessBoost).clamp(0.05, 1.0);
      final updated = current.copyWith(
        coins: newCoins,
        level: newLevel,
        experience: newExp,
        hungerValue: nextHunger,
        lastFedAt: now,
        thirstValue: nextThirst,
        lastWateredAt: now,
        happinessValue: nextHappiness,
        lastPettedAt: now,
        energyValue: current.isSleeping ? current.energyValue : nextEnergy,
        lastSleptAt: current.isSleeping ? current.lastSleptAt : now,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  /// Sueño: Apagar / Encender la luz (optimista 0 ms — funciona offline y sincroniza en segundo plano, UTC)
  Future<void> toggleSleep({
    required String petId,
    required bool isSleeping,
    PetModel? currentPet,
  }) async {
    final now = DateTime.now().toUtc();
    final nowIso = now.toIso8601String();
    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, currentPet);
      final updateData = <String, dynamic>{
        'isSleeping': isSleeping,
        'updatedAt': nowIso,
      };
      if (current != null) {
        final currentEnergy = current.energyAt(now);
        final currentHunger = current.hungerAt(now);
        final currentThirst = current.thirstAt(now);
        updateData['energyValue'] = currentEnergy;
        updateData['hungerValue'] = currentHunger;
        updateData['lastFedAt'] = nowIso;
        updateData['thirstValue'] = currentThirst;
        updateData['lastWateredAt'] = nowIso;
        _emitOptimistic(
          petId,
          current.copyWith(
            isSleeping: isSleeping,
            energyValue: currentEnergy,
            hungerValue: currentHunger,
            lastFedAt: now,
            thirstValue: currentThirst,
            lastWateredAt: now,
            sleepStartedAt: isSleeping ? now : current.sleepStartedAt,
            lastSleptAt: !isSleeping ? now : current.lastSleptAt,
            updatedAt: now,
          ),
        );
      }
      if (isSleeping) {
        updateData['sleepStartedAt'] = nowIso;
      } else {
        updateData['lastSleptAt'] = nowIso;
      }
      _fireMergeSet(_firestore!.collection('pets').doc(petId), updateData);
    } else if (_mockPets.containsKey(petId)) {
      final current = _mockPets[petId]!;
      final currentEnergy = current.energyAt(now);
      final currentHunger = current.hungerAt(now);
      final currentThirst = current.thirstAt(now);
      final updated = current.copyWith(
        isSleeping: isSleeping,
        energyValue: currentEnergy,
        hungerValue: currentHunger,
        lastFedAt: now,
        thirstValue: currentThirst,
        lastWateredAt: now,
        sleepStartedAt: isSleeping ? now : current.sleepStartedAt,
        lastSleptAt: !isSleeping ? now : current.lastSleptAt,
        updatedAt: now,
      );
      _mockPets[petId] = updated;
      _mockControllers[petId]?.add(updated);
    }
  }

  /// Experiencia & Nivel de la mascota (atómico)
  Future<void> addExperience({
    required String petId,
    required int expDelta,
  }) async {
    if (expDelta == 0) return;
    await awardPrizeCoins(petId: petId, coinsDelta: 0, expDelta: expDelta);
  }

  /// Fondos: Guardar fondo dibujado
  Future<void> updateBackground({
    required String petId,
    required String coupleId,
    required Uint8List? backgroundBytes,
  }) async {
    final now = DateTime.now();
    String? backgroundUrl;

    if (backgroundBytes != null) {
      backgroundUrl = await uploadImageBytes(
        coupleId: coupleId,
        filename: 'background_$petId.png',
        bytes: backgroundBytes,
      );
    }

    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current != null) {
        _emitOptimistic(petId, current.copyWith(backgroundUrl: backgroundUrl, updatedAt: now.toUtc()));
      }
      _fireMergeSet(_firestore!.collection('pets').doc(petId), {
        'backgroundUrl': backgroundUrl,
        'updatedAt': now.toUtc().toIso8601String(),
      });
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          backgroundUrl: backgroundUrl,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Editar cuerpo/silueta y ojos/boca de la mascota existente
  Future<void> updatePetBody({
    required String petId,
    required String coupleId,
    required Uint8List bodyBytes,
    required EyesConfig eyesConfig,
  }) async {
    final now = DateTime.now();
    final bodyUrl = await uploadImageBytes(
      coupleId: coupleId,
      filename: 'body_$petId.png',
      bytes: bodyBytes,
    );

    if (_firestore != null) {
      final current = await _resolveLocalPet(petId, null);
      if (current != null) {
        _emitOptimistic(
          petId,
          current.copyWith(
            bodyImageUrl: bodyUrl,
            eyesConfig: eyesConfig,
            updatedAt: now.toUtc(),
          ),
        );
      }
      _fireMergeSet(_firestore!.collection('pets').doc(petId), {
        'bodyImageUrl': bodyUrl,
        'eyesConfig': eyesConfig.toMap(),
        'updatedAt': now.toUtc().toIso8601String(),
      });
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          bodyImageUrl: bodyUrl,
          eyesConfig: eyesConfig,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }
}
