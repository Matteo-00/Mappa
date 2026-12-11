import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../pages/map_page.dart' show MapKind;
import 'content_service.dart';

/// Una foto della sezione "Foto" o "Menu" / "Listino prezzi" di un'attività.
class GalleryPhoto {
  final String url;
  final String thumb;

  const GalleryPhoto({required this.url, required this.thumb});

  factory GalleryPhoto.fromJson(Map<String, dynamic> json) {
    final url = (json['url'] ?? '').toString();
    final thumb = (json['thumb'] ?? '').toString();
    return GalleryPhoto(url: url, thumb: thumb.isEmpty ? url : thumb);
  }

  Map<String, dynamic> toJson() => {'url': url, 'thumb': thumb};
}

/// Richiesta di gestione di un'attività ("Gestisci questa attività").
class ActivityClaim {
  final String id;
  final String entityType;
  final String entityId;
  final String entityName;
  final String userId;
  final String name;
  final String phone;
  final String email;
  final String message;

  /// in_attesa, approvata, rifiutata, revocata
  final String status;
  final String? reason;
  final DateTime createdAt;

  const ActivityClaim({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.entityName,
    required this.userId,
    required this.name,
    required this.phone,
    required this.email,
    required this.message,
    required this.status,
    required this.reason,
    required this.createdAt,
  });

  bool get isPending => status == 'in_attesa';
  bool get isApproved => status == 'approvata';

  factory ActivityClaim.fromJson(Map<String, dynamic> j) => ActivityClaim(
        id: j['id'].toString(),
        entityType: j['entity_type'].toString(),
        entityId: j['entity_id'].toString(),
        entityName: (j['entity_nome'] ?? '').toString(),
        userId: j['user_id'].toString(),
        name: (j['nome'] ?? '').toString(),
        phone: (j['telefono'] ?? '').toString(),
        email: (j['email'] ?? '').toString(),
        message: (j['messaggio'] ?? '').toString(),
        status: (j['stato'] ?? '').toString(),
        reason: j['motivo'] as String?,
        createdAt: DateTime.tryParse('${j['created_at']}')?.toLocal() ??
            DateTime.now(),
      );
}

/// Modifiche proposte da un titolare, in revisione.
class ActivityEdit {
  final String id;
  final String entityType;
  final String entityId;
  final String entityName;
  final String userId;
  final Map<String, dynamic> data;
  final Map<String, dynamic> previous;

  /// in_revisione, approvata, rifiutata, pubblicata_auto
  final String status;
  final String? reason;
  final DateTime createdAt;

  const ActivityEdit({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.entityName,
    required this.userId,
    required this.data,
    required this.previous,
    required this.status,
    required this.reason,
    required this.createdAt,
  });

  bool get isPending => status == 'in_revisione';

  /// Quando si pubblica da sola (3 giorni dopo l'invio).
  DateTime get autoPublishAt =>
      createdAt.add(const Duration(hours: ActivityService.reviewHours));

  factory ActivityEdit.fromJson(Map<String, dynamic> j) => ActivityEdit(
        id: j['id'].toString(),
        entityType: j['entity_type'].toString(),
        entityId: j['entity_id'].toString(),
        entityName: (j['entity_nome'] ?? '').toString(),
        userId: j['user_id'].toString(),
        data: Map<String, dynamic>.from((j['dati'] as Map?) ?? const {}),
        previous:
            Map<String, dynamic>.from((j['precedenti'] as Map?) ?? const {}),
        status: (j['stato'] ?? '').toString(),
        reason: j['motivo'] as String?,
        createdAt: DateTime.tryParse('${j['created_at']}')?.toLocal() ??
            DateTime.now(),
      );
}

/// Evento proposto dal titolare di un'attività, in attesa di approvazione.
/// Approvato (o dopo 3 giorni senza decisione) diventa un evento normale.
class EventProposal {
  final String id;
  final String entityType;
  final String entityId;
  final String entityName;
  final String userId;
  final String title;
  final String description;
  final String place;
  final double? lat;
  final double? lng;
  final DateTime start;
  final DateTime end;
  final String? imageUrl;

  /// in_revisione, approvata, rifiutata, pubblicata_auto
  final String status;
  final String? reason;
  final DateTime createdAt;

  const EventProposal({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.entityName,
    required this.userId,
    required this.title,
    required this.description,
    required this.place,
    required this.lat,
    required this.lng,
    required this.start,
    required this.end,
    required this.imageUrl,
    required this.status,
    required this.reason,
    required this.createdAt,
  });

  bool get isPending => status == 'in_revisione';
  bool get isRejected => status == 'rifiutata';

  DateTime get autoPublishAt =>
      createdAt.add(const Duration(hours: ActivityService.reviewHours));

  factory EventProposal.fromJson(Map<String, dynamic> j) {
    DateTime d(String k) =>
        DateTime.tryParse('${j[k]}')?.toLocal() ?? DateTime.now();
    return EventProposal(
      id: j['id'].toString(),
      entityType: j['entity_type'].toString(),
      entityId: j['entity_id'].toString(),
      entityName: (j['entity_nome'] ?? '').toString(),
      userId: j['user_id'].toString(),
      title: (j['titolo'] ?? '').toString(),
      description: (j['descrizione'] ?? '').toString(),
      place: (j['luogo'] ?? '').toString(),
      lat: (j['latitudine'] as num?)?.toDouble(),
      lng: (j['longitudine'] as num?)?.toDouble(),
      start: d('data_inizio'),
      end: d('data_fine'),
      imageUrl: j['image_url'] as String?,
      status: (j['stato'] ?? '').toString(),
      reason: j['motivo'] as String?,
      createdAt: d('created_at'),
    );
  }
}

/// Stato della scheda per chi la sta guardando.
class ActivityStatus {
  /// Foto del locale (colonna `galleria`).
  final List<GalleryPhoto> gallery;

  /// Foto del menu o del listino prezzi (colonna `menu`).
  final List<GalleryPhoto> menu;

  /// Ultima richiesta di gestione fatta da questo utente (o null).
  final ActivityClaim? myClaim;

  /// Modifica di questo utente ancora in revisione (o null).
  final ActivityEdit? myPendingEdit;

  /// La riga originale (in italiano) dell'attività: serve al modulo di
  /// modifica.
  final Map<String, dynamic>? row;

  /// Eventi proposti dal titolare per questa attività (ultimi, anche
  /// rifiutati), per mostrargli a che punto sono.
  final List<EventProposal> myEvents;

  /// L'utente gestisce già un'altra attività: non gli si mostra il grande
  /// banner "È il tuo locale?".
  final bool ownsOther;

  /// L'attività ha già un titolare approvato (chiunque sia): a nessun altro
  /// si propone di "riscattarla".
  final bool hasOwner;

  const ActivityStatus({
    this.gallery = const [],
    this.menu = const [],
    this.myClaim,
    this.myPendingEdit,
    this.row,
    this.myEvents = const [],
    this.ownsOther = false,
    this.hasOwner = false,
  });

  bool get isOwner => myClaim?.isApproved ?? false;
}

/// Foto delle attività e "Gestisci questa attività".
class ActivityService {
  static SupabaseClient get _db => Supabase.instance.client;

  /// Numero massimo di foto del locale e di foto del menu / listino.
  static const maxPhotos = 6;
  static const maxMenu = 6;

  /// Ore prima che modifiche ed eventi dei titolari si pubblichino da soli
  /// (se nessun admin decide prima). Uguale a ORE_REVISIONE nella funzione.
  static const reviewHours = 72;

  static const _luoghiGestibili = {
    MapKind.agriturismo,
    MapKind.negozio,
    MapKind.sport,
    MapKind.streetfood,
    MapKind.bnb,
    MapKind.pub,
    MapKind.gelateria,
    MapKind.drinkroom,
    MapKind.discoteca,
  };

  /// Tabella dell'attività, oppure null se per quel tipo non ci sono
  /// foto né gestione (chiese, musei, parcheggi...).
  static String? tableFor(String mapKind) {
    switch (mapKind) {
      case MapKind.restaurant:
        return 'ristoranti';
      case MapKind.bar:
        return 'bar';
      case MapKind.hotel:
        return 'hotel';
      default:
        return _luoghiGestibili.contains(mapKind) ? 'luoghi' : null;
    }
  }

  /// Chiave di traduzione del titolo della sezione con le foto del locale.
  static String sectionKey(String mapKind) => 'galPhotos';

  /// Chiave di traduzione della sezione menu: "Menu" per i locali dove si
  /// mangia e si beve, "Listino prezzi" per tutti gli altri.
  static String menuKey(String mapKind) {
    switch (mapKind) {
      case MapKind.restaurant:
      case MapKind.bar:
      case MapKind.streetfood:
      case MapKind.pub:
      case MapKind.gelateria:
      case MapKind.drinkroom:
        return 'galMenuOnly';
      default:
        return 'galListinoOnly';
    }
  }

  static List<GalleryPhoto> parseGallery(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => GalleryPhoto.fromJson(Map<String, dynamic>.from(e)))
        .where((p) => p.url.isNotEmpty)
        .take(maxPhotos)
        .toList();
  }

  static final Map<String, Future<ActivityStatus>> _cache = {};

  /// Come [load], ma le sezioni della stessa scheda (foto e "Gestisci")
  /// condividono un'unica lettura.
  static Future<ActivityStatus> cached(String table, String id) =>
      _cache.putIfAbsent('$table:$id', () => load(table, id));

  static void invalidate(String table, String id) =>
      _cache.remove('$table:$id');

  static Future<ActivityStatus> load(String table, String id) async {
    Map<String, dynamic>? row;
    try {
      final r = await _db.from(table).select().eq('id', id).maybeSingle();
      if (r != null) row = Map<String, dynamic>.from(r);
    } catch (e) {
      debugPrint('ActivityService.load($table): $e');
    }
    ActivityClaim? claim;
    ActivityEdit? edit;
    var events = <EventProposal>[];
    var ownsOther = false;
    var hasOwner = false;
    try {
      // Funzione pubblica: dice solo se c'è un gestore, non chi è.
      hasOwner = await _db.rpc('attivita_gestita',
              params: {'p_type': table, 'p_id': id}) ==
          true;
    } catch (e) {
      // supabase_attivita_gestita.sql non ancora eseguito.
      debugPrint('ActivityService.load attivita_gestita: $e');
    }
    final me = _db.auth.currentUser?.id;
    if (me != null) {
      try {
        final c = await _db
            .from('gestioni_attivita')
            .select()
            .eq('entity_type', table)
            .eq('entity_id', id)
            .eq('user_id', me)
            .order('created_at', ascending: false)
            .limit(1);
        if ((c as List).isNotEmpty) {
          claim = ActivityClaim.fromJson(Map<String, dynamic>.from(c.first));
        }
        if (claim?.isApproved ?? false) {
          final e = await _db
              .from('modifiche_attivita')
              .select()
              .eq('entity_type', table)
              .eq('entity_id', id)
              .eq('user_id', me)
              .eq('stato', 'in_revisione')
              .limit(1);
          if ((e as List).isNotEmpty) {
            edit = ActivityEdit.fromJson(Map<String, dynamic>.from(e.first));
          }
          try {
            final ev = await _db
                .from('eventi_proposte')
                .select()
                .eq('entity_type', table)
                .eq('entity_id', id)
                .eq('user_id', me)
                .order('created_at', ascending: false)
                .limit(5);
            events = (ev as List)
                .map((r) => EventProposal.fromJson(Map<String, dynamic>.from(r)))
                .toList();
          } catch (e) {
            // supabase_eventi_attivita.sql non ancora eseguito.
            debugPrint('ActivityService.load eventi: $e');
          }
        } else if (claim == null) {
          final o = await _db
              .from('gestioni_attivita')
              .select('id')
              .eq('user_id', me)
              .eq('stato', 'approvata')
              .limit(1);
          ownsOther = (o as List).isNotEmpty;
        }
      } catch (e) {
        // Tabelle non ancora create: nessuna gestione.
        debugPrint('ActivityService.load gestione: $e');
      }
    }
    return ActivityStatus(
      gallery: parseGallery(row?['galleria']),
      menu: parseGallery(row?['menu']),
      myClaim: claim,
      myPendingEdit: edit,
      row: row,
      myEvents: events,
      ownsOther: ownsOther,
      hasOwner: hasOwner || (claim?.isApproved ?? false),
    );
  }

  // -------------------------------------------------------------- foto

  /// Carica una foto (già ridotta dal selettore) e la sua miniatura.
  /// Gli admin caricano in "galleria/", i titolari nella loro cartella.
  static Future<GalleryPhoto> uploadPhoto(
    Uint8List bytes, {
    required bool asAdmin,
  }) async {
    final me = _db.auth.currentUser?.id ?? 'anon';
    final folder = asAdmin ? 'galleria' : 'gestori/$me';
    final thumb = await compute(_makeThumb, bytes);
    final url = await ContentService.uploadImage(
      bytes,
      folder: folder,
      fileName: 'foto.jpg',
    );
    final thumbUrl = thumb == null
        ? url
        : await ContentService.uploadImage(
            thumb,
            folder: folder,
            fileName: 'mini.jpg',
          );
    return GalleryPhoto(url: url, thumb: thumbUrl);
  }

  // -------------------------------------------------------------- funzione

  static Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    try {
      final res = await _db.functions.invoke('gestione-attivita', body: body);
      final data = res.data;
      if (data is Map && data['error'] != null) {
        throw Exception(data['error']);
      }
      return data is Map ? Map<String, dynamic>.from(data) : {};
    } on FunctionException catch (e) {
      final d = e.details;
      if (d is Map && d['error'] != null) throw Exception(d['error']);
      rethrow;
    }
  }

  /// Email di benvenuto (da info@visitgubbio.eu) al locale appena
  /// inserito da un admin. Restituisce false se era già stata mandata.
  static Future<bool> sendWelcome({
    required String table,
    required String id,
    required String email,
    String? owner,
  }) async {
    final res = await _call({
      'azione': 'benvenuto',
      'entity_type': table,
      'entity_id': id,
      'email': email.trim(),
      if (owner != null && owner.trim().isNotEmpty) 'titolare': owner.trim(),
    });
    return res['inviata'] == true;
  }

  /// Ultima email di benvenuto inviata a questa attività (solo admin).
  static Future<({String email, DateTime date})?> lastWelcome(
      String table, String id) async {
    try {
      final row = await _db
          .from('benvenuti_attivita')
          .select('email, created_at')
          .eq('entity_type', table)
          .eq('entity_id', id)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (row == null) return null;
      return (
        email: row['email'].toString(),
        date: DateTime.parse(row['created_at'].toString()).toLocal(),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> requestClaim({
    required String table,
    required String id,
    required String name,
    required String phone,
    required String message,
  }) =>
      _call({
        'azione': 'richiedi',
        'entity_type': table,
        'entity_id': id,
        'nome': name,
        'telefono': phone,
        'messaggio': message,
      });

  static Future<void> proposeEdit({
    required String table,
    required String id,
    required Map<String, dynamic> data,
  }) =>
      _call({
        'azione': 'proponi',
        'entity_type': table,
        'entity_id': id,
        'dati': data,
      });

  /// Il titolare propone un evento del suo locale (va in approvazione).
  static Future<void> proposeEvent({
    required String table,
    required String id,
    required String title,
    required String description,
    required String place,
    required double lat,
    required double lng,
    required DateTime start,
    required DateTime end,
    required String imageUrl,
  }) =>
      _call({
        'azione': 'proponi_evento',
        'entity_type': table,
        'entity_id': id,
        'titolo': title,
        'descrizione': description,
        'luogo': place,
        'latitudine': lat,
        'longitudine': lng,
        'data_inizio': start.toUtc().toIso8601String(),
        'data_fine': end.toUtc().toIso8601String(),
        'image_url': imageUrl,
      });

  // -------------------------------------------------------------- admin

  static Future<List<EventProposal>> fetchPendingEvents() async {
    try {
      final rows = await _db
          .from('eventi_proposte')
          .select()
          .eq('stato', 'in_revisione')
          .order('created_at');
      return (rows as List)
          .map((r) => EventProposal.fromJson(Map<String, dynamic>.from(r)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> decideEvent(String id, bool approve, {String? reason}) =>
      _call({
        'azione': 'decidi_evento',
        'id': id,
        'approva': approve,
        'motivo': reason,
      });

  static Future<List<ActivityClaim>> fetchClaims({
    bool pendingOnly = true,
  }) async {
    var q = _db.from('gestioni_attivita').select();
    q = pendingOnly ? q.eq('stato', 'in_attesa') : q.eq('stato', 'approvata');
    final rows = await q.order('created_at');
    return (rows as List)
        .map((r) => ActivityClaim.fromJson(Map<String, dynamic>.from(r)))
        .toList();
  }

  static Future<List<ActivityEdit>> fetchPendingEdits() async {
    final rows = await _db
        .from('modifiche_attivita')
        .select()
        .eq('stato', 'in_revisione')
        .order('created_at');
    return (rows as List)
        .map((r) => ActivityEdit.fromJson(Map<String, dynamic>.from(r)))
        .toList();
  }

  /// Richieste di gestione + modifiche ancora da controllare (0 se le
  /// tabelle non esistono ancora).
  static Future<int> countPending() async {
    try {
      final a = await _db
          .from('gestioni_attivita')
          .select('id')
          .eq('stato', 'in_attesa');
      final b = await _db
          .from('modifiche_attivita')
          .select('id')
          .eq('stato', 'in_revisione');
      var c = 0;
      try {
        final e = await _db
            .from('eventi_proposte')
            .select('id')
            .eq('stato', 'in_revisione');
        c = (e as List).length;
      } catch (_) {}
      return (a as List).length + (b as List).length + c;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> decideClaim(String id, bool approve, {String? reason}) =>
      _call({
        'azione': 'decidi_richiesta',
        'id': id,
        'approva': approve,
        'motivo': reason,
      });

  static Future<void> revokeClaim(String id) =>
      _call({'azione': 'revoca', 'id': id});

  static Future<void> decideEdit(String id, bool approve, {String? reason}) =>
      _call({
        'azione': 'decidi_modifica',
        'id': id,
        'approva': approve,
        'motivo': reason,
      });

  /// Gli admin salvano direttamente (come negli altri moduli admin).
  static Future<void> adminSave(
    String table,
    String id,
    Map<String, dynamic> data,
  ) async {
    await _db.from(table).update(data).eq('id', id);
  }
}

/// Miniatura 400 px in JPEG (in un isolate, per non bloccare l'app).
Uint8List? _makeThumb(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final small = decoded.width > decoded.height
        ? img.copyResize(decoded, height: 400)
        : img.copyResize(decoded, width: 400);
    return Uint8List.fromList(img.encodeJpg(small, quality: 72));
  } catch (_) {
    return null;
  }
}
