import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/garabu_theme.dart';
import '../../../../core/widgets/garabu_image.dart';
import '../../../canvas/presentation/fruit_canvas_screen.dart';
import '../../../pet/domain/pet_model.dart';
import 'shop_bottom_sheet.dart';

class FeedBottomSheet extends ConsumerWidget {
  final PetModel pet;
  final void Function(FruitInfo fruit)? onFruitFed;
  final void Function(FruitInfo fruit, Offset globalPosition, int pointerId)? onFruitDragStart;
  final VoidCallback? onWaterGiven;
  final VoidCallback? onClose;
  final VoidCallback? onOpenShop;
  final bool embeddedInStack;

  const FeedBottomSheet({
    super.key,
    required this.pet,
    this.onFruitFed,
    this.onFruitDragStart,
    this.onWaterGiven,
    this.onClose,
    this.onOpenShop,
    this.embeddedInStack = false,
  });

  static void show({
    required BuildContext context,
    required PetModel pet,
    required void Function(FruitInfo fruit) onFruitFed,
    void Function(FruitInfo fruit, Offset globalPosition, int pointerId)? onFruitDragStart,
    VoidCallback? onWaterGiven,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => FeedBottomSheet(
        pet: pet,
        onFruitFed: onFruitFed,
        onFruitDragStart: onFruitDragStart,
        onWaterGiven: onWaterGiven,
      ),
    );
  }

  void _dismiss(BuildContext context) {
    if (embeddedInStack) {
      onClose?.call();
    } else {
      Navigator.of(context).pop();
    }
  }

  void _openShop(BuildContext context) {
    _dismiss(context);
    if (onOpenShop != null) {
      onOpenShop!();
    } else {
      ShopBottomSheet.show(context: context, pet: pet);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStringsProvider);
    final drawnFruits = pet.drawnFruits;
    final inventory = pet.foodInventory;

    // Todos los alimentos (principales + especiales + pociones) con stock > 0 salen en la alacena
    final availableItems = kAllFoodItems.where((f) => (inventory[f.key] ?? 0) > 0).toList();

    return Container(
      decoration: const BoxDecoration(
        color: GarabuTheme.cardSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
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

          // Encabezado de la Alacena
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.tr('Alacena de ${pet.name}', "${pet.name}'s Pantry"),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.tr(
                        'Desliza o toca un alimento para llevarlo a su boca',
                        'Slide or tap food to feed your Garabu',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        color: GarabuTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, color: GarabuTheme.textSecondary),
                onPressed: () => _dismiss(context),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Cuadrícula compacta estilo Alacena con cajoncitos (4 columnas)
          if (availableItems.isEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
              decoration: BoxDecoration(
                color: GarabuTheme.paperWhite,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: GarabuTheme.warmSand.withValues(alpha: 0.6)),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.kitchen_rounded,
                    size: 44,
                    color: GarabuTheme.primaryBrown.withValues(alpha: 0.5),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.tr('Tu alacena está vacía', 'Your pantry is empty'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: GarabuTheme.deepEspresso,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.tr(
                      'Ve a la tienda para conseguir frutas y agua fresca',
                      'Visit the shop to get fruits, drinks and potions',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: GarabuTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () => _openShop(context),
                    icon: const Icon(Icons.storefront_rounded, size: 18),
                    label: Text(s.tr('Abrir Tienda', 'Open Shop')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: GarabuTheme.primaryBrown,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.45,
              ),
              child: GridView.builder(
                shrinkWrap: true,
                physics: availableItems.length <= 12
                    ? const NeverScrollableScrollPhysics()
                    : const BouncingScrollPhysics(),
                itemCount: availableItems.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 0.84,
                ),
                itemBuilder: (context, index) {
                  final fruit = availableItems[index];
                  final isDrawn = drawnFruits.containsKey(fruit.key);
                  final imageUrl = drawnFruits[fruit.key];
                  final count = inventory[fruit.key] ?? 0;

                  return _DraggablePantryCell(
                    fruit: fruit,
                    isEn: s.isEn,
                    isDrawn: isDrawn,
                    imageUrl: imageUrl,
                    count: count,
                    onTap: () {
                      _dismiss(context);
                      onFruitFed?.call(fruit);
                    },
                    onDragStart: (globalPos, pointerId) {
                      _dismiss(context);
                      if (onFruitDragStart != null) {
                        onFruitDragStart!(fruit, globalPos, pointerId);
                      } else {
                        onFruitFed?.call(fruit);
                      }
                    },
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 14),

          // Acceso a la Tienda
          TextButton.icon(
            onPressed: () => _openShop(context),
            icon: const Icon(Icons.storefront_rounded, size: 18, color: GarabuTheme.primaryBrown),
            label: Text(
              s.tr('Ir a la Tienda', 'Go to Shop'),
              style: const TextStyle(
                color: GarabuTheme.primaryBrown,
                fontWeight: FontWeight.bold,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Celda de alacena que permite tanto tocar como deslizar directamente hacia Garabu.
class _DraggablePantryCell extends StatefulWidget {
  final FruitInfo fruit;
  final bool isEn;
  final bool isDrawn;
  final String? imageUrl;
  final int count;
  final VoidCallback onTap;
  final void Function(Offset globalPos, int pointerId) onDragStart;

  const _DraggablePantryCell({
    required this.fruit,
    required this.isEn,
    required this.isDrawn,
    required this.imageUrl,
    required this.count,
    required this.onTap,
    required this.onDragStart,
  });

  @override
  State<_DraggablePantryCell> createState() => _DraggablePantryCellState();
}

class _DraggablePantryCellState extends State<_DraggablePantryCell> {
  Offset? _downPos;
  bool _dragTriggered = false;

  @override
  Widget build(BuildContext context) {
    final fruit = widget.fruit;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        _downPos = e.position;
        _dragTriggered = false;
      },
      onPointerMove: (e) {
        if (_dragTriggered || _downPos == null) return;
        if ((e.position - _downPos!).distance > 4.0) {
          _dragTriggered = true;
          widget.onDragStart(e.position, e.pointer);
        }
      },
      onPointerUp: (e) {
        if (!_dragTriggered && _downPos != null) {
          widget.onTap();
        }
        _downPos = null;
        _dragTriggered = false;
      },
      onPointerCancel: (_) {
        _downPos = null;
        _dragTriggered = false;
      },
      child: Container(
        decoration: BoxDecoration(
          color: GarabuTheme.paperWhite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: GarabuTheme.warmSand,
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Stack(
          children: [
            Positioned(
              top: 0,
              right: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: GarabuTheme.primaryBrown,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${widget.count}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(height: 4),
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (widget.isDrawn || fruit.isEnergyPotion)
                          ? Colors.white
                          : fruit.color.withValues(alpha: 0.2),
                      border: Border.all(
                        color: fruit.color.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Center(
                      child: fruit.isEnergyPotion
                          ? const EnergyPotionDoodleWidget(size: 34)
                          : (widget.isDrawn && widget.imageUrl != null
                              ? Padding(
                                  padding: const EdgeInsets.all(3.0),
                                  child: GarabuImage(
                                    imageUrl: widget.imageUrl!,
                                    fit: BoxFit.contain,
                                  ),
                                )
                              : Icon(
                                  Icons.brush_rounded,
                                  color: fruit.color,
                                  size: 18,
                                )),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    fruit.localizedName(isEn: widget.isEn),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: GarabuTheme.deepEspresso,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
