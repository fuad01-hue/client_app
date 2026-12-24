import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class SearchHistoryService {
  SearchHistoryService._();

  static const String _kHistoryKey = 'search_history_items_v1';
  static const int _kMaxItems = 20;

  static Future<List<Map<String, dynamic>>> getHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kHistoryKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> addHistory(Map<String, dynamic> kost) async {
    try {
      final list = await getHistory();
      final id = kost['id']?.toString() ?? '';
      final name = (kost['name'] ?? '').toString().trim().toLowerCase();

      list.removeWhere((item) {
        final itemId = item['id']?.toString() ?? '';
        final itemName = (item['name'] ?? '').toString().trim().toLowerCase();
        if (id.isNotEmpty && itemId.isNotEmpty) {
          return itemId == id;
        }
        return name.isNotEmpty && itemName == name;
      });

      list.insert(0, {
        'id': kost['id'],
        'name': kost['name'] ?? '',
        'location': kost['location'] ?? kost['city'] ?? 'Lhokseumawe',
        'city': kost['city'] ?? kost['location'] ?? 'Lhokseumawe',
        'address': kost['address'] ?? '',
        'price': kost['price'] ?? '',
        'price_per_month': kost['price_per_month'] ?? 0,
        'type': kost['type'] ?? '',
        'image': kost['image'] ?? '',
        'image_url': kost['image_url'] ?? '',
        'facilities': kost['facilities'] ?? '',
        'description': kost['description'] ?? '',
        'available_rooms': kost['available_rooms'] ?? '0',
        'total_rooms': kost['total_rooms'] ?? '0',
      });

      if (list.length > _kMaxItems) {
        list.removeRange(_kMaxItems, list.length);
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kHistoryKey, jsonEncode(list));
    } catch (_) {}
  }

  static Future<void> removeAt(int index) async {
    try {
      final list = await getHistory();
      if (index < 0 || index >= list.length) return;
      list.removeAt(index);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kHistoryKey, jsonEncode(list));
    } catch (_) {}
  }

  static Future<void> clearAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kHistoryKey);
    } catch (_) {}
  }
}
