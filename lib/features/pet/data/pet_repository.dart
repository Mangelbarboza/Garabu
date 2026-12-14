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

  PetRepository()
      : _firestore = Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null;

  Stream<PetModel?> watchPet(String petId) {
    if (_firestore != null) {
      return _firestore!.collection('pets').doc(petId).snapshots().map((doc) {
        if (!doc.exists || doc.data() == null) return null;
        return PetModel.fromMap(doc.data()!, doc.id);
      });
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
      final doc = await _firestore!.collection('pets').doc(petId).get();
      if (!doc.exists || doc.data() == null) return null;
      return PetModel.fromMap(doc.data()!, doc.id);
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

  /// Clóset: Agregar una nueva prenda (hasta 20 slots)
  Future<void> addGarment({
    required String petId,
    required String coupleId,
    required Uint8List clothesBytes,
    required String name,
    String createdBy = '',
  }) async {
    final current = await getPet(petId);
    final closet = List<GarmentItem>.from(current?.closet ?? []);
    if (closet.length >= kMaxClosetSlots) {
      throw Exception('El clóset ya tiene el máximo de $kMaxClosetSlots prendas.');
    }

    final garmentId = 'garment_${DateTime.now().millisecondsSinceEpoch}';
    final imageUrl = await uploadImageBytes(
      coupleId: coupleId,
      filename: '${garmentId}_$petId.png',
      bytes: clothesBytes,
    );

    final newGarment = GarmentItem(
      id: garmentId,
      name: name.trim().isEmpty ? 'Prenda #${closet.length + 1}' : name.trim(),
      imageUrl: imageUrl,
      createdBy: createdBy,
      createdAt: DateTime.now(),
    );

    closet.add(newGarment);
    final now = DateTime.now();

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'closet': closet.map((g) => g.toMap()).toList(),
        'activeGarmentId': garmentId,
        'clothesImageUrl': imageUrl,
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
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

  /// Clóset: Comprar y añadir prenda o accesorio al clóset
  Future<void> buyGarment({
    required String petId,
    required GarmentItem garment,
    required int price,
  }) async {
    final current = await getPet(petId);
    if (current == null) return;
    final now = DateTime.now();

    final closet = List<GarmentItem>.from(current.closet);
    if (closet.any((g) => g.id == garment.id)) return;
    if (closet.length >= kMaxClosetSlots) {
      throw Exception('El clóset ya tiene el máximo de $kMaxClosetSlots prendas.');
    }

    if (price > 0 && current.coins < price) return;
    final newCoins = max(0, current.coins - price);
    closet.add(garment);

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'closet': closet.map((g) => g.toMap()).toList(),
        'coins': newCoins,
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          closet: closet,
          coins: newCoins,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Clóset: Equipar o Quitar prenda (retrocompatibilidad)
  Future<void> equipGarment({
    required String petId,
    required String? garmentId,
  }) async {
    if (garmentId == null) {
      final now = DateTime.now();
      if (_firestore != null) {
        await _firestore!.collection('pets').doc(petId).set({
          'activeGarmentId': null,
          'equippedGarmentIds': [],
          'clothesImageUrl': null,
          'updatedAt': now.toIso8601String(),
        }, SetOptions(merge: true));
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

  /// Clóset: Alternar equipamiento de prenda (hasta 5 prendas simultáneas)
  Future<void> toggleEquipGarment({
    required String petId,
    required String garmentId,
  }) async {
    final current = await getPet(petId);
    if (current == null) return;
    final now = DateTime.now();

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

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'equippedGarmentIds': equipped,
        'activeGarmentId': equipped.isNotEmpty ? equipped.last : null,
        'clothesImageUrl': primaryImageUrl,
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          equippedGarmentIds: equipped,
          activeGarmentId: equipped.isNotEmpty ? equipped.last : null,
          clothesImageUrl: primaryImageUrl,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Clóset: Actualizar lista de prendas equipadas (hasta 5 prendas)
  Future<void> updateEquippedGarments({
    required String petId,
    required List<String> garmentIds,
  }) async {
    final current = await getPet(petId);
    if (current == null) return;
    final now = DateTime.now();

    final equipped = garmentIds.take(5).toList();
    String? primaryImageUrl;
    if (equipped.isNotEmpty) {
      final found = current.closet.firstWhere(
        (g) => g.id == equipped.first,
        orElse: () => GarmentItem(id: '', name: '', imageUrl: '', createdAt: now),
      );
      if (found.imageUrl.isNotEmpty) primaryImageUrl = found.imageUrl;
    }

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'equippedGarmentIds': equipped,
        'activeGarmentId': equipped.isNotEmpty ? equipped.last : null,
        'clothesImageUrl': primaryImageUrl,
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          equippedGarmentIds: equipped,
          activeGarmentId: equipped.isNotEmpty ? equipped.last : null,
          clothesImageUrl: primaryImageUrl,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Clóset: Ajustar posición (offset), escala y rotación de una prenda
  Future<void> updateGarmentTransform({
    required String petId,
    required String garmentId,
    required double offsetX,
    required double offsetY,
    double scale = 1.0,
    double rotation = 0.0,
  }) async {
    final current = await getPet(petId);
    if (current == null) return;
    final now = DateTime.now();

    final closet = List<GarmentItem>.from(current.closet);
    final index = closet.indexWhere((g) => g.id == garmentId);
    if (index == -1) return;

    closet[index] = closet[index].copyWith(
      offsetX: offsetX,
      offsetY: offsetY,
      scale: scale,
      rotation: rotation,
    );

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'closet': closet.map((g) => g.toMap()).toList(),
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          closet: closet,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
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

  /// Fondos: Guardar fondo en uno de los 3 slots (opcionalmente cobrando precio de tienda)
  Future<void> updateBackgroundSlot({
    required String petId,
    required String coupleId,
    required int slotIndex,
    Uint8List? backgroundBytes,
    String? customUrl,
    int price = 0,
  }) async {
    final current = await getPet(petId);
    if (current == null) return;
    if (price > 0 && current.coins < price) return;
    final now = DateTime.now();
    final newCoins = max(0, current.coins - price);

    final slots = List<String?>.from(current.backgroundSlots);
    while (slots.length < 3) {
      slots.add(null);
    }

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
    slots[slotIndex] = newBgUrl;

    if (_firestore != null) {
      final Map<String, dynamic> updateData = {
        'backgroundSlots': slots,
        'activeBackgroundSlotIndex': slotIndex,
        'backgroundUrl': newBgUrl,
        'updatedAt': now.toIso8601String(),
      };
      if (price > 0) {
        updateData['coins'] = newCoins;
      }
      await _firestore!.collection('pets').doc(petId).set(updateData, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          backgroundSlots: slots,
          activeBackgroundSlotIndex: slotIndex,
          backgroundUrl: newBgUrl,
          coins: price > 0 ? newCoins : _mockPets[petId]!.coins,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Fondos: Cambiar slot de fondo activo
  Future<void> setActiveBackgroundSlot({
    required String petId,
    required int slotIndex,
  }) async {
    final current = await getPet(petId);
    if (current == null) return;
    final now = DateTime.now();

    final slots = current.backgroundSlots;
    final bgUrl = (slotIndex >= 0 && slotIndex < slots.length) ? slots[slotIndex] : null;

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'activeBackgroundSlotIndex': slotIndex,
        'backgroundUrl': bgUrl,
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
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

  /// Clóset: Editar prenda existente
  Future<void> updateGarment({
    required String petId,
    required String coupleId,
    required String garmentId,
    required Uint8List clothesBytes,
    String? newName,
  }) async {
    final current = await getPet(petId);
    if (current == null) return;

    final closet = List<GarmentItem>.from(current.closet);
    final index = closet.indexWhere((g) => g.id == garmentId);
    if (index == -1) return;

    final imageUrl = await uploadImageBytes(
      coupleId: coupleId,
      filename: '${garmentId}_$petId.png',
      bytes: clothesBytes,
    );

    final existing = closet[index];
    final updatedGarment = existing.copyWith(
      name: (newName != null && newName.trim().isNotEmpty) ? newName.trim() : existing.name,
      imageUrl: imageUrl,
    );
    closet[index] = updatedGarment;

    final isActive = current.activeGarmentId == garmentId;
    final now = DateTime.now();

    if (_firestore != null) {
      final Map<String, dynamic> updateData = {
        'closet': closet.map((g) => g.toMap()).toList(),
        'updatedAt': now.toIso8601String(),
      };
      if (isActive) {
        updateData['clothesImageUrl'] = imageUrl;
      }
      await _firestore!.collection('pets').doc(petId).set(updateData, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          closet: closet,
          clothesImageUrl: isActive ? imageUrl : _mockPets[petId]!.clothesImageUrl,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Clóset: Eliminar prenda
  Future<void> deleteGarment({
    required String petId,
    required String garmentId,
  }) async {
    final current = await getPet(petId);
    if (current == null) return;

    final closet = List<GarmentItem>.from(current.closet)..removeWhere((g) => g.id == garmentId);
    final isActive = current.activeGarmentId == garmentId;
    final now = DateTime.now();

    if (_firestore != null) {
      final Map<String, dynamic> updateData = {
        'closet': closet.map((g) => g.toMap()).toList(),
        'updatedAt': now.toIso8601String(),
      };
      if (isActive) {
        updateData['activeGarmentId'] = null;
        updateData['clothesImageUrl'] = null;
      }
      await _firestore!.collection('pets').doc(petId).set(updateData, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          closet: closet,
          activeGarmentId: isActive ? null : _mockPets[petId]!.activeGarmentId,
          clothesImageUrl: isActive ? null : _mockPets[petId]!.clothesImageUrl,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Alimentación: Guardar fruta dibujada a mano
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

    final current = await getPet(petId);
    final drawnFruits = Map<String, String>.from(current?.drawnFruits ?? {});
    drawnFruits[fruitKey] = fruitUrl;
    final now = DateTime.now();

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'drawnFruits': drawnFruits,
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          drawnFruits: drawnFruits,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Tienda: Comprar / Adquirir fruta (consumible)
  Future<void> buyFruit({
    required String petId,
    required String fruitKey,
    int quantity = 1,
    int price = 0,
  }) async {
    final current = await getPet(petId);
    final currentCoins = current?.coins ?? 120;
    if (price > 0 && currentCoins < price) return;
    final inventory = Map<String, int>.from(current?.foodInventory ?? {});
    inventory[fruitKey] = (inventory[fruitKey] ?? 0) + quantity;
    final newCoins = (currentCoins - price).clamp(0, 999999);
    final now = DateTime.now();

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'foodInventory': inventory,
        'coins': newCoins,
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          foodInventory: inventory,
          coins: newCoins,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Compra rápida por lote (1 sola escritura en Firestore para múltiples toques / mantener presionado).
  Future<void> buyFoodBatch({
    required String petId,
    required Map<String, int> quantities,
    required int totalCost,
  }) async {
    if (quantities.isEmpty) return;
    final current = await getPet(petId);
    final currentCoins = current?.coins ?? 120;
    final actualCost = totalCost.clamp(0, currentCoins);
    final inventory = Map<String, int>.from(current?.foodInventory ?? {});
    quantities.forEach((key, qty) {
      if (qty > 0) {
        inventory[key] = (inventory[key] ?? 0) + qty;
      }
    });
    final newCoins = (currentCoins - actualCost).clamp(0, 999999);
    final now = DateTime.now();

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'foodInventory': inventory,
        'coins': newCoins,
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          foodInventory: inventory,
          coins: newCoins,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Monedas: Agregar monedas (ganadas en minijuegos)
  Future<void> addCoins({
    required String petId,
    required int amount,
  }) async {
    final current = await getPet(petId);
    final currentCoins = current?.coins ?? 999;
    final newCoins = (currentCoins + amount).clamp(0, 999999);
    final now = DateTime.now();

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'coins': newCoins,
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          coins: newCoins,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Enseñar Lenguaje: Agregar frase a la mascota (máx 100 caracteres)
  Future<void> addCustomPhrase({
    required String petId,
    required String phrase,
  }) async {
    final clean = phrase.trim();
    if (clean.isEmpty) return;
    final text = clean.length > 100 ? clean.substring(0, 100) : clean;

    final current = await getPet(petId);
    final phrases = List<String>.from(current?.customPhrases ?? PetModel.defaultPhrases);
    if (!phrases.contains(text)) {
      phrases.add(text);
    }
    final now = DateTime.now();

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'customPhrases': phrases,
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          customPhrases: phrases,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Enseñar Lenguaje: Eliminar frase
  Future<void> removeCustomPhrase({
    required String petId,
    required String phrase,
  }) async {
    final current = await getPet(petId);
    final phrases = List<String>.from(current?.customPhrases ?? PetModel.defaultPhrases);
    phrases.remove(phrase);
    final now = DateTime.now();

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'customPhrases': phrases,
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          customPhrases: phrases,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Alimentación: Dar fruta, plato fuerte o bebida a la mascota (consume 1 del inventario).
  Future<void> feedPet({
    required String petId,
    required String fruitKey,
  }) async {
    final current = await getPet(petId);
    final inventory = Map<String, int>.from(current?.foodInventory ?? {});
    final currentCount = inventory[fruitKey] ?? 0;
    if (currentCount > 0) {
      inventory[fruitKey] = currentCount - 1;
    }
    final now = DateTime.now();
    final foodInfo = findFoodInfoByKey(fruitKey);
    final isEnergyPotion = foodInfo?.isEnergyPotion == true;
    final isDrink = foodInfo?.isDrink ?? (fruitKey == 'agua');
    final boost = foodInfo?.restoreAmount ??
        (isDrink ? PetModel.kWaterThirstBoost : PetModel.kFruitHungerBoost);

    final nextHunger = (isDrink || isEnergyPotion)
        ? (current?.hungerValue ?? 1.0)
        : ((current?.hungerAt(now) ?? 0.7) + boost).clamp(0.05, 1.0);
    final nextThirst = (isDrink && !isEnergyPotion)
        ? ((current?.thirstAt(now) ?? 0.65) + boost).clamp(0.05, 1.0)
        : (current?.thirstValue ?? 1.0);
    final nextEnergy = isEnergyPotion ? 1.0 : (current?.energyValue ?? 1.0);

    if (_firestore != null) {
      final updateData = <String, dynamic>{
        'foodInventory': inventory,
        'updatedAt': now.toIso8601String(),
      };
      if (isEnergyPotion) {
        updateData['energyValue'] = 1.0;
        updateData['lastSleptAt'] = now.toIso8601String();
        updateData['isSleeping'] = false;
      } else if (isDrink) {
        updateData['thirstValue'] = nextThirst;
        updateData['lastWateredAt'] = now.toIso8601String();
      } else {
        updateData['hungerValue'] = nextHunger;
        updateData['lastFedAt'] = now.toIso8601String();
      }
      await _firestore!.collection('pets').doc(petId).set(updateData, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          foodInventory: inventory,
          hungerValue: (isDrink || isEnergyPotion) ? current?.hungerValue : nextHunger,
          lastFedAt: (isDrink || isEnergyPotion) ? current?.lastFedAt : now,
          thirstValue: (isDrink && !isEnergyPotion) ? nextThirst : current?.thirstValue,
          lastWateredAt: (isDrink && !isEnergyPotion) ? now : current?.lastWateredAt,
          energyValue: isEnergyPotion ? nextEnergy : current?.energyValue,
          lastSleptAt: isEnergyPotion ? now : current?.lastSleptAt,
          isSleeping: isEnergyPotion ? false : current?.isSleeping,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Acariciar mascota: sube el ánimo (+25% bienestar)
  Future<void> petAnimal({
    required String petId,
  }) async {
    final current = await getPet(petId);
    final now = DateTime.now();
    final nextHappiness =
        ((current?.happinessAt(now) ?? 0.75) + PetModel.kPetHappinessBoost).clamp(0.05, 1.0);

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'happinessValue': nextHappiness,
        'lastPettedAt': now.toIso8601String(),
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          happinessValue: nextHappiness,
          lastPettedAt: now,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Sed: Dar agua a la mascota (+35% sed)
  Future<void> waterPet({
    required String petId,
  }) async {
    final current = await getPet(petId);
    final now = DateTime.now();
    final nextThirst =
        ((current?.thirstAt(now) ?? 0.65) + PetModel.kWaterThirstBoost).clamp(0.05, 1.0);

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'thirstValue': nextThirst,
        'lastWateredAt': now.toIso8601String(),
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          thirstValue: nextThirst,
          lastWateredAt: now,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Resultado consolidado de un minijuego en UNA sola escritura a Firestore:
  /// - Suma monedas y EXP (subiendo de nivel si aplica)
  /// - Gasta 15% de comida, 15% de agua y 15% de sueño/energía por el esfuerzo de jugar
  /// - Aumenta +25% el bienestar/felicidad
  Future<void> applyMinigameOutcome({
    required String petId,
    required int coinsDelta,
    required int expDelta,
    double hungerDrain = PetModel.kGameHungerDrain,
    double thirstDrain = PetModel.kGameThirstDrain,
    double energyDrain = PetModel.kGameEnergyDrain,
    double happinessBoost = PetModel.kGameHappinessBoost,
  }) async {
    final current = await getPet(petId);
    if (current == null) return;
    final now = DateTime.now();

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

    final updateData = <String, dynamic>{
      'coins': newCoins,
      'level': newLevel,
      'experience': newExp,
      'hungerValue': nextHunger,
      'lastFedAt': now.toIso8601String(),
      'thirstValue': nextThirst,
      'lastWateredAt': now.toIso8601String(),
      'happinessValue': nextHappiness,
      'lastPettedAt': now.toIso8601String(),
      'updatedAt': now.toIso8601String(),
    };
    if (!current.isSleeping) {
      updateData['energyValue'] = nextEnergy;
      updateData['lastSleptAt'] = now.toIso8601String();
    }

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set(updateData, SetOptions(merge: true));
    } else if (_mockPets.containsKey(petId)) {
      final updated = _mockPets[petId]!.copyWith(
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

  /// Sueño: Apagar / Encender la luz (preserva energía, hambre y sed continuos sin saltos)
  Future<void> toggleSleep({
    required String petId,
    required bool isSleeping,
  }) async {
    final current = await getPet(petId);
    final now = DateTime.now();
    final currentEnergy = current?.energyAt(now) ?? 1.0;
    final currentHunger = current?.hungerAt(now) ?? 1.0;
    final currentThirst = current?.thirstAt(now) ?? 1.0;

    final updateData = <String, dynamic>{
      'isSleeping': isSleeping,
      'energyValue': currentEnergy,
      'hungerValue': currentHunger,
      'lastFedAt': now.toIso8601String(),
      'thirstValue': currentThirst,
      'lastWateredAt': now.toIso8601String(),
      'updatedAt': now.toIso8601String(),
    };
    if (isSleeping) {
      updateData['sleepStartedAt'] = now.toIso8601String();
    } else {
      updateData['lastSleptAt'] = now.toIso8601String();
    }

    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set(updateData, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          isSleeping: isSleeping,
          energyValue: currentEnergy,
          hungerValue: currentHunger,
          lastFedAt: now,
          thirstValue: currentThirst,
          lastWateredAt: now,
          sleepStartedAt: isSleeping ? now : _mockPets[petId]?.sleepStartedAt,
          lastSleptAt: !isSleeping ? now : _mockPets[petId]?.lastSleptAt,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
  }

  /// Experiencia & Nivel de la mascota
  Future<void> addExperience({
    required String petId,
    required int expDelta,
  }) async {
    final current = await getPet(petId);
    if (current == null) return;

    int newLevel = current.level;
    int newExp = current.experience + expDelta;

    while (newExp >= (newLevel * 100)) {
      newExp -= (newLevel * 100);
      newLevel += 1;
    }

    final now = DateTime.now();
    if (_firestore != null) {
      await _firestore!.collection('pets').doc(petId).set({
        'level': newLevel,
        'experience': newExp,
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockPets.containsKey(petId)) {
        final updated = _mockPets[petId]!.copyWith(
          level: newLevel,
          experience: newExp,
          updatedAt: now,
        );
        _mockPets[petId] = updated;
        _mockControllers[petId]?.add(updated);
      }
    }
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
      await _firestore!.collection('pets').doc(petId).set({
        'backgroundUrl': backgroundUrl,
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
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
      await _firestore!.collection('pets').doc(petId).set({
        'bodyImageUrl': bodyUrl,
        'eyesConfig': eyesConfig.toMap(),
        'updatedAt': now.toIso8601String(),
      }, SetOptions(merge: true));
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
