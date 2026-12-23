import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/store.dart';
import '../models/watcher.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../utils/user_errors.dart';
import '../widgets/store_checklist.dart';

class WatcherEditorScreen extends ConsumerStatefulWidget {
  const WatcherEditorScreen({super.key, this.watcherId});

  final String? watcherId;

  @override
  ConsumerState<WatcherEditorScreen> createState() => _WatcherEditorScreenState();
}

class _WatcherEditorScreenState extends ConsumerState<WatcherEditorScreen> {
  final _query = TextEditingController();
  final _maxPrice = TextEditingController();
  final _minPrice = TextEditingController();
  final _exclude = TextEditingController();
  double _minOff = 15;
  bool _matchEither = false;
  final Set<String> _stores = {};
  String _matchMode = 'fullSentence';
  bool _active = true;
  bool _loaded = false;
  bool _saving = false;
  bool _discountBusy = false;
  bool _activeBusy = false;

  @override
  void dispose() {
    _query.dispose();
    _maxPrice.dispose();
    _minPrice.dispose();
    _exclude.dispose();
    super.dispose();
  }

  void _hydrate() {
    if (_loaded) return;
    final id = widget.watcherId;
    if (id == null) {
      if (ref.read(catalogProvider).valueOrNull == null) return;
      _loaded = true;
      return;
    }
    final watcher = ref.read(watcherByIdProvider(id));
    if (watcher == null) return;
    _query.text = watcher.query;
    _matchMode = watcher.isFullSentence ? 'fullSentence' : 'anyKeyword';
    if (watcher.maxPrice != null) {
      _maxPrice.text = plainPrice(watcher.maxPrice!);
    }
    if (watcher.minPrice != null) {
      _minPrice.text = plainPrice(watcher.minPrice!);
    }
    _exclude.text = watcher.excludeWords.join(', ');
    _minOff = watcher.minDiscountPercent;
    _matchEither = watcher.matchEither;
    _active = watcher.active;
    _stores
      ..clear()
      ..addAll(watcher.storeIds);
    _loaded = true;
  }

  double? _price(TextEditingController field) {
    final price = double.tryParse(field.text.trim());
    return price == null || price <= 0 ? null : price;
  }

  bool get _pricesConflict {
    final min = _price(_minPrice);
    final max = _price(_maxPrice);
    return min != null && max != null && min > max;
  }

  Future<void> _save() async {
    final query = _query.text.trim();
    if (query.isEmpty || _saving || _pricesConflict) return;
    setState(() => _saving = true);
    final max = double.tryParse(_maxPrice.text.trim());
    final draft = WatcherDraft(
      query: query,
      matchMode: _matchMode,
      maxPrice: max,
      minDiscountPercent: _minOff,
      matchEither: _matchEither,
      minPrice: _price(_minPrice),
      excludeWords: [
        for (final word in _exclude.text.split(','))
          if (word.trim().isNotEmpty) word.trim(),
      ],
      storeIds: _stores.toList(),
      active: _active,
    );
    try {
      final editing = widget.watcherId != null;
      final before = ref.read(alertsProvider).valueOrNull ?? const [];
      if (editing) {
        await ref.read(watchersProvider.notifier).save(widget.watcherId!, draft);
        if (!_active) {
          if (mounted) context.go('/watchers');
          return;
        }
        await ref.read(watchersProvider.notifier).scan(widget.watcherId!);
      } else {
        final created = await ref.read(watchersProvider.notifier).create(draft);
        await ref.read(watchersProvider.notifier).scan(created.id);
      }
      if (!mounted) return;
      await announceBestDeals(ref, before);
      if (mounted) context.go('/deals');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            userErrorMessage(e, fallback: "Couldn't save and scan. Try again in a moment."),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Saved as soon as it is switched, so leaving with Back keeps the change.
  Future<void> _commitActive(bool active) async {
    final id = widget.watcherId;
    if (id == null || _saving || _activeBusy) return;
    setState(() {
      _active = active;
      _activeBusy = true;
    });
    final watchers = ref.read(watchersProvider.notifier);
    var saved = false;
    try {
      await watchers.setActive(id, active);
      saved = true;
      if (mounted) setState(() => _activeBusy = false);
      if (active) await watchers.scan(id);
    } catch (e) {
      if (!mounted) return;
      if (!saved) setState(() => _active = !active);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            userErrorMessage(
              e,
              fallback: saved
                  ? "Scan couldn't finish. Try again in a moment."
                  : "Couldn't update the watcher. Try again in a moment.",
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _activeBusy = false);
    }
  }

  Future<void> _commitMinOff(double value) async {
    final id = widget.watcherId;
    if (id == null || _saving || _discountBusy) return;
    final watcher = ref.read(watcherByIdProvider(id));
    if (watcher != null && value.round() == watcher.minDiscountPercent.round()) {
      return;
    }
    setState(() {
      _minOff = value;
      _discountBusy = true;
    });
    try {
      await ref.read(watchersProvider.notifier).setMinDiscount(id, value);
      if (!mounted || watcher?.active == false) return;
      final before = ref.read(alertsProvider).valueOrNull ?? const [];
      await ref.read(watchersProvider.notifier).scan(id);
      if (!mounted) return;
      await announceBestDeals(ref, before);
    } finally {
      if (mounted) setState(() => _discountBusy = false);
    }
  }

  String get _criteriaHint {
    final max = double.tryParse(_maxPrice.text.trim());
    final off = '${_minOff.round()}% off';
    if (max == null) {
      return _minOff > 0
          ? 'No max price set, so deals only need at least $off.'
          : 'No max price or discount set, so every listing counts.';
    }
    final price = '${priceText(max)} or less';
    if (_minOff <= 0) return 'No minimum discount set, so deals only need to be $price.';
    return _matchEither
        ? 'Deals that are $price, or at least $off at any price.'
        : 'Only deals that are $price and at least $off.';
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(catalogProvider);
    ref.watch(watchersProvider);
    _hydrate();
    final stores = ref.watch(catalogProvider).valueOrNull ?? const <Store>[];
    final editing = widget.watcherId != null;
    if (editing && !_loaded) {
      return Scaffold(
        appBar: AppBar(title: const Text('Edit watcher')),
        body: const Center(child: CircularProgressIndicator(color: lookupLime)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Edit watcher' : 'New watcher'),
        actions: [
          if (editing)
            IconButton(
              tooltip: 'Delete',
              onPressed: () async {
                await ref.read(watchersProvider.notifier).remove(widget.watcherId!);
                if (context.mounted) context.go('/');
              },
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
        children: [
          if (editing) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: const Text(
                'Inactive watchers are not scanned and only appear in the Watchers tab.',
                style: TextStyle(color: lookupMuted, fontSize: 13),
              ),
              value: _active,
              activeTrackColor: lookupLime,
              activeThumbColor: lookupOnLime,
              onChanged: _saving || _activeBusy ? null : _commitActive,
            ),
            const SizedBox(height: 12),
          ],
          const Text('What are you hunting?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          const SizedBox(height: 8),
          TextField(
            controller: _query,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              hintText: _matchMode == 'fullSentence'
                  ? 'Apple AirPods 4 with ANC'
                  : 'AirPods, 4K TV, stand mixer…',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MatchModeButton(
                  label: 'Any keyword',
                  selected: _matchMode == 'anyKeyword',
                  onTap: () => setState(() => _matchMode = 'anyKeyword'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MatchModeButton(
                  label: 'Full sentence',
                  selected: _matchMode == 'fullSentence',
                  onTap: () => setState(() => _matchMode = 'fullSentence'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _matchMode == 'fullSentence'
                ? 'Only listings whose title includes this whole phrase.'
                : 'Listings that mention any of these words. Broader, more unrelated hits.',
            style: const TextStyle(color: lookupMuted, fontSize: 13, height: 1.35),
          ),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _PriceField(
                  label: 'Min price (optional)',
                  hint: 'No minimum',
                  controller: _minPrice,
                  error: _pricesConflict ? 'Higher than the max price' : null,
                  onChanged: () => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PriceField(
                  label: 'Max price (optional)',
                  hint: 'No cap',
                  controller: _maxPrice,
                  onChanged: () => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'The min price always applies. Use it to leave out cheap parts and accessories.',
            style: TextStyle(color: lookupMuted, fontSize: 13, height: 1.35),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MatchModeButton(
                  label: 'Price and discount',
                  selected: !_matchEither,
                  onTap: () => setState(() => _matchEither = false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MatchModeButton(
                  label: 'Price or discount',
                  selected: _matchEither,
                  onTap: () => setState(() => _matchEither = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _criteriaHint,
            style: const TextStyle(color: lookupMuted, fontSize: 13, height: 1.35),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Text(
                'Minimum discount  ${_minOff.round()}%',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              if (_discountBusy) ...[
                const SizedBox(width: 8),
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: lookupLime),
                ),
              ],
            ],
          ),
          Slider(
            value: _minOff.clamp(0, 70),
            min: 0,
            max: 70,
            divisions: 14,
            label: '${_minOff.round()}%',
            activeColor: lookupLime,
            onChanged: (_saving || _discountBusy) ? null : (v) => setState(() => _minOff = v),
            onChangeEnd: widget.watcherId == null || _saving || _discountBusy
                ? null
                : _commitMinOff,
          ),
          const SizedBox(height: 8),
          const Text('Exclude words (optional)', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          TextField(
            controller: _exclude,
            decoration: const InputDecoration(hintText: 'manual, part, knob'),
          ),
          const SizedBox(height: 8),
          const Text(
            'Skips titles with any of these. Separate with commas; "part" also skips "parts".',
            style: TextStyle(color: lookupMuted, fontSize: 13, height: 1.35),
          ),
          const SizedBox(height: 22),
          Text(
            _stores.isEmpty
                ? 'Stores (none selected = all)'
                : 'Stores (${_stores.length} selected)',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          const SizedBox(height: 6),
          const Text(
            'Check the shops this watcher should use. You can change this anytime. Clear the list to search every store for your country.',
            style: TextStyle(color: lookupMuted, fontSize: 13),
          ),
          const SizedBox(height: 8),
          if (stores.isEmpty)
            const Text('Loading stores…', style: TextStyle(color: lookupMuted))
          else
            StoreChecklist(
              stores: stores,
              selected: _stores,
              onChanged: (id, selected) {
                setState(() {
                  if (selected) {
                    _stores.add(id);
                  } else {
                    _stores.remove(id);
                  }
                });
              },
              onSelectAll: () {
                setState(() => _stores.addAll(stores.map((s) => s.id)));
              },
              onClear: () {
                setState(() => _stores.clear());
              },
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _saving || _activeBusy || _pricesConflict ? null : _save,
            child: Text(
              _saving
                  ? 'Saving…'
                  : _active
                      ? 'Save and scan'
                      : 'Save',
            ),
          ),
        ),
      ),
    );
  }
}

class _PriceField extends StatelessWidget {
  const _PriceField({
    required this.label,
    required this.hint,
    required this.controller,
    required this.onChanged,
    this.error,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final VoidCallback onChanged;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => onChanged(),
          decoration: InputDecoration(prefixText: '\$ ', hintText: hint, errorText: error),
        ),
      ],
    );
  }
}

class _MatchModeButton extends StatelessWidget {
  const _MatchModeButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? lookupLime : lookupSurface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? lookupLime : lookupLine),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? lookupOnLime : lookupInk,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}
