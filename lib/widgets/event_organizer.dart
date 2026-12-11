import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../pages/bar_detail_page.dart';
import '../pages/hotel_detail_page.dart';
import '../pages/luogo_detail_page.dart';
import '../pages/restaurant_detail_page.dart';
import '../services/content_service.dart';
import '../services/language_service.dart';
import '../theme/app_colors.dart';
import 'error_snack.dart';

/// "Organizzato da [locale]": riquadro degli eventi proposti da un locale.
/// Toccandolo si apre la scheda del locale nell'app.
class EventOrganizerTile extends StatefulWidget {
  /// 'ristoranti', 'bar', 'hotel' o 'luoghi'.
  final String table;
  final String id;
  final String name;

  /// In anteprima (modulo del titolare) non si apre nulla.
  final bool preview;

  const EventOrganizerTile({
    super.key,
    required this.table,
    required this.id,
    required this.name,
    this.preview = false,
  });

  @override
  State<EventOrganizerTile> createState() => _EventOrganizerTileState();
}

class _EventOrganizerTileState extends State<EventOrganizerTile> {
  bool _opening = false;

  Future<Widget?> _page(String lang) async {
    switch (widget.table) {
      case 'ristoranti':
        final l = await ContentService.fetchRestaurants(languageCode: lang);
        final r = l.where((e) => e.id == widget.id).firstOrNull;
        return r == null ? null : RestaurantDetailPage(restaurant: r);
      case 'bar':
        final l = await ContentService.fetchBars(languageCode: lang);
        final b = l.where((e) => e.id == widget.id).firstOrNull;
        return b == null ? null : BarDetailPage(bar: b);
      case 'hotel':
        final l = await ContentService.fetchHotels(languageCode: lang);
        final h = l.where((e) => e.id == widget.id).firstOrNull;
        return h == null ? null : HotelDetailPage(hotel: h);
      case 'luoghi':
        final l = await ContentService.fetchLuoghi(languageCode: lang);
        final x = l.where((e) => e.id == widget.id).firstOrNull;
        return x == null ? null : LuogoDetailPage(luogo: x);
    }
    return null;
  }

  Future<void> _open() async {
    if (widget.preview || _opening) return;
    setState(() => _opening = true);
    final lang = context.read<LanguageService>().currentLanguageCode;
    try {
      final page = await _page(lang);
      if (!mounted) return;
      if (page != null) {
        await Navigator.push(
            context, MaterialPageRoute(builder: (_) => page));
      }
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(
        context.watch<LanguageService>().currentLanguageCode);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: const Key('eventOrganizer'),
        onTap: _open,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.grigioChiaro),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.rossoGubbio.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.storefront_rounded,
                    color: AppColors.rossoGubbio, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.t('eventOrganizedBy'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.bluNotte,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l.t('eventOpenPlace'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.rossoGubbio,
                      ),
                    ),
                  ],
                ),
              ),
              _opening
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppColors.rossoGubbio),
                    )
                  : const Icon(Icons.arrow_forward_ios,
                      size: 15, color: AppColors.tortora),
            ],
          ),
        ),
      ),
    );
  }
}
