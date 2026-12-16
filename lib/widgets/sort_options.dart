import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'playora_ui.dart';

/// What a list can be ordered by. Each screen offers the subset that makes
/// sense for it (folders have [count], videos have [duration]).
enum SortField { name, date, size, count, duration }

extension SortFieldLabels on SortField {
  String get label => switch (this) {
    SortField.name => 'Name',
    SortField.date => 'Date',
    SortField.size => 'Size',
    SortField.count => 'Videos',
    SortField.duration => 'Duration',
  };

  /// Natural direction when the field is first picked: A→Z for names,
  /// biggest / newest / longest first for everything else.
  bool get defaultAscending => this == SortField.name;

  String directionLabel(bool ascending) => switch (this) {
    SortField.name => ascending ? 'A → Z' : 'Z → A',
    SortField.date => ascending ? 'Oldest first' : 'Newest first',
    SortField.size => ascending ? 'Smallest first' : 'Largest first',
    SortField.count => ascending ? 'Fewest first' : 'Most first',
    SortField.duration => ascending ? 'Shortest first' : 'Longest first',
  };
}

/// "Natural" name order: digit runs compare as numbers, so "2" < "11"
/// ("Ep 2" before "Ep 11"), letters compare case-insensitively.
int compareNatural(String a, String b) {
  final x = a.toLowerCase(), y = b.toLowerCase();
  var i = 0, j = 0;
  bool isDigit(int c) => c >= 0x30 && c <= 0x39;
  while (i < x.length && j < y.length) {
    final cx = x.codeUnitAt(i), cy = y.codeUnitAt(j);
    if (isDigit(cx) && isDigit(cy)) {
      final si = i, sj = j;
      while (i < x.length && isDigit(x.codeUnitAt(i))) {
        i++;
      }
      while (j < y.length && isDigit(y.codeUnitAt(j))) {
        j++;
      }
      // Compare numerically without overflow: strip leading zeros, then
      // a longer number is bigger, equal lengths compare digit by digit.
      final nx = x.substring(si, i).replaceFirst(RegExp(r'^0+(?=.)'), '');
      final ny = y.substring(sj, j).replaceFirst(RegExp(r'^0+(?=.)'), '');
      if (nx.length != ny.length) return nx.length - ny.length;
      final c = nx.compareTo(ny);
      if (c != 0) return c;
    } else {
      if (cx != cy) return cx - cy;
      i++;
      j++;
    }
  }
  final rest = (x.length - i) - (y.length - j);
  return rest != 0 ? rest : a.compareTo(b);
}

@immutable
class SortSpec {
  final SortField field;
  final bool ascending;

  const SortSpec(this.field, this.ascending);

  SortSpec copyWith({SortField? field, bool? ascending}) =>
      SortSpec(field ?? this.field, ascending ?? this.ascending);

  /// Applies the direction to an ascending comparison result.
  int apply(int ascendingResult) =>
      ascending ? ascendingResult : -ascendingResult;

  @override
  bool operator ==(Object other) =>
      other is SortSpec && other.field == field && other.ascending == ascending;

  @override
  int get hashCode => Object.hash(field, ascending);
}

/// Persisted list/grid + sort choice for one screen, stored under [prefix].
class ViewPrefs {
  final String prefix;
  const ViewPrefs(this.prefix);

  Future<({bool grid, SortSpec sort})> load(SortSpec fallback) async {
    final p = await SharedPreferences.getInstance();
    final name = p.getString('${prefix}_sort');
    final field = SortField.values.firstWhere(
      (f) => f.name == name,
      orElse: () => fallback.field,
    );
    return (
      grid: p.getBool('${prefix}_grid') ?? false,
      sort: SortSpec(
        field,
        p.getBool('${prefix}_sort_asc') ?? fallback.ascending,
      ),
    );
  }

  Future<void> saveGrid(bool grid) async =>
      (await SharedPreferences.getInstance()).setBool('${prefix}_grid', grid);

  Future<void> saveSort(SortSpec s) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('${prefix}_sort', s.field.name);
    await p.setBool('${prefix}_sort_asc', s.ascending);
  }
}

/// Bottom sheet to pick the sort field and direction. Changes apply live
/// through [onChanged]; the sheet stays open until dismissed.
Future<void> showSortSheet(
  BuildContext context, {
  required List<SortField> fields,
  required SortSpec current,
  required ValueChanged<SortSpec> onChanged,
}) {
  var spec = current;
  return showPlayoraSheet<void>(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        void update(SortSpec s) {
          setSheet(() => spec = s);
          onChanged(s);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sort by',
              style: Theme.of(
                ctx,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            PillChoices<SortField>(
              values: fields,
              selected: spec.field,
              label: (f) => f.label,
              onSelected: (f) {
                if (f == spec.field) return;
                update(SortSpec(f, f.defaultAscending));
              },
            ),
            const SectionLabel('Order'),
            SegmentedPills<bool>(
              values: const [true, false],
              selected: spec.ascending,
              label: spec.field.directionLabel,
              onSelected: (asc) => update(spec.copyWith(ascending: asc)),
            ),
          ],
        );
      },
    ),
  );
}

/// Header icon that opens [showSortSheet]; the arrow shows the direction.
class SortButton extends StatelessWidget {
  final List<SortField> fields;
  final SortSpec current;
  final ValueChanged<SortSpec> onChanged;

  const SortButton({
    super.key,
    required this.fields,
    required this.current,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip:
          'Sort: ${current.field.label}, '
          '${current.field.directionLabel(current.ascending)}',
      onPressed: () => showSortSheet(
        context,
        fields: fields,
        current: current,
        onChanged: onChanged,
      ),
      icon: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.sort_rounded),
          Icon(
            current.ascending
                ? Icons.arrow_upward_rounded
                : Icons.arrow_downward_rounded,
            size: 14,
          ),
        ],
      ),
    );
  }
}
