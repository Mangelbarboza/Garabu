import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/services/audio_service.dart';
import '../../../../core/theme/garabu_theme.dart';
import '../../../../core/widgets/garabu_image.dart';
import '../../../canvas/presentation/clothes_canvas_screen.dart';
import '../../../lobby/domain/couple_model.dart';
import '../../../pet/data/pet_repository.dart';
import '../../../pet/domain/pet_model.dart';
import 'shop_bottom_sheet.dart';

class ClosetBottomSheet extends ConsumerStatefulWidget {
  final CoupleModel couple;
  final PetModel pet;
  final void Function(GarmentItem garment)? onEditGarmentPosition;

  const ClosetBottomSheet({
    super.key,
    required this.couple,
    required this.pet,
    this.onEditGarmentPosition,
  });

  static void show(
    BuildContext context,
    CoupleModel couple,
    PetModel pet, {
    void Function(GarmentItem garment)? onEditGarmentPosition,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ClosetBottomSheet(
        couple: couple,
        pet: pet,
        onEditGarmentPosition: onEditGarmentPosition,
      ),
    );
  }

  @override
  ConsumerState<ClosetBottomSheet> createState() => _ClosetBottomSheetState();
}

class _ClosetBottomSheetState extends ConsumerState<ClosetBottomSheet> {
  late List<String> _localEquippedIds;

  @override
  void initState() {
    super.initState();
    _localEquippedIds = List.from(widget.pet.resolvedEquippedGarmentIds);
  }

  Widget _buildGarmentThumbnail(String imageUrl) {
    return GarabuImage(
      imageUrl: imageUrl,
      fit: BoxFit.contain,
    );
  }

  void _openDirectEditOnPet(GarmentItem garment) {
    // Asegurar que la prenda quede visible al editarla directamente sobre la mascota
    if (!_localEquippedIds.contains(garment.id) && _localEquippedIds.length < 5) {
      _localEquippedIds.add(garment.id);
      ref.read(audioServiceProvider).playTap();
    ref.read(petRepositoryProvider).updateEquippedGarments(
            petId: widget.pet.id,
            garmentIds: _localEquippedIds,
          );
    }
    Navigator.of(context).pop();
    widget.onEditGarmentPosition?.call(garment);
  }

  void _toggleGarmentEquip(String garmentId) {
    final s = ref.read(appStringsProvider);
    setState(() {
      if (_localEquippedIds.contains(garmentId)) {
        _localEquippedIds.remove(garmentId);
      } else {
        if (_localEquippedIds.length >= 5) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                s.tr(
                  'Máximo 5 prendas equipadas. Quita una primero.',
                  'Maximum 5 equipped items. Remove one first.',
                ),
              ),
              duration: const Duration(seconds: 2),
            ),
          );
          return;
        }
        _localEquippedIds.add(garmentId);
      }
    });

    ref.read(audioServiceProvider).playTap();
    ref.read(petRepositoryProvider).updateEquippedGarments(
          petId: widget.pet.id,
          garmentIds: _localEquippedIds,
        );
  }

  int get _effectiveClosetLimit =>
      kMaxClosetSlots +
      (widget.couple.claimedStreakMilestones.contains(14) ? 2 : 0);

  void _openDrawNewGarment(PetModel livePet) {
    if (livePet.closet.length >= _effectiveClosetLimit) {
      final s = ref.read(appStringsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr(
              'Tu clóset alcanzó el límite de $_effectiveClosetLimit prendas.',
              'Your closet reached the limit of $_effectiveClosetLimit items.',
            ),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ClothesCanvasScreen(
          couple: widget.couple,
          pet: livePet,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final petAsync = ref.watch(currentPetProvider(widget.pet.id));
    final livePet = petAsync.value ?? widget.pet;
    final closet = livePet.closet;
    final maxSlots = _effectiveClosetLimit;
    final isFull = closet.length >= maxSlots;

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

          // Título y Contadores (Equipadas + Límite de 20 slots)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: GarabuTheme.primaryBrown.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.checkroom_rounded,
                      size: 22,
                      color: GarabuTheme.primaryBrown,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tr('Clóset de Garabu', "Garabu's Wardrobe"),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: GarabuTheme.deepEspresso,
                        ),
                      ),
                      Text(
                        s.tr(
                          'Equipadas: ${_localEquippedIds.length}/5 · Espacio: ${closet.length}/$maxSlots',
                          'Equipped: ${_localEquippedIds.length}/5 · Slots: ${closet.length}/$maxSlots',
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          color: GarabuTheme.textSecondary,
                        ),
                      ),
                    ],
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

          // Cuadrícula de prendas (hasta 20 slots)
          if (closet.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24.0),
              child: Column(
                children: [
                  const Icon(Icons.dry_cleaning_rounded, size: 48, color: GarabuTheme.warmSand),
                  const SizedBox(height: 8),
                  Text(
                    s.tr('Tu clóset está vacío.', 'Your wardrobe is empty.'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: GarabuTheme.deepEspresso),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.tr(
                      '¡Dibuja una prenda o visita la tienda de ropa!',
                      'Draw an outfit or visit the clothing shop!',
                    ),
                    style: const TextStyle(fontSize: 12.5, color: GarabuTheme.textSecondary),
                  ),
                ],
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 330),
              child: GridView.builder(
                shrinkWrap: true,
                physics: const BouncingScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  childAspectRatio: 0.80,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: closet.length,
                itemBuilder: (context, index) {
                  final garment = closet[index];
                  final isEquipped = _localEquippedIds.contains(garment.id);
                  final equipOrder = _localEquippedIds.indexOf(garment.id) + 1;

                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _toggleGarmentEquip(garment.id),
                    onLongPress: () => _openDirectEditOnPet(garment),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      decoration: BoxDecoration(
                        color: isEquipped
                            ? GarabuTheme.primaryBrown.withValues(alpha: 0.09)
                            : GarabuTheme.paperWhite,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isEquipped
                              ? GarabuTheme.primaryBrown
                              : GarabuTheme.warmSand.withValues(alpha: 0.8),
                          width: isEquipped ? 2.2 : 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned(
                            top: 8,
                            bottom: 24,
                            left: 8,
                            right: 8,
                            child: _buildGarmentThumbnail(garment.imageUrl),
                          ),
                          Positioned(
                            bottom: 5,
                            left: 4,
                            right: 4,
                            child: Text(
                              garment.name,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: isEquipped ? FontWeight.bold : FontWeight.w500,
                                color: isEquipped ? GarabuTheme.primaryBrown : GarabuTheme.deepEspresso,
                              ),
                            ),
                          ),
                          if (isEquipped)
                            Positioned(
                              top: 5,
                              right: 5,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                decoration: BoxDecoration(
                                  color: GarabuTheme.primaryBrown,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '#$equipOrder',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          // Botón para editar directamente sobre la mascota real
                          Positioned(
                            top: 3,
                            left: 3,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _openDirectEditOnPet(garment),
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.9),
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.08),
                                        blurRadius: 2,
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.tune_rounded,
                                    size: 13,
                                    color: GarabuTheme.primaryBrown,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 14),

          // Botones: Dibujar Prenda y Comprar Ropa
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: isFull ? null : () => _openDrawNewGarment(livePet),
                  icon: const Icon(Icons.brush_rounded, size: 17),
                  label: Text(
                    s.tr('Dibujar Prenda', 'Draw Outfit'),
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: GarabuTheme.primaryBrown,
                    side: BorderSide(
                      color: isFull ? GarabuTheme.warmSand : GarabuTheme.primaryBrown,
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    ShopBottomSheet.show(context: context, pet: livePet, initialTab: 1);
                  },
                  icon: const Icon(Icons.shopping_bag_rounded, size: 17),
                  label: Text(
                    s.tr('Comprar Ropa', 'Buy Clothes'),
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GarabuTheme.primaryBrown,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Botón al final para expandir capacidad del clóset (Próximamente)
          OutlinedButton.icon(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(s.tr(
                    'Ampliar el espacio del clóset estará disponible próximamente.',
                    'Expanding wardrobe space will be available soon.',
                  )),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
            icon: const Icon(Icons.add_box_outlined, size: 17),
            label: Text(
              s.tr('Comprar más espacio (Próximamente)', 'Buy more slots (Coming soon)'),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: GarabuTheme.textSecondary,
              backgroundColor: GarabuTheme.paperWhite,
              side: const BorderSide(color: GarabuTheme.warmSand, width: 1.2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              padding: const EdgeInsets.symmetric(vertical: 11),
            ),
          ),
        ],
      ),
    );
  }
}
