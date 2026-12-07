import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../pages/activity_edit_page.dart';
import '../pages/claim_request_page.dart';
import '../services/activity_service.dart';
import '../services/auth_service.dart';
import '../services/language_service.dart';
import '../theme/app_colors.dart';
import 'guest_account_sheet.dart';
import 'welcome_email_fields.dart';

AppLocalizations _l(BuildContext context) =>
    AppLocalizations.of(context.watch<LanguageService>().currentLanguageCode);

/// "Menu e foto" / "Listino e foto" / "Galleria": fino a 6 foto sotto la
/// descrizione. Se l'attività non ha foto non mostra nulla.
class ActivityGallerySection extends StatelessWidget {
  final String mapKind;
  final String id;

  const ActivityGallerySection({
    super.key,
    required this.mapKind,
    required this.id,
  });

  @override
  Widget build(BuildContext context) {
    final table = ActivityService.tableFor(mapKind);
    if (table == null) return const SizedBox.shrink();
    final l = _l(context);
    return FutureBuilder<ActivityStatus>(
      future: ActivityService.cached(table, id),
      builder: (context, snap) {
        final photos = snap.data?.gallery ?? const <GalleryPhoto>[];
        if (photos.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.t(ActivityService.sectionKey(mapKind)),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.bluNotte,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 132,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: photos.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, i) => GestureDetector(
                    key: Key('galleryThumb$i'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        fullscreenDialog: true,
                        builder: (_) =>
                            GalleryViewerPage(photos: photos, initial: i),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.network(
                        photos[i].thumb,
                        width: 104,
                        height: 132,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 104,
                          color: AppColors.grigioChiaro,
                          child: const Icon(Icons.image_not_supported_outlined,
                              color: AppColors.textMuted),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Foto a schermo intero: si scorre con il dito e si ingrandisce
/// (utile per leggere un menu o un listino).
class GalleryViewerPage extends StatefulWidget {
  final List<GalleryPhoto> photos;
  final int initial;

  const GalleryViewerPage({
    super.key,
    required this.photos,
    this.initial = 0,
  });

  @override
  State<GalleryViewerPage> createState() => _GalleryViewerPageState();
}

class _GalleryViewerPageState extends State<GalleryViewerPage> {
  late final PageController _page = PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = _l(context);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          l.fmt('photoOf', {
            'i': '${_index + 1}',
            'n': '${widget.photos.length}',
          }),
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: PageView.builder(
        controller: _page,
        itemCount: widget.photos.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, i) => InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: Center(
            child: Image.network(
              widget.photos[i].url,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, p) => p == null
                  ? child
                  : const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// In fondo alla scheda: "Sei il titolare? Gestisci questa attività",
/// lo stato della richiesta o, per chi la gestisce, "Modifica la scheda".
class ActivityOwnerTile extends StatefulWidget {
  final String mapKind;
  final String id;
  final String name;

  const ActivityOwnerTile({
    super.key,
    required this.mapKind,
    required this.id,
    required this.name,
  });

  @override
  State<ActivityOwnerTile> createState() => _ActivityOwnerTileState();
}

class _ActivityOwnerTileState extends State<ActivityOwnerTile> {
  String? get _table => ActivityService.tableFor(widget.mapKind);

  void _reload() {
    final t = _table;
    if (t == null) return;
    ActivityService.invalidate(t, widget.id);
    setState(() {});
  }

  Future<void> _openClaim() async {
    final auth = context.read<AuthService>();
    if (auth.currentUser == null) {
      showGuestAccountSheet(context);
      return;
    }
    final sent = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ClaimRequestPage(
          table: _table!,
          id: widget.id,
          name: widget.name,
        ),
      ),
    );
    if (sent == true) _reload();
  }

  Future<void> _openEdit(ActivityStatus st, {required bool asAdmin}) async {
    final row = st.row;
    if (row == null) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ActivityEditPage(
          table: _table!,
          id: widget.id,
          mapKind: widget.mapKind,
          row: row,
          pending: st.myPendingEdit,
          asAdmin: asAdmin,
        ),
      ),
    );
    if (saved == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final table = _table;
    if (table == null) return const SizedBox.shrink();
    final l = _l(context);
    final isAdmin = context.watch<AuthService>().isAdmin;
    return FutureBuilder<ActivityStatus>(
      future: ActivityService.cached(table, widget.id),
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final st = snap.data!;
        final claim = st.myClaim;
        final children = <Widget>[];

        if (st.isOwner) {
          final pending = st.myPendingEdit;
          children.add(_box(
            icon: Icons.verified_rounded,
            title: l.t('ownerTitle'),
            text: pending == null
                ? null
                : l.fmt('ownerPending', {
                    'date': _date(pending.autoPublishAt),
                  }),
            action: FilledButton.icon(
              key: const Key('ownerEditButton'),
              onPressed: () => _openEdit(st, asAdmin: false),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(l.t('ownerEdit')),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.rossoGubbio,
              ),
            ),
          ));
        } else if (claim != null && claim.isPending) {
          children.add(_box(
            icon: Icons.hourglass_top_rounded,
            title: l.t('claimTitle'),
            text: l.t('claimPending'),
          ));
        } else {
          children.add(ClaimBanner(
            title: l.t('claimBannerTitle'),
            text: l.t('claimBannerText'),
            button: l.t('claimBannerButton'),
            onTap: _openClaim,
          ));
        }

        if (isAdmin && st.row != null) {
          children.add(const SizedBox(height: 8));
          children.add(Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _openEdit(st, asAdmin: true),
              icon: const Icon(Icons.photo_library_outlined, size: 19),
              label: Text(l.t('adminActivityEdit')),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.rossoGubbio,
                padding: EdgeInsets.zero,
              ),
            ),
          ));
          children.add(Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('adminWelcomeEmail'),
              onPressed: () => showWelcomeEmailDialog(
                context,
                table: table,
                id: widget.id,
                name: widget.name,
              ),
              icon: const Icon(Icons.mark_email_read_outlined, size: 19),
              label: const Text('Invia email di benvenuto (admin)'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.rossoGubbio,
                padding: EdgeInsets.zero,
              ),
            ),
          ));
        }

        return Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        );
      },
    );
  }

  String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

  Widget _box({
    required IconData icon,
    required String title,
    String? text,
    Widget? action,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.grigioChiaro),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.rossoGubbio, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.bluNotte,
                  ),
                ),
              ),
            ],
          ),
          if (text != null) ...[
            const SizedBox(height: 8),
            Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                height: 1.45,
                color: AppColors.textMuted,
              ),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: 12),
            action,
          ],
        ],
      ),
    );
  }
}

/// Banner "È il tuo locale?" in fondo alla scheda: invita il titolare a
/// chiedere la gestione.
class ClaimBanner extends StatelessWidget {
  final String title;
  final String text;
  final String button;
  final VoidCallback onTap;

  const ClaimBanner({
    required this.title,
    required this.text,
    required this.button,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF162B3D), Color(0xFF2F4A63)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF162B3D).withValues(alpha: 0.18),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.storefront_rounded,
                    color: Colors.white, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            text,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 14,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            // Pulsante costruito a mano: cresce in altezza con il testo
            // (caratteri grandi su iPhone) invece di tagliarlo.
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                key: const Key('claimButton'),
                onTap: onTap,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.verified_outlined,
                            size: 19, color: AppColors.rossoGubbio),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            button,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                              color: AppColors.rossoGubbio,
                            ),
                          ),
                        ),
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
}
