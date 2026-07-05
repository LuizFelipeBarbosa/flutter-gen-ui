import 'dart:async';

import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// Opens a city search as a modal sheet over the shell.
///
/// Lets the user search any city (via [geocodingClient]) or fall back to
/// their current [location], reverse-geocoded through
/// [reverseGeocodingClient], to anchor Explore mode.
Future<void> showCitySearchSheet(
  BuildContext context, {
  required SelectedCityController cityController,
  required OpenMeteoGeocodingClient geocodingClient,
  ReverseGeocodingClient? reverseGeocodingClient,
  ValueListenable<LocationSnapshot>? location,
}) {
  final width = MediaQuery.sizeOf(context).width;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    constraints: width > 600 ? const BoxConstraints(maxWidth: 560) : null,
    builder: (sheetContext) {
      return PointerInterceptor(
        intercepting: kIsWeb,
        child: CitySearchSheet(
          cityController: cityController,
          geocodingClient: geocodingClient,
          reverseGeocodingClient: reverseGeocodingClient,
          location: location,
        ),
      );
    },
  );
}

/// The city search sheet: a debounced search field, an always-visible "use
/// my location" row, and results that set [cityController] on tap.
class CitySearchSheet extends StatefulWidget {
  /// Creates a [CitySearchSheet].
  const CitySearchSheet({
    required this.cityController,
    required this.geocodingClient,
    this.reverseGeocodingClient,
    this.location,
    super.key,
  });

  /// The city currently selected for Explore mode.
  final SelectedCityController cityController;

  /// Searches cities as the user types.
  final OpenMeteoGeocodingClient geocodingClient;

  /// Resolves a city from the user's coordinates for "use my location".
  final ReverseGeocodingClient? reverseGeocodingClient;

  /// The user's current location snapshot, if being tracked.
  final ValueListenable<LocationSnapshot>? location;

  @override
  State<CitySearchSheet> createState() => _CitySearchSheetState();
}

class _CitySearchSheetState extends State<CitySearchSheet> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  bool _isSearching = false;
  bool _hasError = false;
  bool _useLocationLoading = false;
  List<GeocodedCity> _results = const [];

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged() {
    setState(() {});
    _debounce?.cancel();

    final query = _searchController.text;
    if (query.trim().isEmpty) {
      setState(() {
        _results = const [];
        _isSearching = false;
        _hasError = false;
      });
      return;
    }

    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _search(query),
    );
  }

  Future<void> _search(String query) async {
    final trimmed = query.trim();
    setState(() {
      _isSearching = true;
      _hasError = false;
    });

    try {
      final results = await widget.geocodingClient.searchCities(trimmed);
      if (!mounted || _searchController.text.trim() != trimmed) return;
      setState(() {
        _results = results;
        _isSearching = false;
      });
    } on GeocodingException {
      if (!mounted || _searchController.text.trim() != trimmed) return;
      setState(() {
        _results = const [];
        _isSearching = false;
        _hasError = true;
      });
    }
  }

  void _selectCity(GeocodedCity city) {
    widget.cityController.value = SelectedCity(
      name: city.name,
      admin1: city.admin1,
      country: city.country,
      countryCode: city.countryCode,
      latitude: city.latitude,
      longitude: city.longitude,
      timezone: city.timezone,
    );
    Navigator.of(context).pop();
  }

  Future<void> _useMyLocation() async {
    final fix = widget.location?.value.fix;
    if (fix == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Location unavailable — search for a city instead.',
            ),
          ),
        );
      return;
    }

    setState(() => _useLocationLoading = true);
    final place = await widget.reverseGeocodingClient?.lookup(
      latitude: fix.coordinate.latitude,
      longitude: fix.coordinate.longitude,
    );
    if (!mounted) return;
    setState(() => _useLocationLoading = false);

    widget.cityController.value = SelectedCity(
      name: place?.bestCityLabel ?? 'Your area',
      isApproximate: place?.bestCityLabel == null,
      latitude: fix.coordinate.latitude,
      longitude: fix.coordinate.longitude,
      countryCode: place?.countryCode,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return DecoratedBox(
          decoration: const BoxDecoration(
            color: BayHopColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            boxShadow: [
              BoxShadow(
                color: Color(0x2414181C),
                blurRadius: 24,
                offset: Offset(0, -8),
              ),
            ],
          ),
          child: ScaffoldMessenger(
            child: Scaffold(
              key: const ValueKey('city-search-sheet'),
              backgroundColor: Colors.transparent,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(cityController: widget.cityController),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: TextField(
                      controller: _searchController,
                      autofocus: true,
                      decoration: const InputDecoration(
                        hintText: 'Search any city…',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                  ),
                  _UseMyLocationTile(
                    loading: _useLocationLoading,
                    onTap: _useMyLocation,
                  ),
                  const Divider(height: 1),
                  Expanded(child: _buildResults(scrollController)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildResults(ScrollController scrollController) {
    if (_hasError) {
      return const _CenteredMessage(
        message: 'City search is unavailable right now.',
      );
    }
    if (_isSearching) {
      return const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    final query = _searchController.text.trim();
    if (query.isEmpty) {
      return const _CenteredMessage(
        message: 'Search for a city to start exploring.',
      );
    }
    if (_results.isEmpty) {
      return _CenteredMessage(message: 'No cities found for "$query"');
    }

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
      itemCount: _results.length,
      itemBuilder: (context, index) {
        final city = _results[index];
        final subtitle = _subtitleFor(city);
        return ListTile(
          leading: const Icon(Icons.location_city),
          title: Text(
            city.name,
            style: BayHopText.body(weight: FontWeight.w600),
          ),
          subtitle: subtitle == null ? null : Text(subtitle),
          onTap: () => _selectCity(city),
        );
      },
    );
  }

  String? _subtitleFor(GeocodedCity city) {
    final parts = [
      if (city.admin1 != null) city.admin1!,
      if (city.country != null) city.country!,
    ];
    return parts.isEmpty ? null : parts.join(', ');
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.cityController});

  final SelectedCityController cityController;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 5,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF14181C).withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Row(
            children: [
              Text('Explore a city', style: BayHopText.display(size: 18)),
              const Spacer(),
            ],
          ),
          ValueListenableBuilder<SelectedCity?>(
            valueListenable: cityController,
            builder: (context, selectedCity, _) {
              if (selectedCity == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(
                    label: Text('Exploring ${selectedCity.displayLabel}'),
                    onDeleted: () => cityController.value = null,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _UseMyLocationTile extends StatelessWidget {
  const _UseMyLocationTile({required this.loading, required this.onTap});

  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.near_me),
      title: const Text('Use my location'),
      trailing: loading
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      onTap: loading ? null : onTap,
    );
  }
}

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: BayHopText.body(color: BayHopColors.muted),
        ),
      ),
    );
  }
}
