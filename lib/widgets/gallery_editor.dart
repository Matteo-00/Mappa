import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/activity_service.dart';
import '../theme/app_colors.dart';
import 'error_snack.dart';

/// Foto della sezione "Menu e foto" / "Listino e foto" / "Galleria" dentro i
/// moduli di modifica degli admin (ristoranti, bar, hotel, agriturismi,
/// botteghe, sport). Si aggiungono (fino a [ActivityService.maxPhotos]) e
/// si tolgono; il modulo le salva con [GalleryEditorController.saveIfChanged].
class GalleryEditorController {
  /// Colonna della scheda: 'galleria' (foto del locale) o 'menu'.
  final String column;
  GalleryEditorController({this.column = 'galleria'});

  int get max => column == 'menu' ? ActivityService.maxMenu : ActivityService.maxPhotos;
  List<GalleryPhoto> photos = [];
  bool _loaded = false;
  bool _changed = false;

  bool get changed => _loaded && _changed;

  /// Salva le foto solo se sono cambiate (dopo il salvataggio della scheda).
  Future<void> saveIfChanged(String table, String id) async {
    if (!changed) return;
    await ActivityService.adminSave(table, id, {
      column: photos.map((p) => p.toJson()).toList(),
    });
    ActivityService.invalidate(table, id);
  }
}

class GalleryEditorField extends StatefulWidget {
  /// Tabella della scheda ('ristoranti', 'bar', 'hotel', 'luoghi').
  final String table;

  /// Id della scheda, null quando la si sta creando.
  final String? id;

  /// "Menu e foto", "Listino e foto" o "Galleria".
  final String title;
  final GalleryEditorController controller;

  const GalleryEditorField({
    super.key,
    required this.table,
    required this.id,
    required this.title,
    required this.controller,
  });

  @override
  State<GalleryEditorField> createState() => _GalleryEditorFieldState();
}

class _GalleryEditorFieldState extends State<GalleryEditorField> {
  bool _loading = true;
  bool _uploading = false;

  GalleryEditorController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.id;
    if (id == null) {
      setState(() => _loading = false);
      return;
    }
    final st = await ActivityService.load(widget.table, id);
    if (!mounted) return;
    setState(() {
      _c.photos = [...(_c.column == 'menu' ? st.menu : st.gallery)];
      _c._loaded = st.row != null;
      _loading = false;
    });
  }

  Future<void> _add() async {
    if (_c.photos.length >= _c.max) return;
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 78,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final bytes = await file.readAsBytes();
      final p = await ActivityService.uploadPhoto(bytes, asAdmin: true);
      setState(() {
        _c.photos = [..._c.photos, p];
        _c._changed = true;
      });
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _remove(int i) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Togliere questa foto?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annulla')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Togli',
                  style: TextStyle(color: Color(0xFFB71C1C)))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _c.photos = [..._c.photos]..removeAt(i);
      _c._changed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final header = Text(
      widget.title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: AppColors.bluNotte,
      ),
    );
    if (widget.id == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const SizedBox(height: 6),
          const Text(
            'Salva prima la scheda, poi riaprila con la matita per aggiungere le foto.',
            style: TextStyle(fontSize: 13, color: AppColors.textMuted),
          ),
        ],
      );
    }
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: CircularProgressIndicator(color: AppColors.rossoGubbio),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        const SizedBox(height: 4),
        Text(
          'Massimo ${_c.max} foto. Tocca una foto per toglierla.',
          style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 3,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.8,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < _c.photos.length; i++)
              GestureDetector(
                onTap: () => _remove(i),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(fit: StackFit.expand, children: [
                    Image.network(_c.photos[i].thumb, fit: BoxFit.cover),
                    const Positioned(
                      right: 6,
                      top: 6,
                      child: CircleAvatar(
                        radius: 13,
                        backgroundColor: Colors.black54,
                        child: Icon(Icons.close, color: Colors.white, size: 16),
                      ),
                    ),
                  ]),
                ),
              ),
            if (_c.photos.length < _c.max)
              InkWell(
                onTap: _uploading ? null : _add,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.grigioChiaro),
                  ),
                  child: Center(
                    child: _uploading
                        ? const CircularProgressIndicator(
                            color: AppColors.rossoGubbio)
                        : const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_photo_alternate_outlined,
                                  color: AppColors.rossoGubbio, size: 30),
                              SizedBox(height: 6),
                              Text('Aggiungi foto',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.bluNotte)),
                            ],
                          ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
