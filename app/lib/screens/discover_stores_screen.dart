import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/store.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../utils/deal_feed.dart';
import '../utils/user_errors.dart';
import '../widgets/async_error_view.dart';

class DiscoverStoresScreen extends ConsumerStatefulWidget {
  const DiscoverStoresScreen({super.key});

  @override
  ConsumerState<DiscoverStoresScreen> createState() => _DiscoverStoresScreenState();
}

class _DiscoverStoresScreenState extends ConsumerState<DiscoverStoresScreen> {
  bool _searching = true;
  bool _seeded = false;
  String? _seededForCountry;
  final Set<String> _selected = {};
  String? _category;
  Timer? _saveDebounce;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _searching = false);
    });
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    super.dispose();
  }

  void _toggle(String id, bool selected) {
    setState(() {
      if (selected) {
        _selected.add(id);
      } else {
        _selected.remove(id);
      }
    });
    _persistSelection();
  }

  void _persistSelection() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 250), () {
      ref.read(catalogProvider.notifier).saveMonitored(Set.of(_selected));
    });
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final country = ref.watch(countryProvider).valueOrNull;
    final countries = ref.watch(countriesProvider).valueOrNull ?? const <CountryOption>[];

    if (country != null && _seededForCountry != country) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _seeded = false;
          _seededForCountry = country;
          _selected.clear();
        });
      });
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Discover stores')),
      body: catalog.when(
        loading: () => const Center(child: CircularProgressIndicator(color: lookupLime)),
        error: (e, st) {
          logAppError('stores', e, st);
          return AsyncErrorView(
            error: e,
            title: "Couldn't load stores.",
            onRetry: () => ref.read(catalogProvider.notifier).refresh(),
          );
        },
        data: (stores) {
          if (_searching) {
            return const _Searching();
          }
          if (!_seeded) {
            _seeded = true;
            final monitored = stores.where((s) => s.monitored).map((s) => s.id);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() => _selected.addAll(monitored));
            });
          }
          final hasWorldwide = stores.any((s) => s.isGlobal);
          final hasLocal = stores.any((s) => !s.isGlobal);
          final categories = {
            'All',
            if (hasWorldwide && hasLocal) ...['Worldwide', 'In this country'],
            ...stores.map((s) => s.category),
          };
          final category = categories.contains(_category) ? _category! : 'All';
          final filtered = stores.where((s) {
            if (category == 'All') return true;
            if (category == 'Worldwide') return s.isGlobal;
            if (category == 'In this country') return !s.isGlobal;
            return s.category == category;
          }).toList()
            ..sort(compareStores);

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Country',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    DropdownMenu<String>(
                      key: ValueKey(country),
                      initialSelection: countries.any((c) => c.code == country) ? country : null,
                      expandedInsets: EdgeInsets.zero,
                      dropdownMenuEntries: [
                        for (final option in countries)
                          DropdownMenuEntry(value: option.code, label: option.name),
                      ],
                      onSelected: (code) {
                        if (code == null) return;
                        ref.read(countryProvider.notifier).setCountry(code);
                      },
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Detected from this computer’s time zone. Change it if Lookup has the wrong country.',
                      style: TextStyle(color: lookupMuted, fontSize: 13, height: 1.35),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Checked stores are the ones Lookup scans. Uncheck one and it drops off the deals list right away. Leave none checked to search all of them. eBay is listed first under Worldwide.',
                      style: TextStyle(color: lookupMuted.withValues(alpha: 0.95), height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final cat in categories)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(cat),
                          selected: category == cat,
                          onSelected: (_) => setState(() => _category = cat),
                          selectedColor: lookupLime.withValues(alpha: 0.16),
                          labelStyle: TextStyle(
                            color: category == cat ? lookupDeep : lookupInk,
                            fontWeight: FontWeight.w700,
                          ),
                          backgroundColor: lookupCard,
                          side: BorderSide(
                            color: category == cat ? lookupLime : lookupLine,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final store = filtered[index];
                    final checked = _selected.contains(store.id);
                    return Card(
                      key: ValueKey(store.id),
                      child: CheckboxListTile(
                        value: checked,
                        onChanged: (value) => _toggle(store.id, value == true),
                        activeColor: lookupLime,
                        checkColor: lookupOnLime,
                        title: Text(
                          store.name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          '${store.isGlobal ? 'Worldwide' : store.domain} · ${store.departments.join(', ')}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: lookupMuted, fontSize: 12),
                        ),
                        secondary: CircleAvatar(
                          backgroundColor: lookupLime,
                          child: Text(
                            store.initials,
                            style: const TextStyle(
                              color: lookupOnLime,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: catalog.hasValue
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: _saving
                      ? null
                      : () async {
                          setState(() => _saving = true);
                          _saveDebounce?.cancel();
                          try {
                            await ref.read(catalogProvider.notifier).saveMonitored(_selected);
                            await ref.read(watchersProvider.notifier).scanAll();
                            if (context.mounted) context.go('/deals');
                          } finally {
                            if (mounted) setState(() => _saving = false);
                          }
                        },
                  child: Text(
                    _saving
                        ? 'Updating…'
                        : _selected.isEmpty
                            ? 'Use all stores'
                            : 'Monitor ${_selected.length} store${_selected.length == 1 ? '' : 's'}',
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

class _Searching extends StatelessWidget {
  const _Searching();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 42,
            height: 42,
            child: CircularProgressIndicator(color: lookupLime, strokeWidth: 3),
          ),
          SizedBox(height: 18),
          Text(
            'Finding stores for your country…',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          SizedBox(height: 6),
          Text(
            'Worldwide marketplaces plus local retailers',
            style: TextStyle(color: lookupMuted),
          ),
        ],
      ),
    );
  }
}
