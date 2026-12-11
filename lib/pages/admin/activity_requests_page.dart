import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/activity_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/error_snack.dart';

/// Schermata admin "Richieste attività": richieste di gestione da approvare
/// (sempre a mano), modifiche dei titolari in revisione (prima e dopo) e
/// gestori attivi (con la possibilità di togliere la gestione).
class ActivityRequestsPage extends StatefulWidget {
  const ActivityRequestsPage({super.key});

  @override
  State<ActivityRequestsPage> createState() => _ActivityRequestsPageState();
}

class _ActivityRequestsPageState extends State<ActivityRequestsPage> {
  List<ActivityClaim> _claims = [];
  List<ActivityEdit> _edits = [];
  List<ActivityClaim> _owners = [];
  List<EventProposal> _events = [];
  bool _loading = true;
  String? _error;

  static const _types = {
    'ristoranti': 'Ristorante',
    'bar': 'Bar',
    'hotel': 'Hotel',
    'luoghi': 'Attività',
  };

  static const _labels = {
    'nome': 'Nome',
    'descrizione': 'Descrizione',
    'indirizzo': 'Indirizzo',
    'telefono': 'Telefono',
    'sito_web': 'Sito web',
    'tags': 'Etichette',
    'image_url': 'Foto principale',
    'galleria': 'Foto del locale',
    'menu': 'Menu / listino prezzi',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await Future.wait([
        ActivityService.fetchClaims(),
        ActivityService.fetchPendingEdits(),
        ActivityService.fetchClaims(pendingOnly: false),
        ActivityService.fetchPendingEvents(),
      ]);
      if (!mounted) return;
      setState(() {
        _claims = r[0] as List<ActivityClaim>;
        _edits = r[1] as List<ActivityEdit>;
        _owners = r[2] as List<ActivityClaim>;
        _events = r[3] as List<EventProposal>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error =
            'Impossibile caricare le richieste. Hai eseguito supabase_gestione_attivita.sql?\n$e';
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      _load();
    } catch (e) {
      if (!mounted) return;
      showErrorSnackBar(context, e);
    }
  }

  /// Rifiuto con un motivo facoltativo (arriva al titolare via email).
  Future<String?> _askReason(String title) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'Motivo (facoltativo, lo riceve via email)',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annulla')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Rifiuta',
                  style: TextStyle(color: Color(0xFFB71C1C)))),
        ],
      ),
    );
    final text = c.text.trim();
    c.dispose();
    return ok == true ? text : null;
  }

  String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: AppColors.avorio,
        appBar: AppBar(
          title: const Text('Richieste attività'),
          backgroundColor: AppColors.avorio,
          bottom: TabBar(
            labelColor: AppColors.rossoGubbio,
            indicatorColor: AppColors.rossoGubbio,
            unselectedLabelColor: AppColors.textMuted,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Richieste (${_claims.length})'),
              Tab(text: 'Modifiche (${_edits.length})'),
              Tab(text: 'Eventi (${_events.length})'),
              Tab(text: 'Gestori (${_owners.length})'),
            ],
          ),
        ),
        body: _loading
            ? const Center(
                child:
                    CircularProgressIndicator(color: AppColors.rossoGubbio))
            : _error != null
                ? Center(
                    child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(_error!, textAlign: TextAlign.center)))
                : TabBarView(children: [
                    _list(_claims.map(_claimCard).toList(),
                        'Nessuna richiesta da controllare.'),
                    _list(_edits.map(_editCard).toList(),
                        'Nessuna modifica da controllare.'),
                    _list(_events.map(_eventCard).toList(),
                        'Nessun evento da controllare.'),
                    _list(_owners.map(_ownerCard).toList(),
                        'Nessuna attività è gestita dai titolari.'),
                  ]),
      ),
    );
  }

  Widget _list(List<Widget> items, String empty) => RefreshIndicator(
        onRefresh: _load,
        child: items.isEmpty
            ? ListView(children: [
                Padding(
                  padding: const EdgeInsets.all(40),
                  child: Text(empty,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textMuted)),
                ),
              ])
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 14),
                itemBuilder: (_, i) => items[i],
              ),
      );

  Widget _card(List<Widget> children) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.grigioChiaro),
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  Widget _head(String type, String name, DateTime when) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${_types[type] ?? type} · ${_date(when)}',
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.rossoGubbio)),
          const SizedBox(height: 4),
          Text(name,
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.bluNotte)),
        ],
      );

  Widget _info(IconData icon, String text, {VoidCallback? onTap}) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Icon(icon, size: 17, color: AppColors.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text,
                  style: TextStyle(
                      fontSize: 14,
                      color: onTap == null
                          ? AppColors.bluNotte
                          : AppColors.rossoGubbio,
                      decoration:
                          onTap == null ? null : TextDecoration.underline)),
            ),
          ]),
        ),
      );

  Widget _actions(VoidCallback onApprove, VoidCallback onReject,
          {String approve = 'Approva'}) =>
      Row(children: [
        Expanded(
          child: OutlinedButton(
            onPressed: onReject,
            style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFB71C1C)),
            child: const Text('Rifiuta'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton(
            onPressed: onApprove,
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2E7D32)),
            child: Text(approve),
          ),
        ),
      ]);

  Widget _claimCard(ActivityClaim c) => _card([
        _head(c.entityType, c.entityName, c.createdAt),
        const SizedBox(height: 10),
        _info(Icons.person_outline, c.name),
        _info(Icons.phone_outlined, c.phone,
            onTap: () => launchUrl(Uri(scheme: 'tel', path: c.phone))),
        _info(Icons.mail_outline, c.email,
            onTap: () => launchUrl(Uri(scheme: 'mailto', path: c.email))),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.avorio,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(c.message,
              style: const TextStyle(fontSize: 14, height: 1.45)),
        ),
        const SizedBox(height: 6),
        const Text(
          'Verifica prima chi è (es. chiamando il numero pubblico del locale). '
          'Le richieste non si approvano mai da sole.',
          style: TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
        const SizedBox(height: 12),
        _actions(
          () => _run(() => ActivityService.decideClaim(c.id, true),
              'Richiesta approvata: ora gestisce ${c.entityName}'),
          () async {
            final reason = await _askReason('Rifiutare la richiesta?');
            if (reason == null) return;
            _run(() => ActivityService.decideClaim(c.id, false, reason: reason),
                'Richiesta rifiutata');
          },
        ),
      ]);

  Widget _editCard(ActivityEdit e) {
    final left = e.autoPublishAt.difference(DateTime.now());
    final auto = left.isNegative
        ? 'Si pubblica da sola alla prossima ora'
        : 'Si pubblica da sola tra ${left.inHours} ore (${_date(e.autoPublishAt)})';
    return _card([
      _head(e.entityType, e.entityName, e.createdAt),
      const SizedBox(height: 4),
      Text(auto,
          style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
      const SizedBox(height: 10),
      for (final k in e.data.keys) _diff(k, e.previous[k], e.data[k]),
      const SizedBox(height: 12),
      _actions(
        () => _run(() => ActivityService.decideEdit(e.id, true),
            'Modifiche pubblicate'),
        () async {
          final reason = await _askReason('Rifiutare le modifiche?');
          if (reason == null) return;
          _run(() => ActivityService.decideEdit(e.id, false, reason: reason),
              'Modifiche rifiutate');
        },
        approve: 'Pubblica',
      ),
    ]);
  }

  Widget _eventCard(EventProposal e) {
    final left = e.autoPublishAt.difference(DateTime.now());
    final auto = left.isNegative
        ? 'Si pubblica da solo alla prossima ora'
        : 'Si pubblica da solo tra ${left.inHours} ore (${_date(e.autoPublishAt)})';
    String when(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} '
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return _card([
      _head(e.entityType, e.entityName, e.createdAt),
      const SizedBox(height: 4),
      Text(auto,
          style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
      const SizedBox(height: 12),
      if ((e.imageUrl ?? '').isNotEmpty)
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(e.imageUrl!,
              height: 170, width: double.infinity, fit: BoxFit.cover),
        ),
      const SizedBox(height: 10),
      Text(e.title,
          style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.bluNotte)),
      const SizedBox(height: 6),
      _info(Icons.schedule_rounded, '${when(e.start)} → ${when(e.end)}'),
      _info(Icons.place_outlined, e.place),
      const SizedBox(height: 8),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.avorio,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(e.description,
            style: const TextStyle(fontSize: 14, height: 1.45)),
      ),
      const SizedBox(height: 12),
      _actions(
        () => _run(() => ActivityService.decideEvent(e.id, true),
            'Evento pubblicato'),
        () async {
          final reason = await _askReason('Rifiutare l\'evento?');
          if (reason == null) return;
          _run(() => ActivityService.decideEvent(e.id, false, reason: reason),
              'Evento rifiutato');
        },
        approve: 'Pubblica',
      ),
    ]);
  }

  Widget _diff(String key, dynamic before, dynamic after) {
    Widget value(dynamic v, Color color) {
      if (key == 'galleria' || key == 'menu') {
        final photos = ActivityService.parseGallery(v);
        if (photos.isEmpty) return Text('—', style: TextStyle(color: color));
        return Wrap(spacing: 6, runSpacing: 6, children: [
          for (final p in photos)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child:
                  Image.network(p.thumb, width: 56, height: 70, fit: BoxFit.cover),
            ),
        ]);
      }
      if (key == 'image_url') {
        if (v == null || '$v'.isEmpty) return Text('—', style: TextStyle(color: color));
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network('$v', height: 80, fit: BoxFit.cover),
        );
      }
      final t = v is List ? v.join(', ') : (v ?? '').toString();
      return Text(t.isEmpty ? '—' : t,
          style: TextStyle(fontSize: 14, height: 1.4, color: color));
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_labels[key] ?? key,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.bluNotte)),
          const SizedBox(height: 4),
          const Text('Prima',
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
          value(before, AppColors.textMuted),
          const SizedBox(height: 6),
          const Text('Dopo',
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF2E7D32))),
          value(after, AppColors.bluNotte),
        ],
      ),
    );
  }

  Widget _ownerCard(ActivityClaim c) => _card([
        _head(c.entityType, c.entityName, c.createdAt),
        const SizedBox(height: 8),
        _info(Icons.person_outline, c.name),
        _info(Icons.phone_outlined, c.phone),
        _info(Icons.mail_outline, c.email),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Togliere la gestione?'),
                  content: Text(
                      '${c.name} non potrà più modificare ${c.entityName}.'),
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
              if (ok == true) {
                _run(() => ActivityService.revokeClaim(c.id),
                    'Gestione tolta');
              }
            },
            icon: const Icon(Icons.block, size: 18),
            label: const Text('Togli la gestione'),
            style:
                TextButton.styleFrom(foregroundColor: const Color(0xFFB71C1C)),
          ),
        ),
      ]);
}
