import 'dart:typed_data';

import '../../widgets/error_snack.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../models/luogo_model.dart';
import '../../models/storia_model.dart';
import '../../services/content_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/rating_icons.dart';
import '../../widgets/gallery_editor.dart';
import '../../widgets/welcome_email_fields.dart';
import '../../services/activity_service.dart';
import 'admin_widgets.dart';
import 'storia_picker_sheet.dart';

/// Form per aggiungere o modificare una chiesa, un museo, un negozio o un
/// parcheggio. Titolo, descrizione, indirizzo, posizione e foto per tutti;
/// in più telefono / sito / tag (non per i parcheggi), le stelle (solo
/// negozi) e i collegamenti a "Storia di Gubbio" (chiese e musei).
class AddLuogoPage extends StatefulWidget {
  final LuogoTipo tipo;

  /// Luogo esistente da modificare (null = nuovo inserimento).
  final LuogoModel? editLuogo;

  const AddLuogoPage({super.key, required this.tipo, this.editLuogo});

  @override
  State<AddLuogoPage> createState() => _AddLuogoPageState();
}

class _AddLuogoPageState extends State<AddLuogoPage> {
  final _formKey = GlobalKey<FormState>();
  final _gallery = GalleryEditorController();
  final _menu = GalleryEditorController(column: 'menu');
  static const _galleryTable = 'luoghi';
  String? get _galleryId => widget.editLuogo?.id;
  bool get _hasGallery => ActivityService.tableFor(widget.tipo.db) != null;
  String get _galleryTitle => 'Foto del locale';
  String get _menuTitle => widget.tipo.isFood ? 'Menu' : 'Listino prezzi';
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _address = TextEditingController();
  final _welcome = WelcomeEmailController();
  final _phone = TextEditingController();
  final _website = TextEditingController();
  final _linkTitle = TextEditingController();
  final _linkUrl = TextEditingController();
  final _posti = TextEditingController();
  final _tags = TextEditingController();
  final _lat = TextEditingController(text: '43.3519');
  final _lng = TextEditingController(text: '12.5773');
  final _rating = TextEditingController();

  Uint8List? _imageBytes;
  String? _imageName;
  String? _existingImageUrl;
  bool _saving = false;

  List<String> _storiaIds = [];
  List<StoriaContenuto> _storia = [];

  LuogoTipo get _tipo => widget.tipo;
  bool get _isEditing => widget.editLuogo != null;

  /// Nome del tipo al singolare, per titoli e messaggi.
  String get _kindLabel {
    switch (_tipo) {
      case LuogoTipo.chiesa:
        return 'Chiesa';
      case LuogoTipo.museo:
        return 'Museo';
      case LuogoTipo.negozio:
        return 'Bottega';
      case LuogoTipo.sport:
        return 'Impianto sportivo';
      case LuogoTipo.parcheggio:
        return 'Parcheggio';
      case LuogoTipo.agriturismo:
        return 'Agriturismo';
      case LuogoTipo.ascensore:
        return 'Ascensore';
      case LuogoTipo.bagno:
        return 'Bagno pubblico';
      case LuogoTipo.streetfood:
        return 'Street food';
      case LuogoTipo.bnb:
        return 'B&B';
      case LuogoTipo.pub:
        return 'Pub';
      case LuogoTipo.gelateria:
        return 'Gelateria';
      case LuogoTipo.drinkroom:
        return 'Drink room';
      case LuogoTipo.discoteca:
        return 'Discoteca';
    }
  }

  /// "Chiesa aggiunta!" / "Museo aggiunto!"...
  String get _doneMessage {
    final fem = _tipo == LuogoTipo.chiesa ||
        _tipo == LuogoTipo.gelateria ||
        _tipo == LuogoTipo.drinkroom ||
        _tipo == LuogoTipo.discoteca;
    final suffix = fem ? 'a' : 'o';
    return _isEditing
        ? '$_kindLabel aggiornat$suffix!'
        : '$_kindLabel aggiunt$suffix!';
  }

  @override
  void initState() {
    super.initState();
    final l = widget.editLuogo;
    if (l != null) {
      _name.text = l.name;
      _description.text = l.description;
      _address.text = l.address;
      _phone.text = l.phoneNumber ?? '';
      _website.text = l.website ?? '';
      _linkTitle.text = l.linkTitle ?? '';
      _linkUrl.text = l.linkUrl ?? '';
      _posti.text = l.posti?.toString() ?? '';
      _tags.text = l.tags.join(', ');
      _lat.text = l.coordinates.latitude.toString();
      _lng.text = l.coordinates.longitude.toString();
      _existingImageUrl = l.imageUrl;
      _rating.text = _formatRating(l.rating);
      _storiaIds = [...l.storiaIds];
    }
    if (_tipo.hasStoria) _loadStoria();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _address.dispose();
    _phone.dispose();
    _welcome.dispose();
    _website.dispose();
    _linkTitle.dispose();
    _posti.dispose();
    _linkUrl.dispose();
    _tags.dispose();
    _lat.dispose();
    _lng.dispose();
    _rating.dispose();
    super.dispose();
  }

  Future<void> _loadStoria() async {
    final all = await ContentService.fetchStoriaContenuti();
    if (!mounted) return;
    setState(() => _storia = all);
  }

  List<String> _parseTags() => _tags.text
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  static String _formatRating(double? rating) {
    if (rating == null) return '';
    return rating == rating.roundToDouble()
        ? rating.toStringAsFixed(0)
        : rating.toStringAsFixed(1);
  }

  double? _parseRating() {
    final value = double.tryParse(_rating.text.trim().replaceAll(',', '.'));
    if (value == null || value <= 0 || value > 5) return null;
    return (value * 10).round() / 10;
  }

  /// Le coordinate servono per mostrare il luogo sulla mappa e calcolare la
  /// distanza: devono essere due numeri validi.
  String? _coordinateError(String? value, double limit) {
    final n = double.tryParse((value ?? '').trim().replaceAll(',', '.'));
    if (n == null || n < -limit || n > limit) {
      return 'Numero non valido (es. 43.3527)';
    }
    return null;
  }

  Future<void> _pickStoria() async {
    if (_storia.isEmpty) {
      await _loadStoria();
      if (_storia.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Non ci sono ancora contenuti nella Storia di Gubbio da collegare.'),
          ),
        );
        return;
      }
    }
    if (!mounted) return;
    final result = await showStoriaPicker(
      context,
      all: _storia,
      selected: _storiaIds,
    );
    if (result != null) setState(() => _storiaIds = result);
  }

  /// Titolo del contenuto storico collegato (se è stato eliminato lo segnala).
  String _storiaTitle(String id) {
    for (final c in _storia) {
      if (c.id == id) return c.title;
    }
    return _storia.isEmpty ? '…' : '(contenuto eliminato)';
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Controlla i campi in rosso e riprova.'),
          backgroundColor: Color(0xFFB71C1C),
        ),
      );
      return;
    }
    setState(() => _saving = true);

    try {
      String? imageUrl = _existingImageUrl;
      if (_imageBytes != null) {
        imageUrl = await ContentService.uploadImage(
          _imageBytes!,
          folder: 'luoghi/${_tipo.db}',
          fileName: _imageName ?? 'foto.jpg',
        );
      }

      final contacts = _tipo.hasContacts;
      final luogo = LuogoModel(
        id: widget.editLuogo?.id ?? '',
        tipo: _tipo,
        name: _name.text.trim(),
        description: _description.text.trim(),
        address: _address.text.trim(),
        coordinates: LatLng(
          double.parse(_lat.text.trim().replaceAll(',', '.')),
          double.parse(_lng.text.trim().replaceAll(',', '.')),
        ),
        imageUrl: imageUrl,
        phoneNumber: contacts && _phone.text.trim().isNotEmpty
            ? _phone.text.trim()
            : null,
        website: contacts && _website.text.trim().isNotEmpty
            ? _website.text.trim()
            : null,
        tags: contacts ? _parseTags() : const [],
        rating: _tipo.hasRating ? _parseRating() : null,
        storiaIds: _tipo.hasStoria ? _storiaIds : const [],
        linkTitle: _tipo == LuogoTipo.parcheggio &&
                _linkTitle.text.trim().isNotEmpty
            ? _linkTitle.text.trim()
            : null,
        linkUrl:
            _tipo == LuogoTipo.parcheggio && _linkUrl.text.trim().isNotEmpty
                ? _linkUrl.text.trim()
                : null,
        posti: _tipo == LuogoTipo.parcheggio
            ? int.tryParse(_posti.text.trim())
            : null,
      );

      String? savedId = _galleryId;
      if (_isEditing) {
        await ContentService.updateLuogo(luogo);
      } else {
        savedId = await ContentService.addLuogo(luogo);
      }

      // Foto (listino / galleria): si salvano solo se cambiate.
      final id = _galleryId;
      if (_hasGallery && id != null && ContentService.isRemoteId(id)) {
        await _gallery.saveIfChanged(_galleryTable, id);
        await _menu.saveIfChanged(_galleryTable, id);
      }

      final welcome = _hasGallery &&
              savedId != null &&
              ContentService.isRemoteId(savedId)
          ? await _welcome.sendIfNeeded(_galleryTable, savedId)
          : null;

      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context, true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(_doneMessage),
          backgroundColor: const Color(0xFF4CAF50),
        ),
      );
      if (welcome != null) {
        messenger.showSnackBar(SnackBar(content: Text(welcome)));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showErrorSnackBar(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.avorio,
      appBar: AppBar(
        title: Text(_isEditing ? 'Modifica $_kindLabel' : 'Aggiungi $_kindLabel'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            ImagePickerField(
              initialImageUrl: _existingImageUrl,
              onChanged: (bytes, name) {
                _imageBytes = bytes;
                _imageName = name;
              },
            ),
            if (_hasGallery) ...[
            const SizedBox(height: 22),
            GalleryEditorField(
              table: _galleryTable,
              id: _galleryId,
              title: _galleryTitle,
              controller: _gallery,
            ),
            const SizedBox(height: 22),
            GalleryEditorField(
              table: _galleryTable,
              id: _galleryId,
              title: _menuTitle,
              controller: _menu,
            ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              decoration: adminInputDecoration('Titolo', icon: _tipo.icon),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Inserisci il titolo' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _description,
              maxLines: 5,
              decoration:
                  adminInputDecoration('Descrizione', icon: Icons.notes),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _address,
              decoration:
                  adminInputDecoration('Indirizzo', icon: Icons.place_outlined),
            ),
            if (_tipo.hasContacts) ...[
              const SizedBox(height: 14),
              TextFormField(
                controller: _tags,
                decoration: adminInputDecoration(
                  'Tag (separati da virgola)',
                  icon: Icons.label_outline,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: adminInputDecoration('Telefono',
                    icon: Icons.phone_outlined),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _website,
                keyboardType: TextInputType.url,
                decoration: adminInputDecoration('Sito web',
                    icon: Icons.language_outlined),
              ),
              if (_hasGallery) ...[
                const SizedBox(height: 14),
                WelcomeEmailFields(controller: _welcome),
              ],
            ],
            if (_tipo == LuogoTipo.parcheggio) ...[
              const SizedBox(height: 14),
              TextFormField(
                controller: _posti,
                keyboardType: TextInputType.number,
                decoration: adminInputDecoration(
                  'Posti auto (facoltativo)',
                  icon: Icons.directions_car_filled_outlined,
                ),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return null;
                  final n = int.tryParse(t);
                  return n == null || n < 0 || n > 100000
                      ? 'Scrivi solo il numero dei posti'
                      : null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _linkTitle,
                decoration: adminInputDecoration(
                  'Titolo del link (facoltativo)',
                  icon: Icons.title,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _linkUrl,
                keyboardType: TextInputType.url,
                decoration: adminInputDecoration(
                  'Link (facoltativo)',
                  icon: Icons.link,
                ),
              ),
            ],
            if (_tipo.hasRating) ...[
              const SizedBox(height: 14),
              Text(
                'Valutazione in stelle',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.bluNotte.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 130,
                    child: TextFormField(
                      controller: _rating,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: adminInputDecoration('Voto su 5')
                          .copyWith(hintText: 'es. 4.3'),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        return _parseRating() == null ? 'Da 0.1 a 5' : null;
                      },
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _rating,
                        builder: (context, _, __) => FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: RatingIcons(
                            rating: _parseRating() ?? 0,
                            size: 24,
                            kind: RatingKind.stelle,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Scrivi un voto da 0 a 5, anche con i decimali. Lascia vuoto per nessuna valutazione.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.bluNotte.withValues(alpha: 0.55),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Text(
              'Posizione (per "Mostra sulla mappa" e la distanza)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.bluNotte.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _lat,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: adminInputDecoration('Latitudine'),
                    validator: (v) => _coordinateError(v, 90),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _lng,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: adminInputDecoration('Longitudine'),
                    validator: (v) => _coordinateError(v, 180),
                  ),
                ),
              ],
            ),
            if (_tipo.hasStoria) ...[
              const SizedBox(height: 20),
              const Text(
                'Momento storico (collegamenti a Storia di Gubbio)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.bluNotte,
                ),
              ),
              const SizedBox(height: 8),
              if (_storiaIds.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final id in _storiaIds)
                      InputChip(
                        label: Text(_storiaTitle(id)),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFFE5E1DB)),
                        labelStyle: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.bluNotte,
                        ),
                        deleteIconColor: AppColors.rossoGubbio,
                        onDeleted: () =>
                            setState(() => _storiaIds.remove(id)),
                      ),
                  ],
                )
              else
                const Text(
                  'Nessun collegamento (facoltativo). Aggiungine uno per portare '
                  'i visitatori direttamente a un pezzo della storia di Gubbio.',
                  style: TextStyle(
                      fontSize: 12, height: 1.4, color: AppColors.textMuted),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _pickStoria,
                icon: const Icon(Icons.add_link),
                label: Text(_storiaIds.isEmpty
                    ? 'Scegli momento storico'
                    : 'Modifica collegamenti'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.rossoGubbio,
                  side: const BorderSide(color: AppColors.rossoGubbio),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
            const SizedBox(height: 24),
            AdminSaveButton(
              loading: _saving,
              onPressed: _save,
              label: _isEditing ? 'SALVA MODIFICHE' : 'SALVA',
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
