/// Activity variants augment stable curriculum item IDs with presentation and answer rules.
Map<String, dynamic> studioItem(Map<String, dynamic> catalog, Map<String, dynamic> item) {
  if (catalog['schema'] != 1) return item;
  final entry = (catalog['items'] as Map)[item['id']];
  if (entry is! Map<String, dynamic> || entry['from'] != item['t']) return item;
  return {
    ...item,
    for (final field in entry.entries)
      if (field.key != 'from') field.key: field.value
  };
}

List<Map<String, dynamic>> studioSequence(Map<String, dynamic> catalog, String lesson, List<Map<String, dynamic>> items) {
  final sequences = catalog['sequences'];
  final ids = catalog['schema'] == 1 && sequences is Map ? sequences[lesson] : null;
  if (ids is! List || ids.length != items.length || ids.toSet().length != items.length) return [...items];
  final index = {for (final item in items) item['id']: item};
  return ids.every(index.containsKey) ? [for (final id in ids) index[id]!] : [...items];
}

bool studioReady(Map<String, dynamic> item, Object? response) {
  if (response is! List) return false;
  if (item['t'] == 'sort') {
    return response.length == (item['o'] as List).length && response.every((value) => value is int);
  }
  return response.length == (item['a'] as String).runes.length;
}

bool studioChecks(Map<String, dynamic> item, Object? response) {
  if (!studioReady(item, response)) return false;
  final answer = response as List;
  if (item['t'] == 'sort') {
    final groups = item['a'] as List;
    return Iterable<int>.generate(groups.length).every((i) => answer[i] == groups[i]);
  }
  final bank = item['w'] as List;
  return answer.every((index) => index is int && index >= 0 && index < bank.length) &&
      answer.toSet().length == answer.length &&
      answer.map((index) => bank[index as int]).join() == item['a'];
}

String studioCorrect(Map<String, dynamic> item) {
  if (item['t'] == 'sort') {
    final options = item['o'] as List;
    final groups = item['groups'] as List;
    final answers = item['a'] as List;
    return [for (var i = 0; i < options.length; i++) '${options[i]} ← ${groups[answers[i] as int]}'].join(' · ');
  }
  final answer = item['a'] as String;
  return (item['pattern'] as String?)?.replaceFirst('_', answer) ?? answer;
}
