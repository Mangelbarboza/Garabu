import 'package:flutter/material.dart';

enum FoodCategory {
  main,
  fastFood,
  drinks,
  potions,
}

class FruitInfo {
  final String key;
  final String name;
  final String nameEn;
  final Color color;
  final int price;
  final double restoreAmount;
  final bool isDrink;
  final bool isSpecial;
  final bool isEnergyPotion;
  final bool requiresDrawing;
  final FoodCategory category;

  const FruitInfo({
    required this.key,
    required this.name,
    String? nameEn,
    required this.color,
    this.price = 15,
    this.restoreAmount = 0.25,
    this.isDrink = false,
    this.isSpecial = false,
    this.isEnergyPotion = false,
    this.requiresDrawing = true,
    this.category = FoodCategory.main,
  }) : nameEn = nameEn ?? name;

  String localizedName({required bool isEn}) => isEn ? nameEn : name;
}

/// Sección Principal: 6 frutas + agua (indispensables para los minijuegos).
const List<FruitInfo> kAvailableFruits = [
  FruitInfo(
    key: 'agua',
    name: 'Agua',
    nameEn: 'Water',
    color: Color(0xFF29B6F6),
    price: 12,
    restoreAmount: 0.32,
    isDrink: true,
    category: FoodCategory.main,
  ),
  FruitInfo(
    key: 'banano',
    name: 'Banano',
    nameEn: 'Banana',
    color: Color(0xFFFBC02D),
    price: 14,
    restoreAmount: 0.22,
    category: FoodCategory.main,
  ),
  FruitInfo(
    key: 'manzana',
    name: 'Manzana',
    nameEn: 'Apple',
    color: Color(0xFFE53935),
    price: 16,
    restoreAmount: 0.24,
    category: FoodCategory.main,
  ),
  FruitInfo(
    key: 'pera',
    name: 'Pera',
    nameEn: 'Pear',
    color: Color(0xFF7CB342),
    price: 18,
    restoreAmount: 0.25,
    category: FoodCategory.main,
  ),
  FruitInfo(
    key: 'naranja',
    name: 'Naranja',
    nameEn: 'Orange',
    color: Color(0xFFFB8C00),
    price: 20,
    restoreAmount: 0.26,
    category: FoodCategory.main,
  ),
  FruitInfo(
    key: 'uva',
    name: 'Uva',
    nameEn: 'Grape',
    color: Color(0xFF8E24AA),
    price: 24,
    restoreAmount: 0.28,
    category: FoodCategory.main,
  ),
  FruitInfo(
    key: 'pina',
    name: 'Piña',
    nameEn: 'Pineapple',
    color: Color(0xFFFDD835),
    price: 28,
    restoreAmount: 0.30,
    category: FoodCategory.main,
  ),
];

/// Sección Comida rápida (platos fuertes, solo alacena).
const List<FruitInfo> kFastFoodItems = [
  FruitInfo(
    key: 'pizza',
    name: 'Pizza',
    nameEn: 'Pizza',
    color: Color(0xFFE65100),
    price: 50,
    restoreAmount: 0.55,
    isSpecial: true,
    category: FoodCategory.fastFood,
  ),
  FruitInfo(
    key: 'hamburguesa',
    name: 'Hamburguesa',
    nameEn: 'Burger',
    color: Color(0xFF8D6E63),
    price: 58,
    restoreAmount: 0.62,
    isSpecial: true,
    category: FoodCategory.fastFood,
  ),
  FruitInfo(
    key: 'ramen',
    name: 'Ramen',
    nameEn: 'Ramen',
    color: Color(0xFFD84315),
    price: 65,
    restoreAmount: 0.70,
    isSpecial: true,
    category: FoodCategory.fastFood,
  ),
];

/// Sección Bebidas / Gaseosas (solo alacena).
const List<FruitInfo> kDrinkItems = [
  FruitInfo(
    key: 'gaseosa',
    name: 'Gaseosa',
    nameEn: 'Soda',
    color: Color(0xFFD32F2F),
    price: 42,
    restoreAmount: 0.50,
    isDrink: true,
    isSpecial: true,
    category: FoodCategory.drinks,
  ),
  FruitInfo(
    key: 'jugo',
    name: 'Jugo Natural',
    nameEn: 'Fresh Juice',
    color: Color(0xFFFFA000),
    price: 48,
    restoreAmount: 0.58,
    isDrink: true,
    isSpecial: true,
    category: FoodCategory.drinks,
  ),
  FruitInfo(
    key: 'malteada',
    name: 'Malteada',
    nameEn: 'Milkshake',
    color: Color(0xFFEC407A),
    price: 56,
    restoreAmount: 0.65,
    isDrink: true,
    isSpecial: true,
    category: FoodCategory.drinks,
  ),
];

/// Sección Pociones (por ahora: Bebida Energética que restaura el 100% del sueño/energía).
const List<FruitInfo> kPotionItems = [
  FruitInfo(
    key: 'pocion_energia',
    name: 'Bebida Energética',
    nameEn: 'Energy Drink',
    color: Color(0xFF1565C0),
    price: 180,
    restoreAmount: 1.0,
    isDrink: true,
    isSpecial: true,
    isEnergyPotion: true,
    requiresDrawing: false,
    category: FoodCategory.potions,
  ),
];

/// Sección Especiales combinada (compatibilidad).
const List<FruitInfo> kSpecialFoodItems = [
  ...kFastFoodItems,
  ...kDrinkItems,
];

/// Catálogo unificado de alimentos (Principales + Comida rápida + Bebidas + Pociones).
const List<FruitInfo> kAllFoodItems = [
  ...kAvailableFruits,
  ...kFastFoodItems,
  ...kDrinkItems,
  ...kPotionItems,
];

List<FruitInfo> foodItemsForCategory(FoodCategory category) {
  switch (category) {
    case FoodCategory.main:
      return kAvailableFruits;
    case FoodCategory.fastFood:
      return kFastFoodItems;
    case FoodCategory.drinks:
      return kDrinkItems;
    case FoodCategory.potions:
      return kPotionItems;
  }
}

FruitInfo? findFoodInfoByKey(String key) {
  for (final item in kAllFoodItems) {
    if (item.key == key) return item;
  }
  return null;
}

/// Lata de bebida energética estilo boceto (azul/plata/rayo rojo-dorado con alitas).
class EnergyPotionDoodleWidget extends StatelessWidget {
  final double size;

  const EnergyPotionDoodleWidget({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _EnergyCanPainter()),
    );
  }
}

class _EnergyCanPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final ink = Paint()
      ..color = const Color(0xFF3E2723)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.055).clamp(1.2, 2.4)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Alitas diminutas estilo bebida energética
    final wingPaint = Paint()..color = const Color(0xFFFFF8E1);
    final leftWing = Path()
      ..moveTo(w * 0.28, h * 0.44)
      ..quadraticBezierTo(w * 0.06, h * 0.30, w * 0.12, h * 0.50)
      ..quadraticBezierTo(w * 0.14, h * 0.58, w * 0.28, h * 0.55)
      ..close();
    final rightWing = Path()
      ..moveTo(w * 0.72, h * 0.44)
      ..quadraticBezierTo(w * 0.94, h * 0.30, w * 0.88, h * 0.50)
      ..quadraticBezierTo(w * 0.86, h * 0.58, w * 0.72, h * 0.55)
      ..close();
    canvas.drawPath(leftWing, wingPaint);
    canvas.drawPath(leftWing, ink);
    canvas.drawPath(rightWing, wingPaint);
    canvas.drawPath(rightWing, ink);

    // Cuerpo de la lata (cuadrícula azul / plata característica)
    final canRect = RRect.fromRectAndRadius(
      Rect.fromLTRB(w * 0.28, h * 0.16, w * 0.72, h * 0.88),
      Radius.circular(w * 0.09),
    );
    canvas.save();
    canvas.clipRRect(canRect);
    canvas.drawRect(Rect.fromLTRB(w * 0.28, h * 0.16, w * 0.50, h * 0.54),
        Paint()..color = const Color(0xFF1565C0));
    canvas.drawRect(Rect.fromLTRB(w * 0.50, h * 0.16, w * 0.72, h * 0.54),
        Paint()..color = const Color(0xFFE3EEF8));
    canvas.drawRect(Rect.fromLTRB(w * 0.28, h * 0.54, w * 0.50, h * 0.88),
        Paint()..color = const Color(0xFFE3EEF8));
    canvas.drawRect(Rect.fromLTRB(w * 0.50, h * 0.54, w * 0.72, h * 0.88),
        Paint()..color = const Color(0xFF1565C0));
    // Tapa metálica superior e inferior
    canvas.drawRect(Rect.fromLTRB(w * 0.28, h * 0.16, w * 0.72, h * 0.24),
        Paint()..color = const Color(0xFFCFD8DC));
    canvas.drawRect(Rect.fromLTRB(w * 0.28, h * 0.82, w * 0.72, h * 0.88),
        Paint()..color = const Color(0xFFB0BEC5));
    canvas.restore();

    canvas.drawRRect(canRect, ink);
    // Anillo / pestaña superior
    canvas.drawLine(Offset(w * 0.30, h * 0.24), Offset(w * 0.70, h * 0.24), ink);
    canvas.drawArc(
      Rect.fromCenter(center: Offset(w * 0.50, h * 0.15), width: w * 0.18, height: h * 0.08),
      3.14,
      3.14,
      false,
      ink,
    );

    // Rayo central rojo y amarillo
    final bolt = Path()
      ..moveTo(w * 0.54, h * 0.32)
      ..lineTo(w * 0.40, h * 0.54)
      ..lineTo(w * 0.50, h * 0.54)
      ..lineTo(w * 0.45, h * 0.74)
      ..lineTo(w * 0.61, h * 0.49)
      ..lineTo(w * 0.51, h * 0.49)
      ..close();
    canvas.drawPath(bolt, Paint()..color = const Color(0xFFFFD54F));
    canvas.drawPath(
      bolt,
      Paint()
        ..color = const Color(0xFFD32F2F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (w * 0.04).clamp(1.0, 1.8)
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
