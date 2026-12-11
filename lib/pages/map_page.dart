import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import '../services/offline_mode_service.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_colors.dart';
import '../l10n/app_localizations.dart';
import '../widgets/distance_label.dart';
import '../widgets/premium_scaffold.dart';
import '../widgets/filter_sheet.dart';
import '../widgets/app_filter_chip.dart';
import '../widgets/loading_screen.dart';
import '../models/restaurant_model.dart';
import '../models/bar_model.dart';
import '../models/hotel_model.dart';
import '../models/luogo_model.dart';
import '../models/event_model.dart';
import '../models/itinerario_model.dart';
import '../data/gubbio_boundary.dart';
import '../services/location_service.dart';
import '../services/content_service.dart';
import '../services/language_service.dart';
import 'restaurant_detail_page.dart';
import 'bar_detail_page.dart';
import 'hotel_detail_page.dart';
import 'luogo_detail_page.dart';
import 'event_detail_page.dart';
import 'itinerario_detail_page.dart';
import 'tappa_detail_page.dart';
import '../utils/route_links.dart';

/// Tipi di punto mostrati sulla mappa.
class MapKind {
  MapKind._();
  static const restaurant = 'restaurant';
  static const bar = 'bar';
  static const hotel = 'hotel';
  static const event = 'event';
  static const itinerary = 'itinerary';

  // Chiese, musei, negozi, parcheggi, ascensori e bagni pubblici (stessi
  // valori di `LuogoTipo.db`).
  static const chiesa = 'chiesa';
  static const museo = 'museo';
  static const negozio = 'negozio';
  static const sport = 'sport';
  static const parcheggio = 'parcheggio';
  static const agriturismo = 'agriturismo';
  static const ascensore = 'ascensore';
  static const bagno = 'bagno';
  static const streetfood = 'streetfood';
  static const bnb = 'bnb';
  static const pub = 'pub';
  static const gelateria = 'gelateria';
  static const drinkroom = 'drinkroom';
  static const discoteca = 'discoteca';

  /// Tappa di un itinerario (compare solo quando si apre un itinerario).
  static const stop = 'stop';

  /// Prefisso usato negli identificativi dei marker.
  static String prefix(String kind) {
    switch (kind) {
      case restaurant:
        return 'rest';
      case bar:
        return 'bar';
      case hotel:
        return 'hotel';
      case event:
        return 'event';
      case stop:
        return 'stop';
      case chiesa:
      case museo:
      case negozio:
      case sport:
      case parcheggio:
      case agriturismo:
      case ascensore:
      case bagno:
      case streetfood:
      case bnb:
      case pub:
      case gelateria:
      case drinkroom:
      case discoteca:
        return kind;
      default:
        return 'itin';
    }
  }
}

/// Punto da mostrare già selezionato e ingrandito all'apertura della mappa
/// (usato dal pulsante "Mostra sulla mappa" delle pagine di dettaglio).
class MapFocus {
  final String kind; // uno di [MapKind]
  final String id;
  final LatLng position;

  /// Solo per gli itinerari: indice della tappa da mostrare già selezionata.
  /// Se è null si vede tutto il percorso.
  final int? stopIndex;

  const MapFocus({
    required this.kind,
    required this.id,
    required this.position,
    this.stopIndex,
  });

  String get key => '${MapKind.prefix(kind)}_$id';
}

/// Un punto selezionabile sulla mappa (ristorante, bar, hotel, evento, itinerario).
class _MapPlace {
  final String key;
  final String kind;
  final String name;
  final String kindLabel;
  final IconData icon;
  final Color color;
  final double hue;
  final LatLng position;
  final String address;
  final VoidCallback Function(BuildContext) detailOpener;

  /// Testo del pulsante di dettaglio (null = "Dettagli").
  final String? detailsLabel;

  /// Per le tappe: posizione nell'elenco delle tappe dell'itinerario.
  final int? stopIndex;

  const _MapPlace({
    required this.key,
    required this.kind,
    required this.name,
    required this.kindLabel,
    required this.icon,
    required this.color,
    required this.hue,
    required this.position,
    required this.address,
    required this.detailOpener,
    this.detailsLabel,
    this.stopIndex,
  });
}

/// Pagina Mappa a tutto schermo di Gubbio con punti di interesse filtrabili.
///
/// Se viene passato [focus], la mappa si apre ingrandita su quel punto, già
/// selezionato (con le indicazioni a piedi / in auto).
class MapPage extends StatefulWidget {
  final MapFocus? focus;

  const MapPage({super.key, this.focus});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  AppLocalizations get _l => AppLocalizations.of(
      context.read<LanguageService>().currentLanguageCode);

  GoogleMapController? _mapController;
  final LocationService _locationService = LocationService();

  bool _isTrackingLocation = false;
  MapType _currentMapType = MapType.normal;

  bool _showRestaurants = true;
  bool _showBars = true;
  bool _showHotels = true;
  bool _showEvents = true;
  bool _showItinerari = true;

  /// La legenda parte chiusa (occupa troppo spazio sulla mappa).
  bool _legendOpen = false;

  /// Chiese, musei, negozi, parcheggi: quali tipi sono visibili.
  final Map<LuogoTipo, bool> _showLuoghi = {
    for (final t in LuogoTipo.values) t: true,
  };

  /// Punto attualmente selezionato (mostra la scheda con le indicazioni).
  _MapPlace? _selected;

  static const Color _restaurantColor = Color(0xFFF5A623);
  static const Color _barColor = Color(0xFFE91E63);
  static const Color _hotelColor = Color(0xFF7B3FE4);
  static const Color _eventColor = Color(0xFF2E9E5B);
  static const Color _itineraryColor = Color(0xFFD9A400);

  List<RestaurantModel> _restaurants = [];
  List<BarModel> _bars = [];
  List<HotelModel> _hotels = [];
  List<LuogoModel> _luoghi = [];
  List<EventModel> _events = [];
  List<ItinerarioModel> _itinerari = [];
  Set<Marker> _markers = {};
  LatLng? _userLocation;
  String? _loadedLanguageCode;

  bool _dataLoaded = false;
  bool _focusApplied = false;

  /// Itinerario aperto con "Mostra sulla mappa": se ha tappe con posizione la
  /// mappa mostra il percorso (tappe numerate collegate da una linea).
  ItinerarioModel? _routeItinerary;
  final Map<int, BitmapDescriptor> _stopIcons = {};
  Set<Polyline> _polylines = {};

  /// True quando in basso c'è una scheda (punto selezionato o percorso).
  bool get _hasBottomCard => _selected != null || _routeItinerary != null;

  static const LatLng _gubbioCenter = LatLng(43.3504, 12.5755);

  // Poligono perimetro COMUNALE di Gubbio (confine amministrativo OSM)
  static const List<LatLng> _gubbioMunicipalBoundary = gubbioMunicipalBoundary;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Si ricarica anche quando si torna online (modalità offline).
    final languageCode = context.watch<LanguageService>().currentLanguageCode +
        context.watch<OfflineModeService>().reloadKey;
    if (_loadedLanguageCode != null && _loadedLanguageCode != languageCode) {
      _loadData();
    }
  }

  Future<void> _loadData() async {
    final loadingStart = DateTime.now();
    final languageCode = context.read<LanguageService>().currentLanguageCode;
    _loadedLanguageCode = languageCode + OfflineModeService.instance.reloadKey;
    final restaurants =
        await ContentService.fetchRestaurants(languageCode: languageCode);
    final bars = await ContentService.fetchBars(languageCode: languageCode);
    final hotels = await ContentService.fetchHotels(languageCode: languageCode);
    final luoghi = await ContentService.fetchLuoghi(languageCode: languageCode);
    final events = await ContentService.fetchEvents(languageCode: languageCode);
    final itinerari =
        await ContentService.fetchItinerari(languageCode: languageCode);
    // La crescia resta almeno un secondo, così non "lampeggia".
    if (!_dataLoaded) await LoadingScreen.waitMinimum(loadingStart);
    if (!mounted) return;
    setState(() {
      _restaurants = restaurants;
      _bars = bars;
      _hotels = hotels;
      _luoghi = luoghi;
      // Le notizie del Comune non hanno un luogo: sulla mappa solo gli eventi.
      _events = events.where((e) => !e.isNews).toList();
      _itinerari = itinerari;
      _selected = null;
      _dataLoaded = true;
    });
    _routeItinerary = _findRouteItinerary();
    await _prepareStopIcons();
    if (!mounted) return;
    _rebuildMarkers();
    _applyFocus();
  }

  /// L'itinerario da mostrare come percorso (solo se aperto da "Mostra sulla
  /// mappa" e con almeno una tappa con posizione).
  ItinerarioModel? _findRouteItinerary() {
    final focus = widget.focus;
    if (focus == null || focus.kind != MapKind.itinerary) return null;
    for (final it in _itinerari) {
      if (it.id == focus.id && it.tappeConPosizione.isNotEmpty) return it;
    }
    return null;
  }

  /// Tappe con posizione dell'itinerario aperto: (indice nell'elenco, tappa).
  List<MapEntry<int, ItinerarioTappa>> get _routeStops {
    final it = _routeItinerary;
    if (it == null) return const [];
    return [
      for (var i = 0; i < it.tappe.length; i++)
        if (it.tappe[i].hasCoordinates) MapEntry(i, it.tappe[i]),
    ];
  }

  /// Crea le icone con il numero della tappa (come nell'elenco delle tappe).
  Future<void> _prepareStopIcons() async {
    for (final entry in _routeStops) {
      if (_stopIcons.containsKey(entry.key)) continue;
      try {
        _stopIcons[entry.key] = await _buildNumberedIcon(entry.key + 1);
      } catch (_) {
        // Se non si riesce a disegnarla resta il segnaposto standard.
      }
    }
  }

  Future<BitmapDescriptor> _buildNumberedIcon(int number) async {
    const double px = 120; // pixel reali: nitido anche su schermi ad alta densità
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const center = Offset(px / 2, px / 2);
    canvas.drawCircle(center, px / 2, Paint()..color = Colors.white);
    canvas.drawCircle(
        center, px / 2 - 9, Paint()..color = AppColors.rossoGubbio);
    final painter = TextPainter(
      text: TextSpan(
        text: '$number',
        style: TextStyle(
          color: Colors.white,
          fontSize: number > 9 ? 46 : 58,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, center - Offset(painter.width / 2, painter.height / 2));
    final image =
        await recorder.endRecording().toImage(px.toInt(), px.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(
      data!.buffer.asUint8List(),
      width: 42,
      height: 42,
    );
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
    _applyFocus();
  }

  /// Tutti i punti, indipendentemente dai filtri.
  List<_MapPlace> _allPlaces() {
    final places = <_MapPlace>[];
    final now = DateTime.now();
    final focusKey = widget.focus?.key;

    for (final r in _restaurants) {
      places.add(_MapPlace(
        key: 'rest_${r.id}',
        kind: MapKind.restaurant,
        name: r.name,
        kindLabel: _l.t('kindRestaurant'),
        icon: Icons.restaurant_menu,
        color: _restaurantColor,
        hue: BitmapDescriptor.hueOrange,
        position: r.coordinates,
        address: r.address,
        detailOpener: (ctx) => () => Navigator.push(
              ctx,
              MaterialPageRoute(
                  builder: (_) => RestaurantDetailPage(restaurant: r)),
            ),
      ));
    }

    for (final b in _bars) {
      places.add(_MapPlace(
        key: 'bar_${b.id}',
        kind: MapKind.bar,
        name: b.name,
        kindLabel: _l.t('kindBar'),
        icon: Icons.local_cafe_outlined,
        color: _barColor,
        hue: BitmapDescriptor.hueRose,
        position: b.coordinates,
        address: b.address,
        detailOpener: (ctx) => () => Navigator.push(
              ctx,
              MaterialPageRoute(builder: (_) => BarDetailPage(bar: b)),
            ),
      ));
    }

    for (final h in _hotels) {
      places.add(_MapPlace(
        key: 'hotel_${h.id}',
        kind: MapKind.hotel,
        name: h.name,
        kindLabel: _l.t('kindHotel'),
        icon: Icons.hotel_outlined,
        color: _hotelColor,
        hue: BitmapDescriptor.hueViolet,
        position: h.coordinates,
        address: h.address,
        detailOpener: (ctx) => () => Navigator.push(
              ctx,
              MaterialPageRoute(builder: (_) => HotelDetailPage(hotel: h)),
            ),
      ));
    }

    for (final l in _luoghi) {
      places.add(_MapPlace(
        key: '${MapKind.prefix(l.tipo.db)}_${l.id}',
        kind: l.tipo.db,
        name: l.name,
        kindLabel: _l.t(l.tipo.kindKey),
        icon: l.tipo.icon,
        color: l.tipo.color,
        hue: l.tipo.hue,
        position: l.coordinates,
        address: l.address,
        detailOpener: (ctx) => () => Navigator.push(
              ctx,
              MaterialPageRoute(builder: (_) => LuogoDetailPage(luogo: l)),
            ),
      ));
    }

    for (final e in _events) {
      final key = 'event_${e.id}';
      // Sulla mappa solo gli eventi di OGGI (più quello eventualmente aperto
      // da "Mostra sulla mappa", anche se di un altro giorno).
      final startOfDay = DateTime(now.year, now.month, now.day);
      final endOfDay = startOfDay.add(const Duration(days: 1));
      final isToday =
          e.startTime.isBefore(endOfDay) && e.endTime.isAfter(startOfDay);
      if (!isToday && key != focusKey) continue;
      places.add(_MapPlace(
        key: key,
        kind: MapKind.event,
        name: e.title,
        kindLabel: _l.t('kindEvent'),
        icon: Icons.event,
        color: _eventColor,
        hue: BitmapDescriptor.hueGreen,
        position: e.coordinates,
        address: e.location.trim().isEmpty ? e.time : '${e.time} · ${e.location}',
        detailOpener: (ctx) => () => Navigator.push(
              ctx,
              MaterialPageRoute(builder: (_) => EventDetailPage(event: e)),
            ),
      ));
    }

    for (final it in _itinerari) {
      final itPos = it.mapPosition;
      if (itPos == null) continue; // senza posizione non si può mostrare
      // In modalità percorso si vedono le tappe, non il punto dell'itinerario.
      if (_routeItinerary?.id == it.id) continue;
      places.add(_MapPlace(
        key: 'itin_${it.id}',
        kind: MapKind.itinerary,
        name: it.titolo,
        kindLabel: _l.t('kindItinerary'),
        icon: Icons.route,
        color: _itineraryColor,
        hue: BitmapDescriptor.hueYellow,
        position: itPos,
        address: _l.t('startPoint'),
        detailOpener: (ctx) => () => Navigator.push(
              ctx,
              MaterialPageRoute(
                  builder: (_) => ItinerarioDetailPage(itinerario: it)),
            ),
      ));
    }

    // Tappe dell'itinerario aperto (solo in modalità percorso).
    final route = _routeItinerary;
    if (route != null) {
      for (final entry in _routeStops) {
        final i = entry.key;
        final t = entry.value;
        places.add(_MapPlace(
          key: 'stop_${route.id}_$i',
          kind: MapKind.stop,
          name: t.nome,
          kindLabel: _l.fmt('tpStopNumber', {'n': '${i + 1}'}),
          icon: Icons.place,
          color: AppColors.rossoGubbio,
          hue: BitmapDescriptor.hueRed,
          position: t.position!,
          address: route.titolo,
          detailsLabel: _l.t('tpApprofondisci'),
          stopIndex: i,
          detailOpener: (ctx) => () => Navigator.push(
                ctx,
                MaterialPageRoute(
                  builder: (_) => TappaDetailPage(itinerario: route, index: i),
                ),
              ),
        ));
      }
    }

    return places;
  }

  bool _isKindVisible(String kind) {
    switch (kind) {
      case MapKind.restaurant:
        return _showRestaurants;
      case MapKind.bar:
        return _showBars;
      case MapKind.hotel:
        return _showHotels;
      case MapKind.event:
        return _showEvents;
      case MapKind.stop:
        return true; // le tappe si vedono sempre quando si apre un itinerario
      case MapKind.chiesa:
      case MapKind.museo:
      case MapKind.negozio:
      case MapKind.sport:
      case MapKind.parcheggio:
      case MapKind.agriturismo:
      case MapKind.ascensore:
      case MapKind.bagno:
      case MapKind.streetfood:
      case MapKind.bnb:
      case MapKind.pub:
      case MapKind.gelateria:
      case MapKind.drinkroom:
      case MapKind.discoteca:
        return _showLuoghi[LuogoTipoInfo.parse(kind)] ?? true;
      default:
        return _showItinerari;
    }
  }

  void _setKindVisible(String kind, bool value) {
    switch (kind) {
      case MapKind.restaurant:
        _showRestaurants = value;
        break;
      case MapKind.bar:
        _showBars = value;
        break;
      case MapKind.hotel:
        _showHotels = value;
        break;
      case MapKind.event:
        _showEvents = value;
        break;
      case MapKind.chiesa:
      case MapKind.museo:
      case MapKind.negozio:
      case MapKind.sport:
      case MapKind.parcheggio:
      case MapKind.agriturismo:
      case MapKind.ascensore:
      case MapKind.bagno:
      case MapKind.streetfood:
      case MapKind.bnb:
      case MapKind.pub:
      case MapKind.gelateria:
      case MapKind.drinkroom:
      case MapKind.discoteca:
        final tipo = LuogoTipoInfo.parse(kind);
        if (tipo != null) _showLuoghi[tipo] = value;
        break;
      default:
        _showItinerari = value;
    }
  }

  /// Tutti i punti visibili in base ai filtri attivi.
  List<_MapPlace> _visiblePlaces() =>
      _allPlaces().where((p) => _isKindVisible(p.kind)).toList();

  void _rebuildMarkers() {
    final markers = <Marker>{};
    final places = _visiblePlaces();

    for (final p in places) {
      markers.add(
        Marker(
          markerId: MarkerId(p.key),
          position: p.position,
          icon: (p.kind == MapKind.stop && _stopIcons[p.stopIndex] != null)
              ? _stopIcons[p.stopIndex]!
              : BitmapDescriptor.defaultMarkerWithHue(p.hue),
          zIndexInt: _selected?.key == p.key ? 2 : 1,
          infoWindow: InfoWindow(title: p.name, snippet: p.kindLabel),
          onTap: () => _selectPlace(p),
        ),
      );
    }

    if (_userLocation != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('user_location'),
          position: _userLocation!,
          icon:
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          infoWindow: InfoWindow(title: _l.yourPosition),
        ),
      );
    }

    final routePoints = [for (final e in _routeStops) e.value.position!];

    setState(() {
      _markers = markers;
      _polylines = routePoints.length < 2
          ? <Polyline>{}
          : {
              Polyline(
                polylineId: const PolylineId('itinerary_route'),
                points: routePoints,
                color: AppColors.rossoGubbio.withValues(alpha: 0.85),
                width: 5,
                patterns: [PatternItem.dash(18), PatternItem.gap(10)],
                jointType: JointType.round,
                startCap: Cap.roundCap,
                endCap: Cap.roundCap,
              ),
            };
      // Se il punto selezionato è stato nascosto da un filtro, chiude la scheda.
      if (_selected != null && !places.any((p) => p.key == _selected!.key)) {
        _selected = null;
      }
    });
  }

  /// Seleziona un punto: mostra la scheda con le indicazioni, lo evidenzia
  /// sulla mappa e ingrandisce su di esso.
  Future<void> _selectPlace(_MapPlace place, {double? zoom}) async {
    setState(() => _selected = place);

    final controller = _mapController;
    if (controller == null) return;

    double targetZoom;
    if (zoom != null) {
      targetZoom = zoom;
    } else {
      // Non rimpicciolisce se l'utente è già vicino; ingrandisce se è lontano.
      final current = await controller.getZoomLevel();
      targetZoom = current < 16 ? 16.5 : current;
    }
    await controller.animateCamera(
      CameraUpdate.newLatLngZoom(place.position, targetZoom),
    );
    if (!mounted) return;
    // Mostra anche il fumetto con il nome sopra il marker.
    controller.showMarkerInfoWindow(MarkerId(place.key));
  }

  /// All'apertura da "Mostra sulla mappa": ingrandisce sul punto richiesto e
  /// lo mostra selezionato. Parte solo quando dati e mappa sono pronti.
  Future<void> _applyFocus() async {
    final focus = widget.focus;
    if (focus == null || _focusApplied) return;
    if (!_dataLoaded || _mapController == null) return;
    _focusApplied = true;

    // Itinerario con tappe: mostra il percorso intero (o la tappa richiesta).
    final route = _routeItinerary;
    if (route != null) {
      _rebuildMarkers();
      // Lascia che la mappa disegni i marker prima di muovere la camera.
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      final stopIndex = focus.stopIndex;
      if (stopIndex != null) {
        for (final p in _allPlaces()) {
          if (p.key == 'stop_${route.id}_$stopIndex') {
            await _selectPlace(p, zoom: 17);
            return;
          }
        }
      }
      await _fitRoute([for (final e in _routeStops) e.value.position!]);
      return;
    }

    _MapPlace? target;
    for (final p in _allPlaces()) {
      if (p.key == focus.key) {
        target = p;
        break;
      }
    }

    if (target == null) {
      // Il punto non è nell'elenco (es. dati non caricati): almeno si ingrandisce.
      await _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(focus.position, 17),
      );
      return;
    }

    // Se il filtro di quel tipo era spento, lo riaccende per mostrarlo.
    if (!_isKindVisible(target.kind)) {
      _setKindVisible(target.kind, true);
    }
    _rebuildMarkers();
    // Lascia che la mappa disegni i marker prima di selezionare.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    await _selectPlace(target, zoom: 17);
  }

  /// Inquadra tutte le tappe del percorso.
  Future<void> _fitRoute(List<LatLng> points) async {
    final controller = _mapController;
    if (controller == null || points.isEmpty) return;
    if (points.length == 1) {
      await controller.animateCamera(CameraUpdate.newLatLngZoom(points.first, 17));
      return;
    }
    var minLat = points.first.latitude, maxLat = points.first.latitude;
    var minLng = points.first.longitude, maxLng = points.first.longitude;
    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    try {
      await controller.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(minLat, minLng),
            northeast: LatLng(maxLat, maxLng),
          ),
          90,
        ),
      );
    } catch (_) {
      // Se i limiti non si possono applicare, centra sulla prima tappa.
      await controller.animateCamera(CameraUpdate.newLatLngZoom(points.first, 16));
    }
  }

  /// Scheda in basso quando si vede un percorso e nessuna tappa è selezionata.
  Widget _routeCard(ItinerarioModel it) {
    final stops = it.tappeConPosizione;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: _itineraryColor.withValues(alpha: 0.18),
                child: const Icon(Icons.route, color: _itineraryColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      it.titolo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.bluNotte,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _l.count('itStop', stops.length),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (stops.length >= 2) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => openRouteThrough([for (final t in stops) t.position!]),
                icon: const Icon(Icons.directions_walk, size: 20),
                label: Text(_l.t('tpFullRouteWalk')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.rossoGubbio,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  textStyle: const TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w700),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openDirections(_MapPlace place, String travelMode) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1'
      '&destination=${place.position.latitude},${place.position.longitude}'
      '&travelmode=$travelMode',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  /// Scheda in basso con le opzioni per raggiungere il punto selezionato.
  Widget _selectedCard(_MapPlace place) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: place.color.withValues(alpha: 0.14),
                child: Icon(place.icon, color: place.color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.bluNotte,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      place.address.trim().isEmpty
                          ? place.kindLabel
                          : '${place.kindLabel} · ${place.address}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    DistanceLabel(target: place.position, suffix: true),
                  ],
                ),
              ),
              IconButton(
                tooltip: _l.close,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                onPressed: () => setState(() => _selected = null),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _openDirections(place, 'walking'),
                  icon: const Icon(Icons.directions_walk, size: 20),
                  label: Text(_l.t('walkBtn')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.rossoGubbio,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    textStyle: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w700),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openDirections(place, 'driving'),
                  icon: const Icon(Icons.directions_car, size: 20),
                  label: Text(_l.t('carBtn')),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.rossoGubbio,
                    side: const BorderSide(color: AppColors.rossoGubbio),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    textStyle: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w700),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TextButton(
                onPressed: place.detailOpener(context),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.bluNotte,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                ),
                child: Text(place.detailsLabel ?? _l.t('detailsBtn'),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ],
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    // Finché i punti non arrivano si vede solo la schermata di caricamento:
    // la mappa compare dopo, a dati pronti.
    if (!_dataLoaded) return LoadingScreen(onRetry: _loadData);

    return Scaffold(
      body: Stack(
        children: [
          GoogleMap(
            onMapCreated: _onMapCreated,
            initialCameraPosition: CameraPosition(
              target: widget.focus?.position ?? _gubbioCenter,
              zoom: widget.focus != null ? 17 : 14,
            ),
            circles: {
              if (_selected != null)
                Circle(
                  circleId: const CircleId('selected_place'),
                  center: _selected!.position,
                  radius: 40,
                  fillColor: _selected!.color.withValues(alpha: 0.22),
                  strokeColor: _selected!.color,
                  strokeWidth: 3,
                ),
            },
            mapType: _currentMapType,
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            compassEnabled: false,
            markers: _markers,
            onTap: (_) {
              if (_selected != null) setState(() => _selected = null);
            },
            polylines: _polylines,
            polygons: {
              Polygon(
                polygonId: const PolygonId('gubbio_municipal_boundary'),
                points: _gubbioMunicipalBoundary,
                strokeWidth: 3,
                strokeColor: AppColors.rossoGubbio.withValues(alpha: 0.7),
                fillColor: AppColors.rossoGubbio.withValues(alpha: 0.04),
                geodesic: true,
              ),
            },
          ),

          // Barra in alto: indietro + home a sinistra, titolo a destra
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Row(
                  children: [
                    // Indietro (solo se la mappa si è aperta da un'altra
                    // schermata: tappa, ristorante...) + casina.
                    const NavButtons(),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(30),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Text(
                            _l.t('mapOfGubbio'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.bluNotte,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Filtri categorie
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(top: 74),
                // Un solo pulsante "Filtri" che apre un pannello ordinato per
                // gruppi (mangiare, dormire, visitare...), al posto di tante
                // pillole a scorrimento.
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FilterPillButton(
                      floating: true,
                      activeCount: _hiddenKindsCount,
                      onTap: _openFilters,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Scheda del punto selezionato (indicazioni a piedi / in auto)
          if (_selected != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _selectedCard(_selected!),
                ),
              ),
            )
          else if (_routeItinerary != null)
            // Percorso di un itinerario: riepilogo + percorso completo a piedi.
            Positioned(
              left: 16,
              right: 16,
              bottom: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _routeCard(_routeItinerary!),
                ),
              ),
            ),

          // Legenda
          if (!_hasBottomCard)
            Positioned(
              left: 16,
              bottom: 170,
              child: _legendOpen ? _legendCard() : _legendButton(),
            ),

          // Map type
          Positioned(
            bottom: _hasBottomCard ? 190 : 100,
            left: 16,
            child: _circleButton(
              icon: Icons.layers_outlined,
              color: AppColors.rossoGubbio,
              onTap: _showMapTypeDialog,
            ),
          ),

          // GPS
          Positioned(
            bottom: _hasBottomCard ? 190 : 100,
            right: 16,
            child: _circleButton(
              icon: _isTrackingLocation ? Icons.explore : Icons.navigation,
              color: AppColors.rossoGubbio,
              onTap: _handleGPSButtonTap,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- Filtri

  /// Tutti i tipi di punto che si possono accendere / spegnere.
  static const List<String> _allKinds = [
    MapKind.restaurant,
    MapKind.pub,
    MapKind.streetfood,
    MapKind.gelateria,
    MapKind.bar,
    MapKind.drinkroom,
    MapKind.hotel,
    MapKind.agriturismo,
    MapKind.bnb,
    MapKind.chiesa,
    MapKind.museo,
    MapKind.itinerary,
    MapKind.negozio,
    MapKind.sport,
    MapKind.discoteca,
    MapKind.parcheggio,
    MapKind.ascensore,
    MapKind.bagno,
    MapKind.event,
  ];

  /// Quanti tipi di punto sono nascosti (= filtri attivi).
  int get _hiddenKindsCount =>
      _allKinds.where((k) => !_isKindVisible(k)).length;

  String _kindLabel(String kind) {
    switch (kind) {
      case MapKind.restaurant:
        return _l.restaurantsNav;
      case MapKind.bar:
        return _l.barsNav;
      case MapKind.hotel:
        return _l.hotelsNav;
      case MapKind.event:
        return _l.t('mapEventsToday');
      case MapKind.itinerary:
        return _l.t('mapItinerari');
      default:
        final tipo = LuogoTipoInfo.parse(kind);
        return tipo == null ? kind : _l.t(tipo.navKey);
    }
  }

  IconData _kindIcon(String kind) {
    switch (kind) {
      case MapKind.restaurant:
        return Icons.restaurant_menu;
      case MapKind.bar:
        return Icons.local_cafe_outlined;
      case MapKind.hotel:
        return Icons.hotel_outlined;
      case MapKind.event:
        return Icons.event;
      case MapKind.itinerary:
        return Icons.route;
      default:
        return LuogoTipoInfo.parse(kind)?.icon ?? Icons.place;
    }
  }

  Color _kindColor(String kind) {
    switch (kind) {
      case MapKind.restaurant:
        return _restaurantColor;
      case MapKind.bar:
        return _barColor;
      case MapKind.hotel:
        return _hotelColor;
      case MapKind.event:
        return _eventColor;
      case MapKind.itinerary:
        return _itineraryColor;
      default:
        return LuogoTipoInfo.parse(kind)?.color ?? AppColors.rossoGubbio;
    }
  }

  void _setAllKinds(bool visible) {
    for (final k in _allKinds) {
      _setKindVisible(k, visible);
    }
    setState(() {});
    _rebuildMarkers();
  }

  /// Pannello dei filtri: i tipi di punto, raggruppati per argomento.
  void _openFilters() {
    final groups = <(String, IconData, List<String>)>[
      (_l.t('mapGroupEat'), Icons.restaurant_menu,
          [
            MapKind.restaurant,
            MapKind.pub,
            MapKind.streetfood,
            MapKind.gelateria,
          ]),
      (_l.t('mapGroupDrink'), Icons.local_bar_outlined,
          [MapKind.bar, MapKind.drinkroom, MapKind.pub]),
      (_l.t('mapGroupSleep'), Icons.hotel_outlined,
          [MapKind.hotel, MapKind.agriturismo, MapKind.bnb]),
      (_l.t('mapGroupVisit'), Icons.account_balance_outlined,
          [MapKind.chiesa, MapKind.museo, MapKind.itinerary]),
      (_l.t('mapGroupExplore'), Icons.explore_outlined,
          [
            MapKind.negozio,
            MapKind.sport,
            MapKind.discoteca,
            MapKind.parcheggio,
            MapKind.ascensore,
            MapKind.bagno,
          ]),
      (_l.t('mapGroupToday'), Icons.event, [MapKind.event]),
    ];
    // Ridisegna tutto il pannello: serve anche al pulsante "Nascondi tutto",
    // che sta fuori dall'elenco dei filtri.
    VoidCallback? rebuildSheet;
    showFilterSheet(
      context,
      title: _l.t('mapFiltersTitle'),
      hasActiveFilters: () => _hiddenKindsCount > 0,
      onReset: () => _setAllKinds(true),
      header: Align(
        alignment: Alignment.centerLeft,
        child: StatefulBuilder(
          builder: (ctx, setHeader) => TextButton.icon(
            onPressed: () {
              _setAllKinds(_hiddenKindsCount == _allKinds.length);
              setHeader(() {});
              rebuildSheet?.call();
            },
            icon: Icon(
              _hiddenKindsCount == _allKinds.length
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              size: 18,
            ),
            label: Text(_hiddenKindsCount == _allKinds.length
                ? _l.t('mapShowAll')
                : _l.t('mapHideAll')),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.rossoGubbio,
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
            ),
          ),
        ),
      ),
      content: (ctx, rebuild) {
        rebuildSheet = rebuild;
        return [
        for (final g in groups) ...[
          FilterGroupTitle(icon: g.$2, text: g.$1),
          FilterChipsWrap(chips: [
            for (final kind in g.$3)
              AppFilterChip(
                label: _kindLabel(kind),
                selected: _isKindVisible(kind),
                leading: Icon(
                  _kindIcon(kind),
                  size: 16,
                  color: _isKindVisible(kind) ? Colors.white : _kindColor(kind),
                ),
                onTap: () {
                  setState(() => _setKindVisible(kind, !_isKindVisible(kind)));
                  _rebuildMarkers();
                  rebuild();
                },
              ),
          ]),
        ],
        const SizedBox(height: 8),
        ];
      },
    );
  }

  /// Legenda chiusa: solo un piccolo pulsante, per non coprire la mappa.
  Widget _legendButton() {
    return Material(
      color: Colors.white,
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(30),
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: () => setState(() => _legendOpen = true),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.format_list_bulleted_rounded,
                  size: 18, color: AppColors.rossoGubbio),
              const SizedBox(width: 7),
              Text(
                _l.t('mapLegend'),
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.bluNotte,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _legendCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Titolo + chiusura
          InkWell(
            onTap: () => setState(() => _legendOpen = false),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _l.t('mapLegend'),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.bluNotte,
                  ),
                ),
                const SizedBox(width: 16),
                const Icon(Icons.close_rounded,
                    size: 18, color: AppColors.tortora),
              ],
            ),
          ),
          const SizedBox(height: 10),
          for (final kind in _allKinds) ...[
            _legendRow(_kindColor(kind), _kindLabel(kind)),
            if (kind != _allKinds.last) const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }

  Widget _legendRow(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.place, size: 16, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.bluNotte,
          ),
        ),
      ],
    );
  }

  Widget _circleButton({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: 0.2),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 52,
          height: 52,
          child: Icon(icon, color: color, size: 26),
        ),
      ),
    );
  }

  void _showMapTypeDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          backgroundColor: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _l.t('mapTypeTitle'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.bluNotte,
                  ),
                ),
                const SizedBox(height: 18),
                _buildMapTypeOption(
                    _l.t('mapTypeStandard'), MapType.normal, Icons.map_outlined),
                const SizedBox(height: 12),
                _buildMapTypeOption(_l.t('mapTypeSatellite'), MapType.satellite,
                    Icons.satellite_alt_outlined),
                const SizedBox(height: 12),
                _buildMapTypeOption(
                    _l.t('mapTypeHybrid'), MapType.hybrid, Icons.terrain_outlined),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMapTypeOption(String title, MapType mapType, IconData icon) {
    final isSelected = _currentMapType == mapType;
    return InkWell(
      onTap: () {
        setState(() => _currentMapType = mapType);
        Navigator.of(context).pop();
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.rossoGubbio.withValues(alpha: 0.08)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppColors.rossoGubbio : AppColors.grigioChiaro,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon,
                color: isSelected ? AppColors.rossoGubbio : AppColors.tortora,
                size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? AppColors.rossoGubbio : AppColors.bluNotte,
                ),
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle,
                  color: AppColors.rossoGubbio, size: 22),
          ],
        ),
      ),
    );
  }

  Future<void> _handleGPSButtonTap() async {
    if (_isTrackingLocation) {
      _resetToInitialView();
    } else {
      await _startLocationTracking();
    }
  }

  Future<void> _startLocationTracking() async {
    final granted = await _locationService.ensureLocationPermission(context);
    if (!granted) return;

    final location = await _locationService.getCurrentLocation();
    final target = location ?? const LatLng(43.3520, 12.5770);

    setState(() {
      _isTrackingLocation = true;
      _userLocation = target;
    });
    _rebuildMarkers();

    _mapController?.animateCamera(
      CameraUpdate.newLatLngZoom(target, 16.0),
    );
  }

  void _resetToInitialView() {
    setState(() {
      _isTrackingLocation = false;
      _userLocation = null;
    });
    _rebuildMarkers();

    _mapController?.animateCamera(
      CameraUpdate.newLatLngZoom(_gubbioCenter, 14),
    );
  }
}
