import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

IconData categoryIconFromKey(String key) {
  switch (key) {
    case 'home':
      return LucideIcons.house;
    case 'zap':
      return LucideIcons.zap;
    case 'wifi':
      return LucideIcons.wifi;
    case 'smartphone':
      return LucideIcons.smartphone;
    case 'car':
      return LucideIcons.car;
    case 'utensils':
      return LucideIcons.utensils;
    case 'fuel':
      return LucideIcons.fuel;
    case 'heart_pulse':
      return LucideIcons.heartPulse;
    case 'coffee':
      return LucideIcons.coffee;
    case 'shopping_bag':
      return LucideIcons.shoppingBag;
    case 'sparkles':
      return LucideIcons.sparkles;
    case 'briefcase':
      return LucideIcons.briefcase;
    case 'arrow_down_left':
      return LucideIcons.arrowDownLeft;
    case 'piggy_bank':
      return LucideIcons.piggyBank;
    case 'receipt':
    default:
      return LucideIcons.receipt;
  }
}
