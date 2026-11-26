/// Content index over decrypted packs (web: src/content.php + item_find/parse_unit_key in learning.php).
library;

typedef Json = Map<String, dynamic>;

class ItemRef {
  final Json item;
  final String book; // smile1
  final Json unit; // unit meta (id, title_ar, lessons meta)
  final Json lesson; // lesson meta
  final String lessonId; // smile1-u1-l1
  final String unitKey; // smile1-u1
  const ItemRef(this.item, this.book, this.unit, this.lesson, this.lessonId, this.unitKey);
  int get unitNo => int.parse((unit['id'] as String).substring(1));
}

class UnitRef {
  final Json book;
  final Json unit;
  final String key;
  final int no;
  const UnitRef(this.book, this.unit, this.key, this.no);
}

/// Books are loaded from book.json (meta, lessons without items) + units/uN.json (items).
/// Units whose file is encrypted and not yet unlocked have no items → their items are "not found",
/// which matches the web behaviour for locked units.
class ContentIndex {
  final Map<String, Json> books = {}; // bookId → book meta
  final Map<String, Map<String, List<Json>>> _items = {}; // unitKey → lessonId(l1) → items
  final Map<String, ItemRef?> _cache = {};

  static const bookIds = ['smile1', 'smile2', 'smile3'];

  void addBook(Json meta) {
    books[meta['id'] as String] = meta;
    _cache.clear();
  }

  /// [lessons] = {"l1": [items...], ...} from units/uN.json
  void addUnitItems(String bookId, String unitId, Map<String, dynamic> lessons) {
    _items['$bookId-$unitId'] = {for (final e in lessons.entries) e.key: (e.value as List).cast<Json>()};
    _cache.clear();
  }

  bool hasUnitItems(String unitKey) => _items.containsKey(unitKey);

  List<Json> lessonItems(String unitKey, String lessonId) => _items[unitKey]?[lessonId] ?? const [];

  UnitRef? parseUnitKey(String key) {
    final m = RegExp(r'^(smile[1-3])-(u\d{1,2})$').firstMatch(key);
    if (m == null) return null;
    final b = books[m.group(1)];
    if (b == null) return null;
    for (final u in (b['units'] as List).cast<Json>()) {
      if (u['id'] == m.group(2)) return UnitRef(b, u, key, int.parse(m.group(2)!.substring(1)));
    }
    return null;
  }

  /// smile1-u1-l2 → (unitRef, lessonMeta, next lesson id or null)
  ({UnitRef unit, Json lesson, String id, String? next})? parseLessonId(String id) {
    final m = RegExp(r'^(smile[1-3])-(u\d{1,2})-(l\d{1,2})$').firstMatch(id);
    if (m == null) return null;
    final u = parseUnitKey('${m.group(1)}-${m.group(2)}');
    if (u == null) return null;
    final lessons = (u.unit['lessons'] as List).cast<Json>();
    for (var i = 0; i < lessons.length; i++) {
      if (lessons[i]['id'] == m.group(3)) {
        final next = i + 1 < lessons.length ? '${u.key}-${lessons[i + 1]['id']}' : null;
        return (unit: u, lesson: lessons[i], id: id, next: next);
      }
    }
    return null;
  }

  /// s1u1l1-03 → ItemRef (null when unknown or the unit is still locked/encrypted).
  ItemRef? itemFind(String id) {
    if (_cache.containsKey(id)) return _cache[id];
    final m = RegExp(r'^s([1-3])(u\d{1,2})(l\d{1,2})-\d{2,4}$').firstMatch(id);
    ItemRef? found;
    if (m != null) {
      final bid = 'smile${m.group(1)}';
      final u = parseUnitKey('$bid-${m.group(2)}');
      if (u != null) {
        for (final it in lessonItems(u.key, m.group(3)!)) {
          if (it['id'] == id) {
            final lesson = (u.unit['lessons'] as List).cast<Json>().firstWhere((l) => l['id'] == m.group(3));
            found = ItemRef(it, bid, u.unit, lesson, '${u.key}-${m.group(3)}', u.key);
            break;
          }
        }
      }
    }
    return _cache[id] = found;
  }

  /// Lessons sorted by optional `order` then original position (unit_lessons_sorted).
  static List<Json> lessonsSorted(Json unit) {
    final ls = (unit['lessons'] as List).cast<Json>().toList();
    final pos = {for (var i = 0; i < ls.length; i++) ls[i]['id']: i};
    ls.sort((a, b) {
      final ka = (a['order'] as num?)?.toDouble() ?? pos[a['id']]! + 1000.0;
      final kb = (b['order'] as num?)?.toDouble() ?? pos[b['id']]! + 1000.0;
      final c = ka.compareTo(kb);
      return c != 0 ? c : pos[a['id']]!.compareTo(pos[b['id']]!);
    });
    return ls;
  }

  /// All graded items of a unit, optionally excluding types (challenge/exam exclude `match`).
  List<Json> unitGradedItems(String unitKey, {Set<String> exclude = const {}}) {
    final out = <Json>[];
    final u = parseUnitKey(unitKey);
    if (u == null) return out;
    for (final l in (u.unit['lessons'] as List).cast<Json>()) {
      for (final it in lessonItems(unitKey, l['id'] as String)) {
        if (!const {'flash', 'read', 'learn', 'dialogue'}.contains(it['t']) && !exclude.contains(it['t']) && it['id'] != null) {
          out.add({...it, '_lesson': l['id']});
        }
      }
    }
    return out;
  }

  List<Json> unitAllItems(String unitKey) {
    final u = parseUnitKey(unitKey);
    if (u == null) return const [];
    return [for (final l in (u.unit['lessons'] as List).cast<Json>()) ...lessonItems(unitKey, l['id'] as String)];
  }
}
