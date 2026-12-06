import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/bar_model.dart';
import '../models/event_model.dart';
import '../models/hotel_model.dart';
import '../models/itinerario_model.dart';
import '../models/luogo_model.dart';
import '../models/restaurant_model.dart';
import '../models/storia_model.dart';
import 'content_translation_service.dart';
import 'offline_mode_service.dart';
import 'translation_service.dart';

/// Servizio per leggere e scrivere i contenuti (ristoranti, bar, eventi,
/// itinerari) su Supabase. In lettura unisce i dati locali di base con quelli
/// aggiunti dagli amministratori; in scrittura richiede i permessi admin
/// (gestiti dalle policy RLS su Supabase).
class ContentService {
  static SupabaseClient get _db => Supabase.instance.client;
  static const String imageBucket = 'immagini';

  /// True se l'id proviene da Supabase (UUID) e non dai dati locali di base.
  /// Solo gli elementi remoti possono essere eliminati.
  static bool isRemoteId(String id) => id.contains('-');

  /// Richiede la traduzione di un'entità dopo un insert/update italiano
  /// già andato a buon fine. Non deve MAI propagare eccezioni: il record
  /// italiano resta salvato anche se la traduzione fallisce o non risponde,
  /// e potrà essere ritentata in seguito (es. dal tool di migrazione).
  static Future<void> _translateSafely({
    required String entityType,
    required String entityId,
  }) async {
    try {
      await TranslationService.translateEntity(
        entityType: entityType,
        entityId: entityId,
      );
    } catch (_) {
      // Traduzione non disponibile ora: il contenuto italiano resta valido.
    }
  }

  // -------------------------------------------------- Ristoranti
  // Solo dati reali inseriti dai master su Supabase (niente dati di prova).
  /// [languageCode]: 'it' legge i dati originali; per en/fr/de applica la
  /// traduzione da `content_translations`, con fallback all'italiano se manca.
  static Future<List<RestaurantModel>> fetchRestaurants({
    String languageCode = 'it',
  }) async {
    try {
      final (originals, translations) = await _cachedRows(
        'ristoranti',
        languageCode,
        () => _db.from('ristoranti').select().order('created_at'),
      );
      return originals
          .map((e) => RestaurantModel.fromJson(ContentTranslationService
              .applyTranslation(e, translations[e['id'].toString()])))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Restituisce l'id della scheda creata.
  static Future<String> addRestaurant(RestaurantModel r) async {
    final inserted = await _db
        .from('ristoranti')
        .insert(r.toJson())
        .select()
        .single();
    await _translateSafely(
      entityType: 'ristoranti',
      entityId: inserted['id'].toString(),
    );
    return inserted['id'].toString();
  }

  static Future<void> updateRestaurant(RestaurantModel r) async {
    await _db.from('ristoranti').update(r.toJson()).eq('id', r.id);
    await _translateSafely(entityType: 'ristoranti', entityId: r.id);
  }

  static Future<void> deleteRestaurant(String id) async {
    await _db.from('ristoranti').delete().eq('id', id);
  }

  // -------------------------------------------------- Bar
  // Solo dati reali inseriti dai master su Supabase (niente dati di prova).
  static Future<List<BarModel>> fetchBars({String languageCode = 'it'}) async {
    try {
      final (originals, translations) = await _cachedRows(
        'bar',
        languageCode,
        () => _db.from('bar').select().order('created_at'),
      );
      return originals
          .map((e) => BarModel.fromJson(ContentTranslationService
              .applyTranslation(e, translations[e['id'].toString()])))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Restituisce l'id della scheda creata.
  static Future<String> addBar(BarModel b) async {
    final inserted =
        await _db.from('bar').insert(b.toJson()).select().single();
    await _translateSafely(
      entityType: 'bar',
      entityId: inserted['id'].toString(),
    );
    return inserted['id'].toString();
  }

  static Future<void> updateBar(BarModel b) async {
    await _db.from('bar').update(b.toJson()).eq('id', b.id);
    await _translateSafely(entityType: 'bar', entityId: b.id);
  }

  static Future<void> deleteBar(String id) async {
    await _db.from('bar').delete().eq('id', id);
  }

  // -------------------------------------------------- Hotel
  // Stessa struttura di bar e ristoranti. Se la tabella `hotel` non esiste
  // ancora (script supabase_hotel_setup.sql non eseguito) la lista è vuota.
  static Future<List<HotelModel>> fetchHotels({String languageCode = 'it'}) async {
    try {
      final (originals, translations) = await _cachedRows(
        'hotel',
        languageCode,
        () => _db.from('hotel').select().order('created_at'),
      );
      return originals
          .map((e) => HotelModel.fromJson(ContentTranslationService
              .applyTranslation(e, translations[e['id'].toString()])))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Restituisce l'id della scheda creata.
  static Future<String> addHotel(HotelModel h) async {
    final inserted =
        await _db.from('hotel').insert(h.toJson()).select().single();
    await _translateSafely(
      entityType: 'hotel',
      entityId: inserted['id'].toString(),
    );
    return inserted['id'].toString();
  }

  static Future<void> updateHotel(HotelModel h) async {
    await _db.from('hotel').update(h.toJson()).eq('id', h.id);
    await _translateSafely(entityType: 'hotel', entityId: h.id);
  }

  static Future<void> deleteHotel(String id) async {
    await _db.from('hotel').delete().eq('id', id);
  }

  // -------------------------------------------------- Chiese, musei, negozi, parcheggi
  // Un'unica tabella `luoghi` con la colonna `tipo`. Se la tabella non esiste
  // ancora (script supabase_luoghi_setup.sql non eseguito) la lista è vuota.
  /// [tipo] null = tutti i tipi (usato dalla mappa).
  static Future<List<LuogoModel>> fetchLuoghi({
    LuogoTipo? tipo,
    String languageCode = 'it',
  }) async {
    try {
      var query = _db.from('luoghi').select();
      if (tipo != null) query = query.eq('tipo', tipo.db);
      final (originals, translations) = await _cachedRows(
        'luoghi',
        languageCode,
        () => query.order('created_at'), cacheKey: 'luoghi_${tipo?.db ?? 'tutti'}',
      );
      return _parseRows(
        originals,
        translations,
        LuogoModel.fromJson,
        'luoghi',
      );
    } catch (e) {
      debugPrint('fetchLuoghi: errore $e');
      return [];
    }
  }

  /// Restituisce l'id della scheda creata.
  static Future<String> addLuogo(LuogoModel l) async {
    final inserted =
        await _db.from('luoghi').insert(l.toJson()).select().single();
    await _translateSafely(
      entityType: 'luoghi',
      entityId: inserted['id'].toString(),
    );
    return inserted['id'].toString();
  }

  static Future<void> updateLuogo(LuogoModel l) async {
    await _db.from('luoghi').update(l.toJson()).eq('id', l.id);
    await _translateSafely(entityType: 'luoghi', entityId: l.id);
  }

  static Future<void> deleteLuogo(String id) async {
    await _db.from('luoghi').delete().eq('id', id);
  }

  // -------------------------------------------------- Eventi
  // Solo dati reali inseriti dai master su Supabase (niente dati di prova).
  static Future<List<EventModel>> fetchEvents({String languageCode = 'it'}) async {
    try {
      final (originals, translations) = await _cachedRows(
        'eventi',
        languageCode,
        () => _db.from('eventi').select().order('data_inizio'),
      );
      return originals
          .map((e) => EventModel.fromJson(ContentTranslationService
              .applyTranslation(e, translations[e['id'].toString()])))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> addEvent(EventModel e) async {
    final inserted =
        await _db.from('eventi').insert(e.toJson()).select().single();
    await _translateSafely(
      entityType: 'eventi',
      entityId: inserted['id'].toString(),
    );
  }

  static Future<void> updateEvent(EventModel e) async {
    await _db.from('eventi').update(e.toJson()).eq('id', e.id);
    await _translateSafely(entityType: 'eventi', entityId: e.id);
  }

  /// Solo admin: pubblica un evento importato rimasto in bozza (e lo traduce).
  static Future<void> publishEvent(String id) async {
    await _db
        .from('eventi')
        .update({'stato': 'pubblicato', 'date_da_verificare': false})
        .eq('id', id);
    await _translateSafely(entityType: 'eventi', entityId: id);
  }

  /// Solo admin: avvia subito l'importazione degli eventi dal sito del
  /// Comune (Edge Function import-eventi). Ritorna l'esito.
  static Future<Map<String, dynamic>> runEventsImport() async {
    final res = await _db.functions.invoke('import-eventi');
    final data = res.data;
    return data is Map ? Map<String, dynamic>.from(data) : {};
  }

  /// Solo admin: data dell'ultima importazione automatica (null se mai
  /// avvenuta o se lo script supabase_eventi_import_setup.sql manca).
  static Future<DateTime?> lastEventsImport() async {
    try {
      final row = await _db
          .from('import_eventi_stato')
          .select('ultimo_avvio')
          .eq('id', 1)
          .maybeSingle();
      final v = row?['ultimo_avvio'];
      return v == null ? null : DateTime.tryParse(v.toString())?.toLocal();
    } catch (_) {
      return null;
    }
  }

  static Future<void> deleteEvent(String id) async {
    await _db.from('eventi').delete().eq('id', id);
  }

  // -------------------------------------------------- Itinerari
  // Solo dati reali inseriti dai master su Supabase (niente dati di prova).
  static Future<List<ItinerarioModel>> fetchItinerari({
    String languageCode = 'it',
  }) async {
    try {
      final (originals, translations) = await _cachedRows(
        'itinerari',
        languageCode,
        () => _db.from('itinerari').select().order('created_at'),
      );
      return originals
          .map((e) => ItinerarioModel.fromJson(ContentTranslationService
              .applyTranslation(e, translations[e['id'].toString()])))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Un itinerario per id (null se non esiste più). Con `languageCode` 'it' si
  /// ottiene il testo originale, con le altre lingue quello tradotto.
  static Future<ItinerarioModel?> fetchItinerarioById(
    String id, {
    String languageCode = 'it',
  }) async {
    final all = await fetchItinerari(languageCode: languageCode);
    for (final it in all) {
      if (it.id == id) return it;
    }
    return null;
  }

  static Future<void> addItinerario(ItinerarioModel it) async {
    final inserted =
        await _db.from('itinerari').insert(it.toJson()).select().single();
    await _translateSafely(
      entityType: 'itinerari',
      entityId: inserted['id'].toString(),
    );
  }

  static Future<void> updateItinerario(ItinerarioModel it) async {
    await _db.from('itinerari').update(it.toJson()).eq('id', it.id);
    await _translateSafely(entityType: 'itinerari', entityId: it.id);
  }

  static Future<void> deleteItinerario(String id) async {
    await _db.from('itinerari').delete().eq('id', id);
  }

  /// Itinerari della vetrina della home (massimo 3), scelti dall'admin.
  /// Se non ne è stato scelto nessuno (o la colonna `vetrina_ordine` non
  /// esiste ancora) ripiega sui primi 3 itinerari.
  static Future<List<ItinerarioModel>> fetchItinerariVetrina({
    String languageCode = 'it',
  }) async {
    final all = await fetchItinerari(languageCode: languageCode);
    final chosen = all.where((i) => i.vetrinaOrdine != null).toList()
      ..sort((a, b) => a.vetrinaOrdine!.compareTo(b.vetrinaOrdine!));
    final list = chosen.isNotEmpty ? chosen : all;
    return list.take(3).toList();
  }

  /// Imposta gli itinerari in vetrina, nell'ordine dato (1 = primo).
  /// Passando una lista vuota la vetrina viene svuotata.
  static Future<void> setItinerariVetrina(List<String> orderedIds) async {
    final ids = orderedIds.take(3).toList();
    // Prima libera tutte le posizioni (l'indice è univoco), poi assegna.
    await _db
        .from('itinerari')
        .update({'vetrina_ordine': null}).not('vetrina_ordine', 'is', null);
    for (var i = 0; i < ids.length; i++) {
      await _db
          .from('itinerari')
          .update({'vetrina_ordine': i + 1}).eq('id', ids[i]);
    }
  }

  // -------------------------------------------------- Storia di Gubbio


  // -------------------------------------------------- Copia sul telefono
  // L'ultima lista scaricata (righe + traduzioni) resta salvata sul telefono.
  // Se la rete non risponde entro 10 secondi (poco segnale in centro storico,
  // modalità aereo) l'app propone la modalità offline: vedi
  // OfflineModeService.

  static const _cachePrefix = 'cache_v1';

  static Future<(List<Map<String, dynamic>>, Map<String, Map<String, dynamic>>)>
      _cachedRows(
    String entityType,
    String languageCode,
    Future<dynamic> Function() query, {
    String? cacheKey,
  }) async {
    final key = '$_cachePrefix:${cacheKey ?? entityType}:$languageCode';
    final offline = OfflineModeService.instance;

    // In modalità offline si apre subito la copia salvata (se c'è).
    if (offline.isOffline) {
      final cached = await _readCache(key);
      if (cached != null) {
        offline.usedCopyFrom(cached.$3);
        return (cached.$1, cached.$2);
      }
    }

    while (true) {
      final cached = await _readCache(key);
      try {
        // Con una copia salvata si aspetta al massimo 10 secondi, poi si
        // propone la modalità offline; senza copia si aspetta come sempre.
        final pending = query();
        final rows = cached == null
            ? await pending
            : await pending.timeout(OfflineModeService.slowAfter);
        final originals =
            (rows as List).map((e) => Map<String, dynamic>.from(e)).toList();
        final translations =
            await ContentTranslationService.fetchTranslations(
          entityType: entityType,
          entityIds: originals.map((e) => e['id'].toString()).toList(),
          languageCode: languageCode,
        );
        _saveCache(key, originals, translations);
        return (originals, translations);
      } on PostgrestException {
        // Il server ha risposto (con un errore): non è un problema di rete.
        rethrow;
      } catch (e) {
        if (cached == null) {
          // Nessuna rete e nessuna copia salvata: lo si dice, non si mostra
          // un "nessun risultato" che sembrerebbe un elenco vuoto.
          if (_isNetworkError(e) && await offline.askNoSavedData()) continue;
          rethrow;
        }
        debugPrint('$entityType: rete lenta o assente ($e)');
        // "Modalità offline" -> copia salvata; "Riprova" -> un altro tentativo.
        if (await offline.askToGoOffline(cached.$3)) {
          offline.usedCopyFrom(cached.$3);
          return (cached.$1, cached.$2);
        }
      }
    }
  }

  /// Errore di rete (niente connessione, server irraggiungibile, timeout).
  static bool _isNetworkError(Object e) {
    if (e is TimeoutException) return true;
    final t = e.toString();
    return t.contains('SocketException') ||
        t.contains('ClientException') ||
        t.contains('Failed host lookup') ||
        t.contains('Connection') ||
        t.contains('Network is unreachable');
  }

  static Future<void> _saveCache(
    String key,
    List<Map<String, dynamic>> originals,
    Map<String, Map<String, dynamic>> translations,
  ) async {
    try {
      final json = jsonEncode({
        'at': DateTime.now().toIso8601String(),
        'o': originals,
        't': translations,
      });
      if (json.length > 1500000) return; // troppo grande per le preferenze
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, json);
    } catch (_) {
      // La copia è solo un aiuto: se non si salva pazienza.
    }
  }

  /// Copia salvata: righe, traduzioni e quando è stata salvata.
  static Future<
      (
        List<Map<String, dynamic>>,
        Map<String, Map<String, dynamic>>,
        DateTime?
      )?> _readCache(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null) return null;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final originals = (data['o'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final translations = (data['t'] as Map).map((k, v) =>
          MapEntry(k.toString(), Map<String, dynamic>.from(v as Map)));
      final at = DateTime.tryParse(data['at']?.toString() ?? '');
      return (originals, translations, at);
    } catch (_) {
      return null;
    }
  }

  /// Applica le traduzioni e crea i modelli riga per riga: una riga con dati
  /// non validi viene saltata (e segnalata nel log) invece di svuotare tutta
  /// la lista. Se la traduzione di una riga non è valida si riprova con
  /// l'originale italiano.
  static List<T> _parseRows<T>(
    List<Map<String, dynamic>> originals,
    Map<String, Map<String, dynamic>> translations,
    T Function(Map<String, dynamic>) fromJson,
    String table,
  ) {
    final result = <T>[];
    for (final row in originals) {
      final id = row['id'].toString();
      try {
        result.add(fromJson(
            ContentTranslationService.applyTranslation(row, translations[id])));
      } catch (e) {
        debugPrint('$table: traduzione non valida per id=$id ($e)');
        try {
          result.add(fromJson(row));
        } catch (e) {
          debugPrint('$table: riga non valida id=$id ($e)');
        }
      }
    }
    return result;
  }

  static Future<List<StoriaEpoca>> fetchStoriaEpoche({
    String languageCode = 'it',
  }) async {
    try {
      final (originals, translations) = await _cachedRows(
        'storia_epoche',
        languageCode,
        () => _db.from('storia_epoche').select().order('sort_order'),
      );
      return _parseRows(
        originals,
        translations,
        StoriaEpoca.fromJson,
        'storia_epoche',
      );
    } catch (e, st) {
      debugPrint('fetchStoriaEpoche: errore $e\n$st');
      return [];
    }
  }

  static Future<List<StoriaContenuto>> fetchStoriaContenuti({
    String languageCode = 'it',
  }) async {
    try {
      final (originals, translations) = await _cachedRows(
        'storia_contenuti',
        languageCode,
        () => _db.from('storia_contenuti').select().order('sort_order'),
      );
      return _parseRows(
        originals,
        translations,
        StoriaContenuto.fromJson,
        'storia_contenuti',
      );
    } catch (e, st) {
      debugPrint('fetchStoriaContenuti: errore $e\n$st');
      return [];
    }
  }

  /// Contenuti di "Storia di Gubbio" a partire dagli id (es. i collegamenti di una
  /// tappa di itinerario), nell'ordine dato. Gli id di contenuti nel frattempo
  /// eliminati vengono ignorati.
  static Future<List<StoriaContenuto>> fetchStoriaByIds(
    List<String> ids, {
    String languageCode = 'it',
  }) async {
    if (ids.isEmpty) return [];
    final all = await fetchStoriaContenuti(languageCode: languageCode);
    final byId = {for (final c in all) c.id: c};
    return [
      for (final id in ids)
        if (byId[id] != null) byId[id]!,
    ];
  }

  static Future<void> addStoriaEpoca(StoriaEpoca e) async {
    final inserted = await _db
        .from('storia_epoche')
        .insert(e.toJson())
        .select()
        .single();
    await _translateSafely(
      entityType: 'storia_epoche',
      entityId: inserted['id'].toString(),
    );
  }

  static Future<void> updateStoriaEpoca(StoriaEpoca e) async {
    await _db.from('storia_epoche').update(e.toJson()).eq('id', e.id);
    await _translateSafely(entityType: 'storia_epoche', entityId: e.id);
  }

  /// I contenuti dell'epoca eliminata restano salvati (ON DELETE SET NULL),
  /// ma restano senza epoca finché non ne viene assegnata un'altra.
  static Future<void> deleteStoriaEpoca(String id) async {
    await _db.from('storia_epoche').delete().eq('id', id);
  }

  /// Testi della pagina Storia. Se la tabella `storia_pagina` non esiste
  /// ancora (o è vuota) restituisce i testi predefiniti.
  /// UUID con cui si salva la traduzione dei testi della pagina Storia
  /// (la riga è una sola, con id 1; `content_translations` vuole un UUID).
  static const String storiaPaginaTranslationId =
      '00000000-0000-0000-0000-000000000001';

  /// Riga ORIGINALE in italiano di un contenuto, per i form di modifica
  /// dell'admin. I form vanno sempre aperti con l'italiano: se si usasse il
  /// modello già tradotto (app in inglese, francese o tedesco), salvando si
  /// sovrascriverebbe l'italiano con la traduzione. Se la lettura non riesce
  /// restituisce null (chi chiama usa il modello che ha già).
  static Future<T?> fetchOriginal<T>(
    String table,
    String id,
    T Function(Map<String, dynamic>) fromJson,
  ) async {
    try {
      final row = await _db.from(table).select().eq('id', id).maybeSingle();
      return row == null ? null : fromJson(Map<String, dynamic>.from(row));
    } catch (e) {
      debugPrint('fetchOriginal($table, $id): $e');
      return null;
    }
  }

  static Future<StoriaIntro> fetchStoriaIntro({
    String languageCode = 'it',
  }) async {
    try {
      final row = await _db
          .from('storia_pagina')
          .select()
          .eq('id', 1)
          .maybeSingle();
      if (row == null) return const StoriaIntro();
      final translations = await ContentTranslationService.fetchTranslations(
        entityType: 'storia_pagina',
        entityIds: [storiaPaginaTranslationId],
        languageCode: languageCode,
      );
      return StoriaIntro.fromJson(ContentTranslationService.applyTranslation(
        Map<String, dynamic>.from(row),
        translations[storiaPaginaTranslationId],
      ));
    } catch (_) {
      return const StoriaIntro();
    }
  }

  static Future<void> saveStoriaIntro({
    required String titolo,
    required String sottotitolo,
    required String testo,
    String? imageUrl,
  }) async {
    await _db.from('storia_pagina').upsert({
      'id': 1,
      'titolo': titolo,
      'sottotitolo': sottotitolo,
      'testo': testo,
      'image_url': imageUrl,
    });
    await _translateSafely(
      entityType: 'storia_pagina',
      entityId: storiaPaginaTranslationId,
    );
  }

  static Future<void> addStoriaContenuto(StoriaContenuto c) async {
    final inserted = await _db
        .from('storia_contenuti')
        .insert(c.toJson())
        .select()
        .single();
    await _translateSafely(
      entityType: 'storia_contenuti',
      entityId: inserted['id'].toString(),
    );
  }

  static Future<void> updateStoriaContenuto(StoriaContenuto c) async {
    await _db.from('storia_contenuti').update(c.toJson()).eq('id', c.id);
    await _translateSafely(entityType: 'storia_contenuti', entityId: c.id);
  }

  static Future<void> deleteStoriaContenuto(String id) async {
    await _db.from('storia_contenuti').delete().eq('id', id);
  }

  // -------------------------------------------------- Immagini
  /// Carica un'immagine sul bucket Storage e restituisce l'URL pubblico.
  static Future<String> uploadImage(
    Uint8List bytes, {
    required String folder,
    required String fileName,
  }) async {
    final ext = fileName.contains('.') ? fileName.split('.').last : 'jpg';
    final path =
        '$folder/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _db.storage.from(imageBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: 'image/$ext',
            upsert: true,
          ),
        );
    return _db.storage.from(imageBucket).getPublicUrl(path);
  }
}
