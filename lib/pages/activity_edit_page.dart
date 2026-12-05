import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/activity_service.dart';
import '../services/language_service.dart';
import '../services/translation_service.dart';
import '../theme/app_colors.dart';
import '../widgets/error_snack.dart';
import '../widgets/premium_scaffold.dart';
import 'admin/admin_widgets.dart';

/// Modifica della scheda da parte di chi la gestisce (titolare approvato)
/// o di un admin. Il titolare invia le modifiche in revisione; l'admin
/// salva subito. Posizione sulla mappa, categoria e voto della redazione
/// non si cambiano da qui.
class ActivityEditPage extends StatefulWidget {
  final String table;
  final String id;
  final String mapKind;

  /// Riga originale (italiano) letta da Supabase.
  final Map<String, dynamic> row;

  /// Modifica del titolare ancora in revisione: il modulo riparte da lì.
  final ActivityEdit? pending;
  final bool asAdmin;

  const ActivityEditPage({
    super.key,
    required this.table,
    required this.id,
    required this.mapKind,
    required this.row,
    this.pending,
    this.asAdmin = false,
  });

  @override
  State<ActivityEditPage> createState() => _ActivityEditPageState();
}

class _ActivityEditPageState extends State<ActivityEditPage> {
  final _form = GlobalKey<FormState>();
  late final Map<String, dynamic> _start;
  late final TextEditingController _name, _desc, _address, _phone, _site, _tags;
  String? _cover;
  late List<GalleryPhoto> _gallery;
  bool _busy = false;
  String? _busyText;

  @override
  void initState() {
    super.initState();
    // Si parte dalla scheda pubblicata, con sopra le modifiche ancora in
    // revisione (così il titolare non le perde riaprendo il modulo).
    _start = {...widget.row, ...?widget.pending?.data};
    String v(String k) => (_start[k] ?? '').toString();
    _name = TextEditingController(text: v('nome'));
    _desc = TextEditingController(text: v('descrizione'));
    _address = TextEditingController(text: v('indirizzo'));
    _phone = TextEditingController(text: v('telefono'));
    _site = TextEditingController(text: v('sito_web'));
    _tags = TextEditingController(
      text: ((_start['tags'] as List?) ?? const []).join(', '),
    );
    _cover = _start['image_url'] as String?;
    _gallery = ActivityService.parseGallery(_start['galleria']);
  }

  @override
  void dispose() {
    for (final c in [_name, _desc, _address, _phone, _site, _tags]) {
      c.dispose();
    }
    super.dispose();
  }

  AppLocalizations get _l =>
      AppLocalizations.of(context.read<LanguageService>().currentLanguageCode);

  Future<XFile?> _pick() => ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 78,
        maxWidth: 1600,
        maxHeight: 1600,
      );

  Future<void> _pickCover() async {
    final file = await _pick();
    if (file == null) return;
    setState(() {
      _busy = true;
      _busyText = _l.t('editUploading');
    });
    try {
      final bytes = await file.readAsBytes();
      final p = await ActivityService.uploadPhoto(bytes,
          asAdmin: widget.asAdmin);
      setState(() => _cover = p.url);
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addPhoto() async {
    if (_gallery.length >= ActivityService.maxPhotos) return;
    final file = await _pick();
    if (file == null) return;
    setState(() {
      _busy = true;
      _busyText = _l.t('editUploading');
    });
    try {
      final bytes = await file.readAsBytes();
      final p = await ActivityService.uploadPhoto(bytes,
          asAdmin: widget.asAdmin);
      setState(() => _gallery = [..._gallery, p]);
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removePhoto(int i) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_l.t('editRemovePhoto')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(_l.cancel)),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(_l.t('editRemove'),
                  style: const TextStyle(color: Color(0xFFB71C1C)))),
        ],
      ),
    );
    if (ok == true) setState(() => _gallery = [..._gallery]..removeAt(i));
  }

  /// Solo i campi cambiati rispetto alla scheda pubblicata.
  Map<String, dynamic> _changes() {
    String? orNull(String s) => s.trim().isEmpty ? null : s.trim();
    final now = <String, dynamic>{
      'nome': _name.text.trim(),
      'descrizione': _desc.text.trim(),
      'indirizzo': _address.text.trim(),
      'telefono': orNull(_phone.text),
      'sito_web': orNull(_site.text),
      'tags': _tags.text
          .split(',')
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList(),
      'image_url': _cover,
      'galleria': _gallery.map((p) => p.toJson()).toList(),
    };
    final row = widget.row;
    bool same(String k) {
      final a = now[k];
      final b = k == 'galleria'
          ? ActivityService.parseGallery(row[k]).map((p) => p.toJson()).toList()
          : row[k];
      if (a is List || b is List) {
        return '${a ?? const []}' == '${b ?? const []}';
      }
      return (a ?? '').toString().trim() == (b ?? '').toString().trim();
    }

    return {
      for (final k in now.keys)
        if (!same(k)) k: now[k],
    };
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final changes = _changes();
    // Il titolare può reinviare anche senza cambiare nulla rispetto alla
    // sua proposta in revisione, ma non una proposta vuota.
    if (changes.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_l.t('editNoChanges'))));
      return;
    }
    setState(() {
      _busy = true;
      _busyText = null;
    });
    try {
      if (widget.asAdmin) {
        await ActivityService.adminSave(widget.table, widget.id, changes);
        await TranslationService.translateEntity(
          entityType: widget.table,
          entityId: widget.id,
        );
      } else {
        await ActivityService.proposeEdit(
          table: widget.table,
          id: widget.id,
          data: changes,
        );
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(_l.t(widget.asAdmin ? 'editSaved' : 'editSent')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showErrorSnackBar(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(
        context.watch<LanguageService>().currentLanguageCode);
    final section = l.t(ActivityService.sectionKey(widget.mapKind));
    return Scaffold(
      backgroundColor: AppColors.avorio,
      body: Stack(
        children: [
          Column(
            children: [
              PremiumHeader(title: l.t('editTitle')),
              Expanded(
                child: Form(
                  key: _form,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                    children: [
                      if (!widget.asAdmin) _note(l),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _name,
                        maxLength: 120,
                        decoration: adminInputDecoration(l.t('editName')),
                        validator: (v) => (v ?? '').trim().length < 2
                            ? l.t('editRequired')
                            : null,
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _desc,
                        minLines: 4,
                        maxLines: 12,
                        maxLength: 3000,
                        textCapitalization: TextCapitalization.sentences,
                        decoration:
                            adminInputDecoration(l.t('editDescription'))
                                .copyWith(alignLabelWithHint: true),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _address,
                        maxLength: 200,
                        decoration: adminInputDecoration(l.t('editAddress'),
                            icon: Icons.place_outlined),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        decoration: adminInputDecoration(l.t('editPhone'),
                            icon: Icons.phone_outlined),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          return t.isEmpty ||
                                  RegExp(r'^[+0-9 ()./-]{5,30}$').hasMatch(t)
                              ? null
                              : l.t('editInvalidPhone');
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _site,
                        keyboardType: TextInputType.url,
                        maxLength: 300,
                        decoration: adminInputDecoration(l.t('editWebsite'),
                            icon: Icons.language),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _tags,
                        decoration: adminInputDecoration(l.t('editTags'),
                            icon: Icons.sell_outlined),
                      ),
                      const SizedBox(height: 22),
                      _title(l.t('editCover')),
                      const SizedBox(height: 10),
                      GestureDetector(
                        onTap: _busy ? null : _pickCover,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            height: 170,
                            color: Colors.white,
                            child: _cover == null
                                ? const Center(
                                    child: Icon(Icons.add_a_photo_outlined,
                                        size: 40, color: AppColors.tortora))
                                : Stack(fit: StackFit.expand, children: [
                                    Image.network(_cover!, fit: BoxFit.cover),
                                    const Positioned(
                                      right: 10,
                                      top: 10,
                                      child: CircleAvatar(
                                        radius: 18,
                                        backgroundColor: Colors.black54,
                                        child: Icon(Icons.edit,
                                            color: Colors.white, size: 18),
                                      ),
                                    ),
                                  ]),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      _title(section),
                      const SizedBox(height: 4),
                      Text(
                        l.fmt('editGalleryHelp',
                            {'n': '${ActivityService.maxPhotos}'}),
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 12),
                      GridView.count(
                        crossAxisCount: 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 0.8,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          for (var i = 0; i < _gallery.length; i++)
                            GestureDetector(
                              onTap: () => _removePhoto(i),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Stack(fit: StackFit.expand, children: [
                                  Image.network(_gallery[i].thumb,
                                      fit: BoxFit.cover),
                                  const Positioned(
                                    right: 6,
                                    top: 6,
                                    child: CircleAvatar(
                                      radius: 13,
                                      backgroundColor: Colors.black54,
                                      child: Icon(Icons.close,
                                          color: Colors.white, size: 16),
                                    ),
                                  ),
                                ]),
                              ),
                            ),
                          if (_gallery.length < ActivityService.maxPhotos)
                            InkWell(
                              key: const Key('galleryAdd'),
                              onTap: _busy ? null : _addPhoto,
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border:
                                      Border.all(color: AppColors.grigioChiaro),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.add_photo_alternate_outlined,
                                        color: AppColors.rossoGubbio, size: 30),
                                    const SizedBox(height: 6),
                                    Text(l.t('editAddPhoto'),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.bluNotte)),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          key: const Key('activitySave'),
                          onPressed: _busy ? null : _save,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.rossoGubbio,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(
                            l.t(widget.asAdmin ? 'editSave' : 'editSend'),
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_busy)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black26,
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(
                              color: AppColors.rossoGubbio),
                          if (_busyText != null) ...[
                            const SizedBox(width: 16),
                            Text(_busyText!),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _title(String t) => Text(
        t,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: AppColors.bluNotte,
        ),
      );

  Widget _note(AppLocalizations l) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.grigioChiaro),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.t('editReviewNote'),
                style: const TextStyle(
                    fontSize: 13.5, height: 1.45, color: AppColors.bluNotte)),
            const SizedBox(height: 10),
            Text(l.t('editRulesTitle'),
                style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.rossoGubbio)),
            const SizedBox(height: 4),
            Text(l.t('editRules'),
                style: const TextStyle(
                    fontSize: 13, height: 1.45, color: AppColors.textMuted)),
          ],
        ),
      );
}
