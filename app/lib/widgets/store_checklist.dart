import 'package:flutter/material.dart';

import '../models/store.dart';
import '../theme/app_theme.dart';
import '../utils/deal_feed.dart';

class StoreChecklist extends StatelessWidget {
  const StoreChecklist({
    super.key,
    required this.stores,
    required this.selected,
    required this.onChanged,
    this.liveStoreIds = const {},
    this.onSelectAll,
    this.onClear,
  });

  final List<Store> stores;
  final Set<String> selected;
  final Set<String> liveStoreIds;
  final void Function(String storeId, bool selected) onChanged;
  final VoidCallback? onSelectAll;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final sorted = [...stores]..sort(compareStores);
    final worldwide = sorted.where((s) => s.isGlobal).toList();
    final local = sorted.where((s) => !s.isGlobal).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            TextButton(
              onPressed: onSelectAll ??
                  () {
                    for (final store in stores) {
                      onChanged(store.id, true);
                    }
                  },
              child: const Text('Select all'),
            ),
            TextButton(
              onPressed: onClear ??
                  () {
                    for (final store in stores) {
                      onChanged(store.id, false);
                    }
                  },
              child: const Text('Clear (all stores)'),
            ),
          ],
        ),
        if (worldwide.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 8, 4, 4),
            child: Text('Worldwide', style: TextStyle(color: lookupMuted, fontWeight: FontWeight.w800)),
          ),
          for (final store in worldwide) _tile(store),
        ],
        if (local.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 12, 4, 4),
            child: Text('In this country', style: TextStyle(color: lookupMuted, fontWeight: FontWeight.w800)),
          ),
          for (final store in local) _tile(store),
        ],
      ],
    );
  }

  Widget _tile(Store store) {
    final checked = selected.contains(store.id);
    return Card(
      key: ValueKey(store.id),
      child: CheckboxListTile(
        value: checked,
        onChanged: (value) => onChanged(store.id, value == true),
        activeColor: lookupLime,
        checkColor: lookupOnLime,
        title: Text(store.name, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(
          '${store.domain}${storeStatusSuffix(store, liveStoreIds)}',
          style: const TextStyle(color: lookupMuted, fontSize: 12),
        ),
        secondary: CircleAvatar(
          backgroundColor: lookupLime,
          child: Text(
            store.initials,
            style: const TextStyle(color: lookupOnLime, fontWeight: FontWeight.w800, fontSize: 12),
          ),
        ),
      ),
    );
  }
}
