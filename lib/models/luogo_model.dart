import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../utils/geo.dart';

/// I tipi di luogo contenuti nella tabella `luoghi`.
enum LuogoTipo {
  chiesa,
  museo,
  negozio,
  sport,
  parcheggio,
  agriturismo,
  ascensore,
  bagno,
  streetfood,
  bnb,
  pub,
  gelateria,
  drinkroom,
  discoteca,
}

extension LuogoTipoInfo on LuogoTipo {
  /// Valore salvato nella colonna `tipo` (e identificativo del punto sulla
  /// mappa, vedi `MapKind`).
  String get db => name;

  static LuogoTipo? parse(String? value) {
    for (final t in LuogoTipo.values) {
      if (t.name == value) return t;
    }
    return null;
  }

  IconData get icon {
    switch (this) {
      case LuogoTipo.chiesa:
        return Icons.church_outlined;
      case LuogoTipo.museo:
        return Icons.museum_outlined;
      case LuogoTipo.negozio:
        return Icons.storefront_outlined;
      case LuogoTipo.sport:
        return Icons.sports_soccer_outlined;
      case LuogoTipo.parcheggio:
        return Icons.local_parking_rounded;
      case LuogoTipo.agriturismo:
        return Icons.cottage_outlined;
      case LuogoTipo.ascensore:
        return Icons.elevator_outlined;
      case LuogoTipo.bagno:
        return Icons.wc_rounded;
      case LuogoTipo.streetfood:
        return Icons.lunch_dining_outlined;
      case LuogoTipo.bnb:
        return Icons.bed_outlined;
      case LuogoTipo.pub:
        return Icons.sports_bar_outlined;
      case LuogoTipo.gelateria:
        return Icons.icecream_outlined;
      case LuogoTipo.drinkroom:
        return Icons.local_bar_outlined;
      case LuogoTipo.discoteca:
        return Icons.nightlife_outlined;
    }
  }

  /// Colore dei punti sulla mappa (e nella legenda).
  Color get color {
    switch (this) {
      case LuogoTipo.chiesa:
        return const Color(0xFF3F51B5);
      case LuogoTipo.museo:
        return const Color(0xFF00897B);
      case LuogoTipo.negozio:
        return const Color(0xFFC2185B);
      case LuogoTipo.sport:
        return const Color(0xFF2E7D32);
      case LuogoTipo.parcheggio:
        return const Color(0xFF546E7A);
      case LuogoTipo.agriturismo:
        return const Color(0xFF7CA82B);
      case LuogoTipo.ascensore:
        return const Color(0xFF6D4C41);
      case LuogoTipo.bagno:
        return const Color(0xFF7B1FA2);
      case LuogoTipo.streetfood:
        return const Color(0xFFEF6C00);
      case LuogoTipo.bnb:
        return const Color(0xFF00695C);
      case LuogoTipo.pub:
        return const Color(0xFF8D5524);
      case LuogoTipo.gelateria:
        return const Color(0xFFE5739D);
      case LuogoTipo.drinkroom:
        return const Color(0xFF6A1B9A);
      case LuogoTipo.discoteca:
        return const Color(0xFF283593);
    }
  }

  /// Tonalità del marker di Google Maps, vicina a [color].
  double get hue {
    switch (this) {
      case LuogoTipo.chiesa:
        return BitmapDescriptor.hueBlue;
      case LuogoTipo.museo:
        return BitmapDescriptor.hueCyan;
      case LuogoTipo.negozio:
        return BitmapDescriptor.hueMagenta;
      case LuogoTipo.sport:
        return BitmapDescriptor.hueGreen;
      case LuogoTipo.parcheggio:
        return BitmapDescriptor.hueAzure;
      case LuogoTipo.agriturismo:
        return 90; // verde-lime, tra giallo e verde
      case LuogoTipo.ascensore:
        return BitmapDescriptor.hueOrange;
      case LuogoTipo.bagno:
        return BitmapDescriptor.hueViolet;
      case LuogoTipo.streetfood:
        return BitmapDescriptor.hueOrange;
      case LuogoTipo.bnb:
        return 170; // verde acqua
      case LuogoTipo.pub:
        return 30; // ambra, come la birra
      case LuogoTipo.gelateria:
        return 330; // rosa
      case LuogoTipo.drinkroom:
        return 285; // viola
      case LuogoTipo.discoteca:
        return 240; // blu notte
    }
  }

  /// Negozi, impianti sportivi, agriturismi, street food, B&B, pub e
  /// gelaterie hanno la valutazione.
  bool get hasRating =>
      this == LuogoTipo.negozio ||
      this == LuogoTipo.sport ||
      this == LuogoTipo.agriturismo ||
      this == LuogoTipo.streetfood ||
      this == LuogoTipo.bnb ||
      this == LuogoTipo.pub ||
      this == LuogoTipo.gelateria ||
      this == LuogoTipo.drinkroom ||
      this == LuogoTipo.discoteca;

  /// Locali di "Dove mangiare" e "Dove bere" (hanno il menu).
  bool get isFood =>
      this == LuogoTipo.streetfood ||
      this == LuogoTipo.pub ||
      this == LuogoTipo.gelateria ||
      this == LuogoTipo.drinkroom;

  /// Chiese e musei si collegano ai contenuti di "Storia di Gubbio".
  bool get hasStoria =>
      this == LuogoTipo.chiesa || this == LuogoTipo.museo;

  /// Le informazioni utili (parcheggi, ascensori e bagni pubblici) non hanno
  /// tag, telefono e sito web.
  bool get hasContacts => !isUsefulInfo;

  /// Voci della sezione "Info utili" del menu.
  bool get isUsefulInfo =>
      this == LuogoTipo.parcheggio ||
      this == LuogoTipo.ascensore ||
      this == LuogoTipo.bagno;

  /// Chiavi di `AppLocalizations`.
  String get navKey => 'nav_$name'; // titolo pagina / voce di menu / chip mappa
  String get kindKey => 'kind_$name'; // nome al singolare (es. "Chiesa")
  String get searchKey => 'search_$name';
  String get emptyKey => 'empty_$name';
  String get deletedKey => 'deleted_$name';
}

/// Una chiesa, un museo, un negozio, un parcheggio, un ascensore o un bagno
/// pubblico.
class LuogoModel {
  final String id;
  final LuogoTipo tipo;
  final String name;
  final String description;
  final String address;
  final LatLng coordinates;
  final String? imageUrl;
  final String? phoneNumber;
  final String? website;
  final List<String> tags;

  /// Valutazione da 1 a 5 (solo negozi).
  final double? rating;

  /// Contenuti di "Storia di Gubbio" collegati (solo chiese e musei).
  final List<String> storiaIds;

  /// Solo parcheggi: titolo e indirizzo di un link facoltativo (es. "Prenota
  /// il posto"). Se mancano entrambi non si vede nulla.
  final String? linkTitle;
  final String? linkUrl;

  /// Solo parcheggi: quanti posti auto ha (inserito a mano dagli admin).
  final int? posti;

  const LuogoModel({
    required this.id,
    required this.tipo,
    required this.name,
    required this.description,
    required this.address,
    required this.coordinates,
    this.imageUrl,
    this.phoneNumber,
    this.website,
    this.tags = const [],
    this.rating,
    this.storiaIds = const [],
    this.linkTitle,
    this.linkUrl,
    this.posti,
  });

  factory LuogoModel.fromJson(Map<String, dynamic> json) {
    return LuogoModel(
      id: json['id'].toString(),
      tipo: LuogoTipoInfo.parse(json['tipo'] as String?) ?? LuogoTipo.chiesa,
      name: (json['nome'] ?? '') as String,
      description: (json['descrizione'] ?? '') as String,
      address: (json['indirizzo'] ?? '') as String,
      coordinates: LatLng(
        (json['latitudine'] as num?)?.toDouble() ?? 43.3519,
        (json['longitudine'] as num?)?.toDouble() ?? 12.5773,
      ),
      imageUrl: json['image_url'] as String?,
      phoneNumber: json['telefono'] as String?,
      website: json['sito_web'] as String?,
      tags:
          (json['tags'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      rating: (json['rating'] as num?)?.toDouble(),
      storiaIds: (json['storia_ids'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      linkTitle: json['link_titolo'] as String?,
      linkUrl: json['link_url'] as String?,
      posti: (json['posti'] as num?)?.toInt(),
    );
  }

  /// Serializza per l'inserimento su Supabase.
  Map<String, dynamic> toJson() {
    return {
      'tipo': tipo.db,
      'nome': name,
      'descrizione': description,
      'indirizzo': address,
      'latitudine': coordinates.latitude,
      'longitudine': coordinates.longitude,
      'image_url': imageUrl,
      'telefono': phoneNumber,
      'sito_web': website,
      'tags': tags,
      'rating': rating,
      'storia_ids': storiaIds,
      // Solo i parcheggi hanno il link (le colonne le crea
      // supabase_parcheggi_link.sql): per gli altri tipi non si scrive nulla.
      if (tipo == LuogoTipo.parcheggio) ...{
        'link_titolo': linkTitle,
        'link_url': linkUrl,
        'posti': posti,
      },
    };
  }

  /// Distanza in metri, in linea d'aria, da una posizione.
  double calculateDistance(LatLng from) => distanceMeters(from, coordinates);
}
