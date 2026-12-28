import 'dart:convert';

/// A recoverable legacy row. Ownership and the original invoice ID are
/// required so an import cannot silently assign another shop's sale.
class LegacySaleImport {
  const LegacySaleImport(this.id, this.createdAt, this.payload);
  final String id;
  final DateTime createdAt;
  final Map<String, dynamic> payload;

  static List<LegacySaleImport> parse(Object? value, String shopId) {
    Object? decode(Object? input) {
      if (input is! String) return input;
      try {
        return jsonDecode(input);
      } on FormatException {
        return null;
      }
    }

    final decoded = decode(value);
    final entries = decoded is List ? decoded : [decoded];
    final result = <LegacySaleImport>[];
    for (final entry in entries) {
      final raw = decode(entry);
      if (raw is! Map) continue;
      final row = Map<String, dynamic>.from(raw);
      final owner = row['shopId'] ?? row['shop_id'] ?? row['uid'];
      final id = row['id'];
      final created = row['createdAt'] ?? row['created_at'];
      final date = created is String ? DateTime.tryParse(created) : null;
      final nested = decode(row['payload']);
      final payload = nested is Map
          ? Map<String, dynamic>.from(nested)
          : Map<String, dynamic>.from(row);
      if (owner != shopId || id is! String || id.isEmpty ||
          id.contains('/') || date == null || payload['items'] is! List ||
          (payload['items'] as List).isEmpty) {
        continue;
      }
      result.add(LegacySaleImport(id, date.toUtc(), payload));
    }
    return result;
  }
}
