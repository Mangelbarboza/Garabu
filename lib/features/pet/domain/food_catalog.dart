import 'package:flutter/material.dart';

class FruitInfo {
  final String key;
  final String name;
  final Color color;
  final int price;
  final double restoreAmount;
  final bool isDrink;
  final bool isSpecial;

  const FruitInfo({
    required this.key,
    required this.name,
    required this.color,
    this.price = 15,
    this.restoreAmount = 0.25,
    this.isDrink = false,
    this.isSpecial = false,
  });
}

/// Sección Principal: 6 frutas + agua (indispensables para los minijuegos).
const List<FruitInfo> kAvailableFruits = [
  FruitInfo(
    key: 'agua',
    name: 'Agua',
    color: Color(0xFF29B6F6),
    price: 12,
    restoreAmount: 0.32,
    isDrink: true,
  ),
  FruitInfo(
    key: 'banano',
    name: 'Banano',
    color: Color(0xFFFBC02D),
    price: 14,
    restoreAmount: 0.22,
  ),
  FruitInfo(
    key: 'manzana',
    name: 'Manzana',
    color: Color(0xFFE53935),
    price: 16,
    restoreAmount: 0.24,
  ),
  FruitInfo(
    key: 'pera',
    name: 'Pera',
    color: Color(0xFF7CB342),
    price: 18,
    restoreAmount: 0.25,
  ),
  FruitInfo(
    key: 'naranja',
    name: 'Naranja',
    color: Color(0xFFFB8C00),
    price: 20,
    restoreAmount: 0.26,
  ),
  FruitInfo(
    key: 'uva',
    name: 'Uva',
    color: Color(0xFF8E24AA),
    price: 24,
    restoreAmount: 0.28,
  ),
  FruitInfo(
    key: 'pina',
    name: 'Piña',
    color: Color(0xFFFDD835),
    price: 28,
    restoreAmount: 0.30,
  ),
];

/// Sección Especiales: 3 platos fuertes + 3 bebidas/gaseosas (NO se usan en juegos).
const List<FruitInfo> kSpecialFoodItems = [
  // Platos fuertes (3)
  FruitInfo(
    key: 'pizza',
    name: 'Pizza',
    color: Color(0xFFE65100),
    price: 50,
    restoreAmount: 0.55,
    isSpecial: true,
  ),
  FruitInfo(
    key: 'hamburguesa',
    name: 'Hamburguesa',
    color: Color(0xFF8D6E63),
    price: 58,
    restoreAmount: 0.62,
    isSpecial: true,
  ),
  FruitInfo(
    key: 'ramen',
    name: 'Ramen',
    color: Color(0xFFD84315),
    price: 65,
    restoreAmount: 0.70,
    isSpecial: true,
  ),
  // Bebidas / Gaseosas (3)
  FruitInfo(
    key: 'gaseosa',
    name: 'Gaseosa',
    color: Color(0xFFD32F2F),
    price: 42,
    restoreAmount: 0.50,
    isDrink: true,
    isSpecial: true,
  ),
  FruitInfo(
    key: 'jugo',
    name: 'Jugo Natural',
    color: Color(0xFFFFA000),
    price: 48,
    restoreAmount: 0.58,
    isDrink: true,
    isSpecial: true,
  ),
  FruitInfo(
    key: 'malteada',
    name: 'Malteada',
    color: Color(0xFFEC407A),
    price: 56,
    restoreAmount: 0.65,
    isDrink: true,
    isSpecial: true,
  ),
];

/// Catálogo unificado de alimentos (Principales + Especiales) para Alacena y alimentación.
const List<FruitInfo> kAllFoodItems = [
  ...kAvailableFruits,
  ...kSpecialFoodItems,
];

FruitInfo? findFoodInfoByKey(String key) {
  for (final item in kAllFoodItems) {
    if (item.key == key) return item;
  }
  return null;
}
