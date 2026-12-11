import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/activity_service.dart';
import '../services/language_service.dart';
import '../theme/app_colors.dart';
import '../widgets/error_snack.dart';
import '../widgets/premium_scaffold.dart';
import 'admin/admin_widgets.dart';

/// "Proponi un evento": il titolare di un'attività (gestione approvata)
/// inserisce un evento del suo locale. Lo controlliamo noi: se non
/// decidiamo entro 3 giorni si pubblica da solo. Una volta pubblicato è un
/// evento come gli altri (calendario, condivisione, mappa) con in più
/// "Organizzato da [locale]".
class EventProposalPage extends StatefulWidget {
  final String table;
  final String id;

  /// Riga del locale (nome, indirizzo e posizione di partenza).
  final Map<String, dynamic> row;

  const EventProposalPage({
    super.key,
    required this.table,
    required this.id,
    required this.row,
  });

  @override
  State<EventProposalPage> createState() => _EventProposalPageState();
}

class _EventProposalPageState extends State<EventProposalPage> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _desc = TextEditingController();
  late final TextEditingController _place;
  String? _image;
  DateTime? _start;
  DateTime? _end;
  bool _busy = false;
  bool _tried = false;

  String get _name => (widget.row['nome'] ?? '').toString();

  @override
  void initState() {
    super.initState();
    final address = (widget.row['indirizzo'] ?? '').toString().trim();
    _place = TextEditingController(
        text: address.isEmpty ? _name : '$_name, $address');
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _place.dispose();
    super.dispose();
  }

  AppLocalizations get _l =>
      AppLocalizations.of(context.read<LanguageService>().currentLanguageCode);

  Future<void> _pickImage() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (file == null) return;
    setState(() => _busy = true);
    try {
      final p = await ActivityService.uploadPhoto(await file.readAsBytes(),
          asAdmin: false);
      setState(() => _image = p.url);
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<DateTime?> _pickDateTime(DateTime? current, DateTime first) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: current ?? (first.isAfter(now) ? first : now),
      firstDate: DateTime(first.year, first.month, first.day),
      lastDate: now.add(const Duration(days: 730)),
    );
    if (d == null || !mounted) return null;
    final t = await showTimePicker(
      context: context,
      initialTime: current != null
          ? TimeOfDay.fromDateTime(current)
          : const TimeOfDay(hour: 21, minute: 0),
    );
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  Future<void> _pickStart() async {
    final v = await _pickDateTime(_start, DateTime.now());
    if (v == null) return;
    setState(() {
      _start = v;
      // Fine proposta: 3 ore dopo (si può cambiare).
      if (_end == null || !_end!.isAfter(v)) {
        _end = v.add(const Duration(hours: 3));
      }
    });
  }

  Future<void> _pickEnd() async {
    final v = await _pickDateTime(_end, _start ?? DateTime.now());
    if (v != null) setState(() => _end = v);
  }

  String _fmt(DateTime? d) {
    if (d == null) return _l.t('evPropChoose');
    final days = _l.list('weekdaysFull');
    final months = _l.list('monthsFull');
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    final day = days[d.weekday - 1];
    final dayCap = day.isEmpty ? day : day[0].toUpperCase() + day.substring(1);
    return '$dayCap ${d.day} ${months[d.month - 1]} · $hh:$mm';
  }

  Future<void> _send() async {
    setState(() => _tried = true);
    final okForm = _form.currentState!.validate();
    if (!okForm || _image == null || _start == null || _end == null) return;
    if (!_end!.isAfter(_start!)) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_l.t('evPropEndBeforeStart'))));
      return;
    }
    setState(() => _busy = true);
    try {
      await ActivityService.proposeEvent(
        table: widget.table,
        id: widget.id,
        title: _title.text.trim(),
        description: _desc.text.trim(),
        place: _place.text.trim(),
        lat: (widget.row['latitudine'] as num?)?.toDouble() ?? 43.3519,
        lng: (widget.row['longitudine'] as num?)?.toDouble() ?? 12.5773,
        start: _start!,
        end: _end!,
        imageUrl: _image!,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.event_available_rounded,
              color: Color(0xFF2E7D32), size: 36),
          content: Text(_l.t('evPropSent'), textAlign: TextAlign.center),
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
    final missingPhoto = _tried && _image == null;
    return Scaffold(
      backgroundColor: AppColors.avorio,
      body: Stack(
        children: [
          Column(
            children: [
              PremiumHeader(title: l.t('evPropTitle')),
              Expanded(
                child: Form(
                  key: _form,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                    children: [
                      Text(
                        l.fmt('evPropIntro', {'name': _name}),
                        style: const TextStyle(
                            fontSize: 14.5,
                            height: 1.5,
                            color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 18),
                      _label(l.t('evPropPhoto')),
                      const SizedBox(height: 8),
                      GestureDetector(
                        key: const Key('evPropPhoto'),
                        onTap: _busy ? null : _pickImage,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            height: 190,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(
                                color: missingPhoto
                                    ? const Color(0xFFB71C1C)
                                    : AppColors.grigioChiaro,
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: _image == null
                                ? Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.add_a_photo_outlined,
                                          size: 40,
                                          color: AppColors.rossoGubbio),
                                      const SizedBox(height: 8),
                                      Text(l.t('evPropPhotoHint'),
                                          style: const TextStyle(
                                              fontSize: 13.5,
                                              color: AppColors.textMuted)),
                                    ],
                                  )
                                : Stack(fit: StackFit.expand, children: [
                                    Image.network(_image!, fit: BoxFit.cover),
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
                      if (missingPhoto)
                        Padding(
                          padding: const EdgeInsets.only(top: 6, left: 4),
                          child: Text(l.t('evPropPhotoMissing'),
                              style: const TextStyle(
                                  fontSize: 12.5, color: Color(0xFFB71C1C))),
                        ),
                      const SizedBox(height: 18),
                      TextFormField(
                        key: const Key('evPropName'),
                        controller: _title,
                        maxLength: 120,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: adminInputDecoration(l.t('evPropName'),
                            icon: Icons.celebration_outlined),
                        validator: (v) => (v ?? '').trim().length < 3
                            ? l.t('editRequired')
                            : null,
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const Key('evPropDesc'),
                        controller: _desc,
                        minLines: 4,
                        maxLines: 10,
                        maxLength: 3000,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: adminInputDecoration(l.t('evPropDesc'))
                            .copyWith(alignLabelWithHint: true),
                        validator: (v) => (v ?? '').trim().length < 20
                            ? l.t('evPropDescShort')
                            : null,
                      ),
                      const SizedBox(height: 8),
                      _dateTile(Icons.play_circle_outline, l.t('evPropStart'),
                          _start, _pickStart),
                      const SizedBox(height: 10),
                      _dateTile(Icons.stop_circle_outlined, l.t('evPropEnd'),
                          _end, _pickEnd),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _place,
                        maxLength: 200,
                        decoration: adminInputDecoration(l.t('evPropPlace'),
                            icon: Icons.place_outlined),
                        validator: (v) => (v ?? '').trim().length < 3
                            ? l.t('editRequired')
                            : null,
                      ),
                      Text(
                        l.t('evPropPlaceHelp'),
                        style: const TextStyle(
                            fontSize: 12.5, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 22),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.grigioChiaro),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.schedule_rounded,
                                color: AppColors.rossoGubbio, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                l.t('evPropReview'),
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    height: 1.45,
                                    color: AppColors.bluNotte),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          key: const Key('evPropSend'),
                          onPressed: _busy ? null : _send,
                          icon: const Icon(Icons.send_rounded, size: 19),
                          label: Text(l.t('evPropSend'),
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700)),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.rossoGubbio,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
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
            const Positioned.fill(
              child: ColoredBox(
                color: Colors.black26,
                child: Center(
                  child: CircularProgressIndicator(
                      color: AppColors.rossoGubbio),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _label(String t) => Text(
        t,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.bluNotte,
        ),
      );

  Widget _dateTile(
      IconData icon, String label, DateTime? value, VoidCallback onTap) {
    final missing = _tried && value == null;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: _busy ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: missing ? const Color(0xFFB71C1C) : const Color(0xFFE5E1DB),
            ),
          ),
          child: Row(
            children: [
              Icon(icon, color: AppColors.rossoGubbio),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: const TextStyle(
                            fontSize: 12.5, color: AppColors.textMuted)),
                    const SizedBox(height: 2),
                    Text(
                      _fmt(value),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: value == null
                            ? AppColors.textMuted
                            : AppColors.bluNotte,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.edit_calendar_outlined,
                  size: 20, color: AppColors.tortora),
            ],
          ),
        ),
      ),
    );
  }
}
