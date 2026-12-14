import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/services/audio_service.dart';
import '../../../../core/theme/garabu_theme.dart';
import '../../../../core/widgets/garabu_image.dart';
import '../../../canvas/domain/clothing_catalog.dart';
import '../../../canvas/presentation/fruit_canvas_screen.dart';
import '../../../pet/data/pet_repository.dart';
import '../../../pet/domain/pet_model.dart';

class CatalogBackground {
  final String id;
  final String title;
  final String assetPath;
  final String description;
  final int price;

  const CatalogBackground({
    required this.id,
    required this.title,
    required this.assetPath,
    required this.description,
    this.price = 100,
  });
}

const List<CatalogBackground> kCatalogBackgrounds = [
  CatalogBackground(
    id: 'habitacion_acogedora',
    title: 'Habitación Acogedora',
    assetPath: 'assets/backgrounds/habitacion_acogedora.jpg',
    description: 'Boceto de cuarto cálido con escritorio, plantas y ventana.',
    price: 350,
  ),
  CatalogBackground(
    id: 'jardin_flores',
    title: 'Jardín de Flores',
    assetPath: 'assets/backgrounds/jardin_flores.jpg',
    description: 'Boceto de jardín al aire libre con flores, mariposas y cerca.',
    price: 420,
  ),
  CatalogBackground(
    id: 'noche_estrellada',
    title: 'Noche Estrellada',
    assetPath: 'assets/backgrounds/noche_estrellada.jpg',
    description: 'Cielo nocturno de estrellas, luna y constelaciones.',
    price: 520,
  ),
  CatalogBackground(
    id: 'cafeteria_paris',
    title: 'Cafetería de París',
    assetPath: 'assets/backgrounds/cafeteria_paris.jpg',
    description: 'Bistró parisino con sombrilla, mesita y croasán.',
    price: 480,
  ),
  CatalogBackground(
    id: 'bosque_magico',
    title: 'Bosque Mágico',
    assetPath: 'assets/backgrounds/bosque_magico.jpg',
    description: 'Árbol sabio y mágico con farol y luciérnagas.',
    price: 680,
  ),
];

class ShopBottomSheet extends ConsumerStatefulWidget {
  final PetModel pet;
  final int initialTab;
  final FoodCategory initialFoodCategory;

  const ShopBottomSheet({
    super.key,
    required this.pet,
    this.initialTab = 0,
    this.initialFoodCategory = FoodCategory.main,
  });

  static void show({
    required BuildContext context,
    required PetModel pet,
    int initialTab = 0,
    FoodCategory initialFoodCategory = FoodCategory.main,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ShopBottomSheet(
        pet: pet,
        initialTab: initialTab,
        initialFoodCategory: initialFoodCategory,
      ),
    );
  }

  @override
  ConsumerState<ShopBottomSheet> createState() => _ShopBottomSheetState();
}

class _ShopBottomSheetState extends ConsumerState<ShopBottomSheet> {
  late int _selectedTab;
  late FoodCategory _selectedFoodCat;
  ClothingCategory _selectedClothingCat = ClothingCategory.bows;
  String? _animatingItemKey;
  Timer? _pulseTimer;

  // Compra rápida (toques seguidos y mantener presionado) con escritura por lote optimista
  final Map<String, int> _pendingBuyQty = {};
  int _pendingSpentCoins = 0;
  Timer? _batchFlushTimer;
  Timer? _holdDelayTimer;
  Timer? _holdRepeatTimer;
  Future<void> _flushChain = Future<void>.value();
  bool _shownNoCoinsSnack = false;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
    _selectedFoodCat = widget.initialFoodCategory;
  }

  @override
  void dispose() {
    _stopHoldBuy();
    _pulseTimer?.cancel();
    _batchFlushTimer?.cancel();
    _flushPendingPurchases();
    super.dispose();
  }

  int _effectiveCoins(PetModel pet) => (pet.coins - _pendingSpentCoins).clamp(0, 999999);

  int _effectiveCount(Map<String, int> inventory, String key) =>
      (inventory[key] ?? 0) + (_pendingBuyQty[key] ?? 0);

  void _buyOneOptimistic(PetModel pet, String key, int price) {
    final s = ref.read(appStringsProvider);
    if (_effectiveCoins(pet) < price) {
      _stopHoldBuy();
      if (!_shownNoCoinsSnack && mounted) {
        _shownNoCoinsSnack = true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.tr(
              'No tienes suficientes monedas. ¡Juega minijuegos para ganar más!',
              'Not enough coins. Play minigames to earn more!',
            )),
            duration: const Duration(seconds: 2),
          ),
        );
        Future.delayed(const Duration(seconds: 2), () => _shownNoCoinsSnack = false);
      }
      return;
    }

    ref.read(audioServiceProvider).playCoin();
    ref.read(audioServiceProvider).hapticSelection();
    setState(() {
      _pendingBuyQty[key] = (_pendingBuyQty[key] ?? 0) + 1;
      _pendingSpentCoins += price;
      _animatingItemKey = key;
    });
    _pulseTimer?.cancel();
    _pulseTimer = Timer(const Duration(milliseconds: 140), () {
      if (mounted) setState(() => _animatingItemKey = null);
    });

    _batchFlushTimer?.cancel();
    _batchFlushTimer = Timer(const Duration(milliseconds: 420), _flushPendingPurchases);
  }

  void _startHoldBuy(String key, int price) {
    _stopHoldBuy();
    final pet = ref.read(currentPetProvider(widget.pet.id)).value ?? widget.pet;
    _buyOneOptimistic(pet, key, price);

    _holdDelayTimer = Timer(const Duration(milliseconds: 260), () {
      if (!mounted) return;
      _holdRepeatTimer = Timer.periodic(const Duration(milliseconds: 105), (_) {
        if (!mounted) {
          _stopHoldBuy();
          return;
        }
        final livePet = ref.read(currentPetProvider(widget.pet.id)).value ?? widget.pet;
        _buyOneOptimistic(livePet, key, price);
      });
    });
  }

  void _stopHoldBuy() {
    _holdDelayTimer?.cancel();
    _holdDelayTimer = null;
    _holdRepeatTimer?.cancel();
    _holdRepeatTimer = null;
  }

  void _flushPendingPurchases() {
    _batchFlushTimer?.cancel();
    if (_pendingBuyQty.isEmpty) return;

    final batchQty = Map<String, int>.from(_pendingBuyQty);
    final batchCost = _pendingSpentCoins;
    final petRepo = ref.read(petRepositoryProvider);
    final petId = widget.pet.id;

    _flushChain = _flushChain.then((_) async {
      try {
        await petRepo.buyFoodBatch(
          petId: petId,
          quantities: batchQty,
          totalCost: batchCost,
        );
      } catch (_) {}
      // Restar exactamente lo que ya se sincronizó en Firestore
      if (mounted) {
        setState(() {
          batchQty.forEach((k, q) {
            final rem = (_pendingBuyQty[k] ?? 0) - q;
            if (rem <= 0) {
              _pendingBuyQty.remove(k);
            } else {
              _pendingBuyQty[k] = rem;
            }
          });
          _pendingSpentCoins = (_pendingSpentCoins - batchCost).clamp(0, 999999);
        });
      }
    });
  }

  Future<void> _onBuyClothing(CatalogItem item, PetModel pet) async {
    if (pet.coins < item.price) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No tienes suficientes monedas para esta prenda.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    if (pet.closet.length >= kMaxClosetSlots &&
        !pet.closet.any((g) => g.id == item.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tu clóset alcanzó el límite de $kMaxClosetSlots prendas.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    setState(() => _animatingItemKey = item.id);
    ref.read(audioServiceProvider).playCoin();
    final garment = await item.toGarmentItem();
    final petRepo = ref.read(petRepositoryProvider);
    await petRepo.buyGarment(petId: pet.id, garment: garment, price: item.price);
    Future.delayed(const Duration(milliseconds: 280), () {
      if (mounted) setState(() => _animatingItemKey = null);
    });
  }

  Future<void> _applyBackgroundToSlot(PetModel pet, CatalogBackground bg) async {
    final alreadyOwned = pet.backgroundSlots.contains(bg.assetPath);
    if (!alreadyOwned && pet.coins < bg.price) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No tienes suficientes monedas para este fondo.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    final petRepo = ref.read(petRepositoryProvider);
    final chosenSlot = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: GarabuTheme.paperWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          'Equipar "${bg.title}"',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: GarabuTheme.deepEspresso,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              alreadyOwned
                  ? 'Selecciona en cuál de los 3 slots deseas ubicar este fondo:'
                  : 'Costo: ${bg.price} monedas. Selecciona en cuál de los 3 slots deseas guardarlo:',
              style: const TextStyle(fontSize: 13, color: GarabuTheme.textSecondary),
            ),
            const SizedBox(height: 16),
            for (int i = 0; i < 3; i++) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: ListTile(
                  dense: true,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: GarabuTheme.warmSand),
                  ),
                  tileColor: Colors.white,
                  leading: CircleAvatar(
                    radius: 14,
                    backgroundColor: GarabuTheme.primaryBrown,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  title: Text(
                    'Slot #${i + 1}',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: GarabuTheme.deepEspresso),
                  ),
                  subtitle: Text(
                    pet.backgroundSlots.length > i && pet.backgroundSlots[i] != null
                        ? 'Ocupado (se reemplazará)'
                        : 'Vacío',
                    style: const TextStyle(fontSize: 11),
                  ),
                  onTap: () => Navigator.of(ctx).pop(i),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    if (chosenSlot == null) return;

    ref.read(audioServiceProvider).playCoin();
    await petRepo.updateBackgroundSlot(
      petId: pet.id,
      coupleId: pet.coupleId,
      slotIndex: chosenSlot,
      customUrl: bg.assetPath,
      price: alreadyOwned ? 0 : bg.price,
    );
  }

  Future<void> _showCoinPacksModal(BuildContext context, AppStrings s) async {
    ref.read(audioServiceProvider).playTap();
    final packs = [
      (
        title: s.tr('Puñado de Monedas', 'Handful of Coins'),
        coins: 500,
        price: '\$0.99',
        tag: null,
        color: const Color(0xFFFFF8E1),
      ),
      (
        title: s.tr('Bolsa Garabu', 'Garabu Pouch'),
        coins: 1500,
        price: '\$2.49',
        tag: s.tr('Popular', 'Popular'),
        color: const Color(0xFFFFECB3),
      ),
      (
        title: s.tr('Cofre de Tesoro', 'Treasure Chest'),
        coins: 4000,
        price: '\$4.99',
        tag: s.tr('Mejor valor', 'Best value'),
        color: const Color(0xFFFFE082),
      ),
    ];

    await showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF8EE),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: GarabuTheme.primaryBrown, width: 1.8),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.monetization_on_rounded, color: Color(0xFFFFA000), size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.getCoins,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, color: GarabuTheme.textSecondary),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              for (final p in packs) ...[
                Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () {
                      ref.read(audioServiceProvider).playTap();
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(s.coinsComingSoon),
                          duration: const Duration(seconds: 3),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: GarabuTheme.warmSand, width: 1.3),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: p.color,
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFFFFB300)),
                            ),
                            child: const Icon(
                              Icons.monetization_on_rounded,
                              color: Color(0xFFFF8F00),
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      '+${p.coins}',
                                      style: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w900,
                                        color: GarabuTheme.deepEspresso,
                                      ),
                                    ),
                                    if (p.tag != null) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFF3E0),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: const Color(0xFFFFB74D)),
                                        ),
                                        child: Text(
                                          p.tag!,
                                          style: const TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFFE65100),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                Text(
                                  p.title,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: GarabuTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: GarabuTheme.primaryBrown,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              p.price,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 2),
              Text(
                s.comingSoon,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: GarabuTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final petAsync = ref.watch(currentPetProvider(widget.pet.id));
    final pet = petAsync.value ?? widget.pet;
    final drawnFruits = pet.drawnFruits;
    final inventory = pet.foodInventory;
    final s = ref.watch(appStringsProvider);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: const BoxDecoration(
        color: GarabuTheme.cardSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 28,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Barra de agarre
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: GarabuTheme.warmSand,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Encabezado con saldo de Monedas Garabu
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(10, 4, 5, 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFFFD54F)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.monetization_on_rounded, color: Color(0xFFFFA000), size: 18),
                        const SizedBox(width: 5),
                        Text(
                          '${_effectiveCoins(pet)}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                        const SizedBox(width: 7),
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _showCoinPacksModal(context, s),
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: const BoxDecoration(
                              color: Color(0xFFFFA000),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.add_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, color: GarabuTheme.textSecondary),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Pestañas SOLO con iconos (sin nombres de texto)
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: GarabuTheme.warmSand.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                // 1. Icono de Comida
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedTab = 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: _selectedTab == 0 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: _selectedTab == 0
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.06),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                )
                              ]
                            : null,
                      ),
                      child: Icon(
                        Icons.restaurant_rounded,
                        size: 22,
                        color: _selectedTab == 0 ? GarabuTheme.primaryBrown : GarabuTheme.textSecondary,
                      ),
                    ),
                  ),
                ),

                // 2. Icono de Ropa
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedTab = 1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: _selectedTab == 1 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: _selectedTab == 1
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.06),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                )
                              ]
                            : null,
                      ),
                      child: Icon(
                        Icons.checkroom_rounded,
                        size: 22,
                        color: _selectedTab == 1 ? GarabuTheme.primaryBrown : GarabuTheme.textSecondary,
                      ),
                    ),
                  ),
                ),

                // 3. Icono de Fondos
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedTab = 2),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: _selectedTab == 2 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: _selectedTab == 2
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.06),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                )
                              ]
                            : null,
                      ),
                      child: Icon(
                        Icons.wallpaper_rounded,
                        size: 22,
                        color: _selectedTab == 2 ? GarabuTheme.primaryBrown : GarabuTheme.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Contenido de la pestaña
          if (_selectedTab == 0) ...[
            // Sub-secciones de comida (igual que en Ropa): Principal, Comida rápida, Bebidas, Pociones
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                children: [
                  _buildFoodCategoryPill(s.tr('Principal', 'Main'), FoodCategory.main),
                  const SizedBox(width: 8),
                  _buildFoodCategoryPill(s.tr('Comida rápida', 'Fast Food'), FoodCategory.fastFood),
                  const SizedBox(width: 8),
                  _buildFoodCategoryPill(s.tr('Bebidas', 'Drinks'), FoodCategory.drinks),
                  const SizedBox(width: 8),
                  _buildFoodCategoryPill(s.tr('Pociones', 'Potions'), FoodCategory.potions),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildFoodGrid(
                      context: context,
                      items: foodItemsForCategory(_selectedFoodCat),
                      pet: pet,
                      drawnFruits: drawnFruits,
                      inventory: inventory,
                      s: s,
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ] else if (_selectedTab == 1) ...[
            // Pestaña Ropa (25 Accesorios en 5 categorías limpias sin emojis)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                children: [
                  _buildCategoryPill(s.tr('Lazos', 'Bows'), ClothingCategory.bows),
                  const SizedBox(width: 8),
                  _buildCategoryPill(s.tr('Lentes', 'Glasses'), ClothingCategory.glasses),
                  const SizedBox(width: 8),
                  _buildCategoryPill(s.tr('Gorras', 'Caps'), ClothingCategory.caps),
                  const SizedBox(width: 8),
                  _buildCategoryPill(s.tr('Sombreros', 'Hats'), ClothingCategory.hats),
                  const SizedBox(width: 8),
                  _buildCategoryPill(s.tr('Zapatos', 'Shoes'), ClothingCategory.shoes),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Cuadrícula de 5 artículos de la categoría activa
            Expanded(
              child: Builder(
                builder: (context) {
                  final filteredItems = kClothingCatalog
                      .where((item) => item.category == _selectedClothingCat)
                      .toList();

                  return GridView.builder(
                    itemCount: filteredItems.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.72,
                    ),
                    itemBuilder: (context, index) {
                      final item = filteredItems[index];
                      final isOwned = pet.closet.any((g) => g.id == item.id);
                      final isAnimating = _animatingItemKey == item.id;

                      return AnimatedScale(
                        scale: isAnimating ? 1.08 : 1.0,
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutBack,
                        child: Container(
                          decoration: BoxDecoration(
                            color: GarabuTheme.paperWhite,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isAnimating
                                  ? GarabuTheme.primaryBrown
                                  : GarabuTheme.warmSand.withValues(alpha: 0.7),
                              width: isAnimating ? 2.0 : 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.all(6),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              // Vista previa dibujada con canvas
                              Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: GarabuTheme.warmSand.withValues(alpha: 0.4)),
                                ),
                                child: Center(
                                  child: _AccessoryCanvasPreview(
                                    painter: item.painter,
                                    size: 50,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),

                              // Nombre del accesorio
                              Text(
                                item.name,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: GarabuTheme.deepEspresso,
                                  height: 1.1,
                                ),
                              ),
                              const SizedBox(height: 6),

                              // Botón de Comprar o 'En Clóset'
                              if (isOwned)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE8F5E9),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFF81C784), width: 0.8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.check_circle_rounded, size: 10, color: Color(0xFF2E7D32)),
                                      const SizedBox(width: 3),
                                      Text(
                                        s.tr('En Clóset', 'Owned'),
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF2E7D32),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                InkWell(
                                  onTap: () => _onBuyClothing(item, pet),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFF8E1),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFFFFD54F), width: 0.8),
                                    ),
                                    child: Text(
                                      '🪙 ${item.price}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFFE65100),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ] else ...[
            // Pestaña Fondos
            Expanded(
              child: ListView.separated(
                itemCount: kCatalogBackgrounds.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final bg = kCatalogBackgrounds[index];
                  final isEquipped = pet.backgroundSlots.contains(bg.assetPath);

                  return Container(
                    decoration: BoxDecoration(
                      color: GarabuTheme.paperWhite,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isEquipped ? GarabuTheme.primaryBrown : GarabuTheme.warmSand,
                        width: isEquipped ? 2 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: GarabuImage(
                            imageUrl: bg.assetPath,
                            width: 68,
                            height: 68,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                bg.title,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                  color: GarabuTheme.deepEspresso,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                bg.description,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: GarabuTheme.textSecondary,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '🪙 ${bg.price}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFE65100),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () => _applyBackgroundToSlot(pet, bg),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isEquipped ? GarabuTheme.warmSand : GarabuTheme.primaryBrown,
                            foregroundColor: isEquipped ? GarabuTheme.deepEspresso : Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            elevation: 0,
                          ),
                          child: Text(
                            isEquipped ? s.tr('En Slot', 'Equipped') : s.tr('Equipar', 'Equip'),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFoodCategoryPill(String title, FoodCategory category) {
    final isSelected = _selectedFoodCat == category;
    return InkWell(
      onTap: () {
        ref.read(audioServiceProvider).hapticSelection();
        setState(() => _selectedFoodCat = category);
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? GarabuTheme.primaryBrown : GarabuTheme.paperWhite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? GarabuTheme.primaryBrown
                : GarabuTheme.warmSand.withValues(alpha: 0.8),
          ),
        ),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            color: isSelected ? Colors.white : GarabuTheme.deepEspresso,
          ),
        ),
      ),
    );
  }

  Widget _buildFoodGrid({
    required BuildContext context,
    required List<FruitInfo> items,
    required PetModel pet,
    required Map<String, String> drawnFruits,
    required Map<String, int> inventory,
    required AppStrings s,
  }) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.76,
      ),
      itemBuilder: (context, index) {
        final fruit = items[index];
        final isReady = !fruit.requiresDrawing || drawnFruits.containsKey(fruit.key);
        final count = _effectiveCount(inventory, fruit.key);
        final isAnimating = _animatingItemKey == fruit.key;
        final canAfford = _effectiveCoins(pet) >= fruit.price;
        final restorePct = (fruit.restoreAmount * 100).round();

        final effectText = fruit.isEnergyPotion
            ? s.tr('+100% energía', '+100% energy')
            : (fruit.isDrink
                ? s.tr('+$restorePct% sed', '+$restorePct% thirst')
                : s.tr('+$restorePct% hambre', '+$restorePct% hunger'));

        Widget buildIconCircle() {
          if (fruit.isEnergyPotion) {
            return Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFFE3F2FD),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF64B5F6), width: 2.0),
              ),
              child: const Center(child: EnergyPotionDoodleWidget(size: 38)),
            );
          }
          return Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: fruit.color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: fruit.color.withValues(alpha: 0.4),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              isReady
                  ? (fruit.isDrink
                      ? Icons.local_drink_rounded
                      : Icons.add_shopping_cart_rounded)
                  : Icons.edit_rounded,
              size: 20,
              color: Colors.white,
            ),
          );
        }

        return AnimatedScale(
          scale: isAnimating ? 1.07 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutBack,
          child: Container(
            decoration: BoxDecoration(
              color: GarabuTheme.paperWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isAnimating
                    ? GarabuTheme.primaryBrown
                    : GarabuTheme.warmSand.withValues(alpha: 0.7),
                width: isAnimating ? 2.0 : 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Tocar rápido o MANTENER PRESIONADO para comprar en ráfaga sin levantar el dedo
                Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: isReady ? (_) => _startHoldBuy(fruit.key, fruit.price) : null,
                  onPointerUp: isReady ? (_) => _stopHoldBuy() : null,
                  onPointerCancel: isReady ? (_) => _stopHoldBuy() : null,
                  child: GestureDetector(
                    onTap: !isReady
                        ? () {
                            Navigator.of(context).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => FruitCanvasScreen(pet: pet, fruit: fruit),
                              ),
                            );
                          }
                        : null,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.topRight,
                      children: [
                        buildIconCircle(),
                        if (count > 0)
                          Positioned(
                            right: -3,
                            top: -3,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: GarabuTheme.deepEspresso,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '$count',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  fruit.localizedName(isEn: s.isEn),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.2,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                Text(
                  effectText,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: fruit.isEnergyPotion
                        ? const Color(0xFF1565C0)
                        : (fruit.isDrink ? const Color(0xFF0288D1) : GarabuTheme.textSecondary),
                  ),
                ),
                const SizedBox(height: 3),
                if (!isReady)
                  InkWell(
                    onTap: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => FruitCanvasScreen(pet: pet, fruit: fruit),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: GarabuTheme.warmSand.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        s.tr('Dibujar', 'Draw'),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: GarabuTheme.primaryBrown,
                        ),
                      ),
                    ),
                  )
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (_) => _startHoldBuy(fruit.key, fruit.price),
                        onPointerUp: (_) => _stopHoldBuy(),
                        onPointerCancel: (_) => _stopHoldBuy(),
                        child: Opacity(
                          opacity: canAfford ? 1.0 : 0.45,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF8E1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFFFD54F), width: 0.8),
                            ),
                            child: Text(
                              '${fruit.price}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFE65100),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (fruit.requiresDrawing) ...[
                        const SizedBox(width: 3),
                        Tooltip(
                          message: s.tr('Redibujar', 'Redraw'),
                          child: InkWell(
                            onTap: () {
                              Navigator.of(context).pop();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => FruitCanvasScreen(pet: pet, fruit: fruit),
                                ),
                              );
                            },
                            child: const Padding(
                              padding: EdgeInsets.all(2.0),
                              child: Icon(Icons.edit_rounded,
                                  size: 12, color: GarabuTheme.textSecondary),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCategoryPill(String title, ClothingCategory category) {
    final isSelected = _selectedClothingCat == category;
    return InkWell(
      onTap: () => setState(() => _selectedClothingCat = category),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? GarabuTheme.primaryBrown : GarabuTheme.paperWhite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? GarabuTheme.primaryBrown : GarabuTheme.warmSand.withValues(alpha: 0.8),
          ),
        ),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            color: isSelected ? Colors.white : GarabuTheme.deepEspresso,
          ),
        ),
      ),
    );
  }
}

class _AccessoryCanvasPreview extends StatelessWidget {
  final void Function(Canvas canvas, Size size) painter;
  final double size;

  const _AccessoryCanvasPreview({
    required this.painter,
    this.size = 50.0,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _AccessoryCustomPainter(painter),
      ),
    );
  }
}

class _AccessoryCustomPainter extends CustomPainter {
  final void Function(Canvas canvas, Size size) painterFn;

  _AccessoryCustomPainter(this.painterFn);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final scale = size.width / 300.0;
    canvas.scale(scale, scale);
    painterFn(canvas, const Size(300, 300));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
