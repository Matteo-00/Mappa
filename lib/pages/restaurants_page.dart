import '../widgets/error_snack.dart';
import 'package:flutter/material.dart';
import '../widgets/place_list_view.dart';
import 'map_page.dart' show MapKind;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import '../services/offline_mode_service.dart';
import '../models/restaurant_model.dart';
import '../theme/app_colors.dart';
import '../services/user_location_service.dart';
import '../services/content_service.dart';
import '../services/auth_service.dart';
import '../services/language_service.dart';
import '../l10n/app_localizations.dart';
import 'admin/admin_widgets.dart';
import 'admin/add_place_page.dart';
import 'restaurant_detail_page.dart';
import '../widgets/place_filters.dart';
import '../models/review_model.dart';
import '../services/review_service.dart';
import '../widgets/loading_screen.dart';
import '../widgets/rating_icons.dart';

/// Pagina ristoranti con mappa integrata e lista
class RestaurantsPage extends StatefulWidget {
  const RestaurantsPage({super.key});

  @override
  State<RestaurantsPage> createState() => _RestaurantsPageState();
}

class _RestaurantsPageState extends State<RestaurantsPage> {
  GoogleMapController? _mapController;
  final TextEditingController _searchController = TextEditingController();
  
  /// True finché i dati non sono arrivati dal database.
  bool _loading = true;
  List<RestaurantModel> _allRestaurants = [];
  List<RestaurantModel> _filteredRestaurants = [];
  Set<Marker> _markers = {};
  
  LatLng? _currentLocation;
  String _searchQuery = '';
  String? _loadedLanguageCode;
  

  AppLocalizations get _l10n => AppLocalizations.of(
      context.read<LanguageService>().currentLanguageCode);

  @override
  void initState() {
    super.initState();
    _loadRestaurants();
    _getCurrentLocation();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Si ricarica anche quando si torna online (modalità offline).
    final languageCode = context.watch<LanguageService>().currentLanguageCode +
        context.watch<OfflineModeService>().reloadKey;
    if (_loadedLanguageCode != null && _loadedLanguageCode != languageCode) {
      _loadRestaurants();
    }
  }

  @override
  void dispose() {
    UserLocationService.instance.removeListener(_onLocationChanged);
    _searchController.dispose();
    super.dispose();
  }
  
  Future<void> _loadRestaurants() async {
    final loadingStart = DateTime.now();
    final languageCode = context.read<LanguageService>().currentLanguageCode;
    _loadedLanguageCode = languageCode + OfflineModeService.instance.reloadKey;
    final restaurants =
        await ContentService.fetchRestaurants(languageCode: languageCode);
    // La crescia resta almeno un secondo, così non "lampeggia".
    if (_loading) await LoadingScreen.waitMinimum(loadingStart);
    if (!mounted) return;
    setState(() {
      _allRestaurants = restaurants;
      _loading = false;
      _filters.dropMissingTag(_allRestaurants.map((p) => p.cuisineTypes));
    });
    _applyFilters();
    final stats = await ReviewService.fetchStats(ReviewService.restaurants);
    if (!mounted) return;
    setState(() => _userStats = stats);
    _applyFilters();
  }
  
  /// Usa la posizione condivisa dell'app. Il controllo è silenzioso: l'invito
  /// ad abilitare la posizione compare sulle singole schede.
  Future<void> _getCurrentLocation() async {
    final service = UserLocationService.instance;
    service.addListener(_onLocationChanged);
    await service.refresh();
    _onLocationChanged();
  }

  void _onLocationChanged() {
    if (!mounted) return;
    final location = UserLocationService.instance.position;
    setState(() {
      _currentLocation = location;
    });
    _applyFilters();
  }
  
  /// Filtri e ordinamento (vicino a me, stelle, tag...).
  final PlaceFilterState _filters = PlaceFilterState();

  /// Media delle recensioni degli utenti per ogni scheda.
  Map<String, ReviewStats> _userStats = {};

  void _applyFilters() {
    final result = PlaceFilters.apply<RestaurantModel>(
      _allRestaurants,
      state: _filters,
      query: _searchQuery,
      name: (p) => p.name,
      description: (p) => p.description,
      tags: (p) => p.cuisineTypes,
      rating: (p) => p.rating,
      userRating: (p) => _userStats[p.id]?.average,
      userCount: (p) => _userStats[p.id]?.count ?? 0,
      distance: (p) => _currentLocation == null
          ? null
          : p.calculateDistance(_currentLocation!),
    );
    setState(() {
      _filteredRestaurants = result;
    });
    _createMarkers();
  }

  void _createMarkers() {
    final markers = <Marker>{};
    
    for (final restaurant in _filteredRestaurants) {
      markers.add(
        Marker(
          markerId: MarkerId(restaurant.id),
          position: restaurant.coordinates,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
          infoWindow: InfoWindow(
            title: restaurant.name,
            snippet: _l10n.t('kindRestaurant'),
            onTap: () => _openRestaurantDetail(restaurant),
          ),
          onTap: () => _onMarkerTap(restaurant),
        ),
      );
    }
    
    setState(() {
      _markers = markers;
    });
  }
  
  void _onMarkerTap(RestaurantModel restaurant) {
    _mapController?.animateCamera(
      CameraUpdate.newLatLngZoom(restaurant.coordinates, 17),
    );
  }
  
  void _openRestaurantDetail(RestaurantModel restaurant) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RestaurantDetailPage(restaurant: restaurant),
      ),
    );
  }

  Future<void> _editRestaurant(RestaurantModel restaurant) async {
    // Il form lavora sempre sul testo originale in italiano.
    final original = await ContentService.fetchOriginal(
        'ristoranti', restaurant.id, RestaurantModel.fromJson) ??
        restaurant;
    if (!mounted) return;
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddPlacePage(isBar: false, editRestaurant: original),
      ),
    );
    if (updated == true) {
      await _loadRestaurants();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Finché i dati non arrivano: schermata di caricamento a pagina intera.
    if (_loading) return LoadingScreen(onRetry: _loadRestaurants);
    final l10n = AppLocalizations.of(
        context.watch<LanguageService>().currentLanguageCode);
    final isAdmin = context.watch<AuthService>().isAdmin;
    return PlaceListView(
      showMissingNotice: true,
      title: l10n.restaurantsNav,
      fallbackIcon: Icons.restaurant_menu,
      ratingKind: RatingKind.crescia,
      markers: _markers,
      onMapCreated: (c) => _mapController = c,
      searchController: _searchController,
      searchHint: _l10n.t('searchRestaurantHint'),
      searchQuery: _searchQuery,
      onSearchChanged: (value) {
        setState(() => _searchQuery = value);
        _applyFilters();
      },
      filterBar: PlaceFilterBar(
            state: _filters,
            availableTags: PlaceFilters.tagsByFrequency(
                _allRestaurants.map((p) => p.cuisineTypes)),
            locationAvailable: _currentLocation != null,
            resultCount: _filteredRestaurants.length,
            onChanged: _applyFilters,
            showUserRating: _userStats.isNotEmpty,
          ),
      locationAvailable: _currentLocation != null,
      emptyState: _buildEmptyState(),
      items: [
        for (final restaurant in _filteredRestaurants)
          PlaceCardData(
            id: restaurant.id,
            name: restaurant.name,
            description: restaurant.description,
            address: restaurant.address,
            coordinates: restaurant.coordinates,
            imageUrl: restaurant.imageUrl,
            phone: restaurant.phoneNumber,
            tags: restaurant.cuisineTypes,
            rating: restaurant.rating,
            userStats: _userStats[restaurant.id],
            favoriteKind:
                ContentService.isRemoteId(restaurant.id) ? MapKind.restaurant : null,
            onTap: () => _openRestaurantDetail(restaurant),
            onEdit: isAdmin && ContentService.isRemoteId(restaurant.id)
                ? () => _editRestaurant(restaurant)
                : null,
            onDelete: isAdmin && ContentService.isRemoteId(restaurant.id)
                ? () => _deleteRestaurant(restaurant)
                : null,
          ),
      ],
    );
  }
  
  Future<void> _deleteRestaurant(RestaurantModel restaurant) async {
    final l10n = AppLocalizations.of(
        context.read<LanguageService>().currentLanguageCode);
    final ok = await confirmDelete(context, restaurant.name);
    if (!ok) return;
    try {
      await ContentService.deleteRestaurant(restaurant.id);
      await _loadRestaurants();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.restaurantDeleted),
          backgroundColor: const Color(0xFF4CAF50),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showErrorSnackBar(context, e);
    }
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.restaurant_menu,
            size: 76,
            color: AppColors.tortora.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          Text(
            _l10n.t('emptyRestaurant'),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.bluNotte,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _l10n.t('tryChangeSearchShort'),
            style: TextStyle(
              fontSize: 14,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
