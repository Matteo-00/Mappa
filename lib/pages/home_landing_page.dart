import '../services/user_location_service.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/itinerario_model.dart';
import '../models/event_model.dart';
import 'luoghi_page.dart';
import '../services/location_service.dart';
import '../services/auth_service.dart';
import '../services/language_service.dart';
import '../services/content_service.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../widgets/app_drawer.dart';
import '../widgets/home_video_background.dart';
import 'admin/add_place_page.dart';
import 'admin/add_event_page.dart';
import 'admin/add_luogo_page.dart';
import '../models/luogo_model.dart';
import 'admin/add_itinerario_page.dart';
import 'events_list_page.dart';
import 'event_detail_page.dart';
import 'restaurants_page.dart';
import 'bars_page.dart';
import 'hotels_page.dart';
import 'admin/scegli_vetrina_page.dart';
import 'admin/review_reports_page.dart';
import 'admin/activity_requests_page.dart';
import '../services/activity_service.dart';
import '../services/review_service.dart';
import '../utils/route_observer.dart';
import 'map_page.dart';
import 'storia_page.dart';
import 'user_profile_page.dart';
import 'search_page.dart';
import 'itinerari_page.dart' show ItinerariPage, itinerarioImagePlaceholder;
import 'itinerario_detail_page.dart';
import 'dart:ui' show ImageFilter;

part 'home_explore_panel.dart';

/// Home page landing di Visit Gubbio.
/// Video/hero a tutto schermo sullo sfondo; in basso il pannello "Esplora
/// Gubbio" che si tira su e giù con il dito (o con il pulsante freccia): chiuso
/// in basso lascia vedere il video, a metà mostra i 3 itinerari della vetrina,
/// aperto anche gli accessi rapidi e i prossimi eventi.
class HomeLandingPage extends StatefulWidget {
  const HomeLandingPage({super.key});

  @override
  State<HomeLandingPage> createState() => _HomeLandingPageState();
}

class _HomeLandingPageState extends State<HomeLandingPage> with RouteAware {
  /// Scheda scelta nel pannello (0 Itinerari, 1 Eventi, 2 Servizi).
  final ValueNotifier<int> _panelTab = ValueNotifier<int>(0);

  /// Posizioni del pannello chiuso / aperto (per la freccia).
  double _minE = 0.1, _maxE = 0.88;

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final LocationService _locationService = LocationService();
  late AppLocalizations _l10n;
  List<ItinerarioModel> _itinerariConsigliati = [];

  /// Prossimi eventi pubblicati (al massimo 6), dal più vicino.
  List<EventModel> _prossimiEventi = [];

  /// Pannello "Esplora Gubbio": si trascina tra chiuso, metà e aperto.
  final DraggableScrollableController _sheet = DraggableScrollableController();

  /// Quanto è aperto il pannello (frazione dell'altezza dello schermo).
  double _sheetExtent = 0;

  /// Punti di aggancio del pannello (vedi build): istanza stabile.
  double _snapFor = -1;
  List<double> _snapSizes = const [];

  /// Solo admin: recensioni segnalate ancora da controllare (numero rosso).
  int _reportedCount = 0;

  /// Admin: richieste di gestione e modifiche dei titolari da controllare.
  int _activityCount = 0;

  /// Audio del video di sfondo (la musica): parte attivo, il pulsante lo
  /// toglie e lo rimette.
  final ValueNotifier<bool> _videoMuted = ValueNotifier<bool>(false);

  /// Il video va una volta sola: a fine corsa [_videoFinished] diventa true e
  /// compare il pulsante "play"; premendolo [_videoReplay] fa ripartire il video.
  final ValueNotifier<bool> _videoFinished = ValueNotifier<bool>(false);
  final ValueNotifier<int> _videoReplay = ValueNotifier<int>(0);

  /// Pulsante pausa/riprendi accanto all'audio.
  final ValueNotifier<bool> _videoPaused = ValueNotifier<bool>(false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) appRouteObserver.subscribe(this, route);
  }

  /// Si torna sulla home (es. dalle recensioni segnalate): numero aggiornato.
  @override
  void didPopNext() => _loadReportedCount();

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _videoMuted.dispose();
    _videoFinished.dispose();
    _videoReplay.dispose();
    _videoPaused.dispose();
    _panelTab.removeListener(_onPanelTabChanged);
    _panelTab.dispose();
    _sheet.dispose();
    super.dispose();
  }

  /// Cambiando scheda il pannello prende l'altezza giusta per quella scheda
  /// (il sistema lo anima da solo fino alla nuova posizione di base).
  void _onPanelTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _panelTab.addListener(_onPanelTabChanged);
    // All'apertura chiediamo (una volta) il consenso alla posizione.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Dopo la scelta dell'utente aggiorna la posizione condivisa (distanze).
      _locationService
          .ensureLocationPermission(context)
          .then((_) => UserLocationService.instance.refresh());
    });
    _loadItinerari();
    _loadEventi();
    _loadReportedCount();
  }

  Future<void> _loadEventi() async {
    final languageCode = context.read<LanguageService>().currentLanguageCode;
    final all = await ContentService.fetchEvents(languageCode: languageCode);
    final now = DateTime.now();
    final next =
        all
            .where((e) => !e.isDraft && !e.isNews && !e.endTime.isBefore(now))
            .toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));
    if (!mounted) return;
    setState(() => _prossimiEventi = next.take(6).toList());
  }

  Future<void> _loadReportedCount() async {
    if (!context.read<AuthService>().isAdmin) return;
    final count = await ReviewService.countReported();
    final activities = await ActivityService.countPending();
    if (!mounted) return;
    setState(() {
      _reportedCount = count;
      _activityCount = activities;
    });
  }

  /// Admin: cose da controllare (recensioni segnalate e richieste delle
  /// attività), con il numero di quelle in attesa.
  Future<void> _openReportedReviews() async {
    final page = await showModalBottomSheet<Widget>(
      context: context,
      backgroundColor: AppColors.avorio,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        Widget tile(IconData icon, String title, int n, Widget target) =>
            ListTile(
              leading: Icon(icon, color: AppColors.rossoGubbio),
              title: Text(title,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              trailing: n > 0
                  ? CircleAvatar(
                      radius: 13,
                      backgroundColor: AppColors.rossoGubbio,
                      child: Text('$n',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 12)),
                    )
                  : const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.pop(ctx, target),
            );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                tile(Icons.feedback_outlined, 'Recensioni segnalate',
                    _reportedCount, const ReviewReportsPage()),
                tile(Icons.storefront_outlined, 'Richieste attività',
                    _activityCount, const ActivityRequestsPage()),
              ],
            ),
          ),
        );
      },
    );
    if (page == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    _loadReportedCount();
  }

  Future<void> _loadItinerari() async {
    final languageCode = context.read<LanguageService>().currentLanguageCode;
    // Vetrina: i 3 itinerari scelti dall'admin (o i primi 3 se non ne ha scelti).
    final items = await ContentService.fetchItinerariVetrina(
      languageCode: languageCode,
    );
    if (!mounted) return;
    setState(() => _itinerariConsigliati = items);
  }

  void _openEvents() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EventsListPage(
          onEventTap: (event) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => EventDetailPage(event: event)),
            );
          },
        ),
      ),
    );
  }

  void _openRestaurants() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const RestaurantsPage()),
  );

  void _openBars() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const BarsPage()),
  );

  void _openHotels() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const HotelsPage()),
  );

  void _openMap() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const MapPage()),
  );

  void _openStoria() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const StoriaPage()),
  );

  /// Solo admin: sceglie quali itinerari mostrare in vetrina.
  Future<void> _chooseVetrina() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const ScegliVetrinaPage()),
    );
    if (changed == true) _loadItinerari();
  }

  void _openSearch() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const SearchPage()),
  );

  void _openItinerari() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const ItinerariPage()),
  );

  void _openItinerario(ItinerarioModel it) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => ItinerarioDetailPage(itinerario: it)),
  );

  /// Menu amministratore: aggiungi contenuti.
  void _showAdminMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.avorio,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        Widget tile(IconData icon, String label, Widget page) {
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: AppColors.rossoGubbio.withValues(alpha: 0.12),
              child: Icon(icon, color: AppColors.rossoGubbio),
            ),
            title: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.bluNotte,
              ),
            ),
            trailing: const Icon(Icons.chevron_right, color: AppColors.tortora),
            onTap: () {
              Navigator.pop(sheetContext);
              Navigator.push(context, MaterialPageRoute(builder: (_) => page));
            },
          );
        }

        // Con tanti elementi il menu scorre invece di uscire dallo schermo.
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.grigioChiaro,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _l10n.addContentTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.bluNotte,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ),
                tile(
                  Icons.restaurant_menu,
                  _l10n.addRestaurantMenuItem,
                  const AddPlacePage(isBar: false),
                ),
                tile(
                  Icons.local_cafe_outlined,
                  _l10n.addBarMenuItem,
                  const AddPlacePage(isBar: true),
                ),
                tile(
                  Icons.hotel_outlined,
                  _l10n.addHotelMenuItem,
                  const AddPlacePage(isBar: false, isHotel: true),
                ),
                for (final t in LuogoTipo.values)
                  tile(t.icon, _l10n.t('add_${t.name}'), AddLuogoPage(tipo: t)),
                tile(Icons.event, _l10n.addEventMenuItem, const AddEventPage()),
                tile(
                  Icons.route,
                  _l10n.addItinerarioMenuItem,
                  const AddItinerarioPage(),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    _l10n = AppLocalizations.of(
      context.watch<LanguageService>().currentLanguageCode,
    );
    final size = MediaQuery.of(context).size;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    // Posizioni del pannello: chiuso (solo il titolo), metà, aperto.
    // Posizioni del pannello: chiuso (solo la ricerca), metà (ricerca, schede
    // e i 3 itinerari della vetrina), aperto.
    final minExtent = ((_panelClosedPx + bottomInset) / size.height).clamp(
      0.08,
      0.3,
    );
    // Di base il pannello mostra ricerca, schede, i 3 itinerari e il pulsante
    // "Tutti gli itinerari" (circa 1/3-0,4 dello schermo).
    // Uguale per tutti (anche per gli admin): la riga "Scegli gli itinerari in
    // vetrina" si vede tirando su il pannello.
    final midExtent = ((_midPxFor(_panelTab.value) + bottomInset) / size.height)
        .clamp(minExtent + 0.1, 0.72);
    const maxExtent = 0.88;
    _minE = minExtent;
    _maxE = maxExtent;
    if (_sheetExtent == 0) _sheetExtent = midExtent;
    // Elenco dei punti di aggancio: SEMPRE lo stesso oggetto finché la metà non
    // cambia. Se fosse un elenco nuovo a ogni ricostruzione, Flutter riaggancia
    // il pannello a ogni movimento e non si riesce più a trascinarlo.
    if (_snapFor != midExtent) {
      _snapFor = midExtent;
      _snapSizes = [midExtent];
    }

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Colors.black,
      drawer: const AppDrawer(),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Sfondo video/hero a tutto schermo
          _buildVideoBackground(midExtent),

          // Tirando su il pannello oltre la posizione di base il video si
          // oscura man mano, così l'attenzione va sul pannello.
          IgnorePointer(
            child: ColoredBox(
              key: const Key('homeVideoDim'),
              color: Colors.black.withValues(
                alpha: 0.55 *
                    ((_sheetExtent - midExtent) / (maxExtent - midExtent))
                        .clamp(0.0, 1.0),
              ),
            ),
          ),

          // Barra superiore + titolo
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _glassIconButton(
                        icon: Icons.menu,
                        onTap: () => _scaffoldKey.currentState?.openDrawer(),
                      ),
                      // In alto a destra: il profilo (icona utente) per tutti e,
                      // alla sua sinistra, solo per gli amministratori, le
                      // recensioni segnalate (con il numero di quelle ancora da
                      // controllare) e il "+" per aggiungere contenuti.
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (context.watch<AuthService>().isAdmin) ...[
                            _withBadge(
                              _glassIconButton(
                                icon: Icons.feedback_outlined,
                                onTap: _openReportedReviews,
                              ),
                              _reportedCount + _activityCount,
                            ),
                            const SizedBox(width: 10),
                            _glassIconButton(
                              icon: Icons.add,
                              onTap: _showAdminMenu,
                            ),
                            const SizedBox(width: 10),
                          ],
                          _glassIconButton(
                            icon: Icons.search_rounded,
                            onTap: _openSearch,
                          ),
                          const SizedBox(width: 10),
                          _glassIconButton(
                            icon: Icons.person_outline_rounded,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const UserProfilePage(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  // Con il pannello tutto aperto il titolo si nasconde.
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: _sheetExtent > 0.75 ? 0 : 1,
                    child: _buildTitle(),
                  ),
                ],
              ),
            ),
          ),

          // Pulsante audio del video: segue il bordo del pannello.
          Positioned(
            left: 20,
            bottom: _sheetExtent * size.height + 14,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              // Con il pannello tutto aperto il video non si vede: niente audio.
              opacity: _sheetExtent > 0.75 ? 0 : 1,
              child: IgnorePointer(
                ignoring: _sheetExtent > 0.75,
                child: _buildSoundButton(),
              ),
            ),
          ),

          // A video finito: grande "play" al centro della parte di video
          // visibile sopra il pannello, per rivederlo dall'inizio.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: _sheetExtent * size.height,
            child: ValueListenableBuilder<bool>(
              valueListenable: _videoFinished,
              builder: (context, finished, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: finished && _sheetExtent <= 0.75
                    ? Center(child: _buildBigPlayButton())
                    : const SizedBox.shrink(),
              ),
            ),
          ),

          // Pannello "Esplora Gubbio": si tira su e giù con il dito.
          NotificationListener<DraggableScrollableNotification>(
            onNotification: (n) {
              setState(() => _sheetExtent = n.extent);
              return false;
            },
            child: DraggableScrollableSheet(
              controller: _sheet,
              initialChildSize: midExtent,
              minChildSize: minExtent,
              maxChildSize: maxExtent,
              snap: true,
              snapSizes: _snapSizes,
              builder: (context, scrollController) =>
                  _buildExplorePanel(scrollController),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------- Sfondo video
  Widget _buildVideoBackground(double midExtent) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Video a tutto schermo; finché non è pronto (o se manca) lo sfondo di riserva.
        HomeVideoBackground(
          muted: _videoMuted,
          paused: _videoPaused,
          finished: _videoFinished,
          replay: _videoReplay,
          // Il video non si muove quando si tira il pannello: l'inquadratura
          // è sempre quella con il pannello nella posizione di base.
          visibleFraction: 1 - midExtent,
          // Il video sale con il pannello fino alla posizione di base.
          coveredFraction: _sheetExtent < midExtent ? _sheetExtent : midExtent,
          fallback: Image.asset(
            'assets/geo/hero.jpg',
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => const DecoratedBox(
              decoration: BoxDecoration(gradient: AppColors.heroFallback),
            ),
          ),
        ),
        // Leggera vignettatura per leggibilità, senza coprire il video
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.28),
                Colors.black.withValues(alpha: 0.05),
                Colors.black.withValues(alpha: 0.15),
              ],
              stops: const [0.0, 0.4, 1.0],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTitle() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'VISIT',
          style: TextStyle(
            fontFamily: 'serif',
            color: Colors.white.withValues(alpha: 0.95),
            fontSize: 24,
            fontWeight: FontWeight.w500,
            letterSpacing: 5,
            shadows: const [
              Shadow(
                color: Colors.black45,
                blurRadius: 10,
                offset: Offset(0, 2),
              ),
            ],
          ),
        ),
        const Text(
          'GUBBIO',
          style: TextStyle(
            fontFamily: 'serif',
            color: Colors.white,
            fontSize: 48,
            fontWeight: FontWeight.w700,
            height: 1.0,
            letterSpacing: 1,
            shadows: [
              Shadow(
                color: Colors.black54,
                blurRadius: 16,
                offset: Offset(0, 2),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Pulsante grande per rivedere il video quando è finito.
  Widget _buildBigPlayButton() {
    return Semantics(
      button: true,
      label: _l10n.t('homeReplayVideo'),
      child: Material(
        color: Colors.black.withValues(alpha: 0.32),
        shape: CircleBorder(
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.75),
            width: 2,
          ),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            _videoPaused.value = false;
            _videoReplay.value++;
          },
          child: const SizedBox(
            width: 84,
            height: 84,
            child: Icon(
              Icons.play_arrow_rounded,
              color: Colors.white,
              size: 54,
            ),
          ),
        ),
      ),
    );
  }

  /// Attiva / disattiva l'audio del video di sfondo.
  Widget _buildSoundButton() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: _videoMuted,
          builder: (context, muted, _) => _glassIconButton(
            icon: muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            onTap: () => _videoMuted.value = !muted,
          ),
        ),
        // Pausa / riprendi: a video finito c'è già il grande "play".
        ValueListenableBuilder<bool>(
          valueListenable: _videoFinished,
          builder: (context, finished, _) => finished
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _videoPaused,
                    builder: (context, paused, _) => _glassIconButton(
                      key: const Key('homeVideoPause'),
                      icon: paused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                      onTap: () => _videoPaused.value = !paused,
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  // -------------------------------------------------- Pannello Esplora

  /// Freccia del pannello: lo apre del tutto oppure lo richiude in basso.
  void _toggleSheet(double minExtent, double maxExtent) {
    final open = _sheetExtent > maxExtent - 0.04;
    _sheet.animateTo(
      open ? minExtent : maxExtent,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeInOutCubic,
    );
  }

  // -------------------------------------------------- Accessi rapidi
  /// Tutte le sezioni dell'app (scheda "Servizi" del pannello), nell'ordine
  /// in cui le cerca un turista.
  List<(IconData, String, Color, VoidCallback)> _quickItems() {
    (IconData, String, Color, VoidCallback) luogo(LuogoTipo t) =>
        (t.icon, _l10n.t(t.navKey), t.color, () => _openLuoghi(t));
    return <(IconData, String, Color, VoidCallback)>[
      (Icons.map_outlined, _l10n.mapNav, const Color(0xFF2E7D6B), _openMap),
      (
        Icons.calendar_month_outlined,
        _l10n.events,
        AppColors.rossoGubbio,
        _openEvents,
      ),
      (
        Icons.auto_stories_outlined,
        _l10n.storiaShortLabel,
        const Color(0xFF8D6E63),
        _openStoria,
      ),
      (
        Icons.route_outlined,
        _l10n.t('mapItinerari'),
        const Color(0xFF3F51B5),
        _openItinerari,
      ),
      luogo(LuogoTipo.chiesa),
      luogo(LuogoTipo.museo),
      (
        Icons.restaurant_menu,
        _l10n.restaurantsNav,
        const Color(0xFFD84315),
        _openRestaurants,
      ),
      luogo(LuogoTipo.streetfood),
      luogo(LuogoTipo.gelateria),
      luogo(LuogoTipo.pub),
      (
        Icons.local_cafe_outlined,
        _l10n.barsNav,
        const Color(0xFF6D4C41),
        _openBars,
      ),
      luogo(LuogoTipo.drinkroom),
      (
        Icons.hotel_outlined,
        _l10n.hotelsNav,
        const Color(0xFF00838F),
        _openHotels,
      ),
      luogo(LuogoTipo.agriturismo),
      luogo(LuogoTipo.bnb),
      luogo(LuogoTipo.negozio),
      luogo(LuogoTipo.sport),
      luogo(LuogoTipo.discoteca),
      luogo(LuogoTipo.parcheggio),
      luogo(LuogoTipo.ascensore),
      luogo(LuogoTipo.bagno),
    ];
  }

  void _openLuoghi(LuogoTipo tipo) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => LuoghiPage(tipo: tipo)),
  );

  /// Pallino rosso con il numero in alto a destra (nascosto se 0).
  Widget _withBadge(Widget child, int count) {
    if (count <= 0) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: -3,
          right: -3,
          child: IgnorePointer(
            child: Container(
              constraints: const BoxConstraints(minWidth: 20),
              height: 20,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFD32F2F),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: Text(
                count > 99 ? '99+' : '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _glassIconButton({
    Key? key,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      key: key,
      color: Colors.black.withValues(alpha: 0.22),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 46,
          height: 46,
          child: Icon(icon, color: Colors.white, size: 24),
        ),
      ),
    );
  }
}
