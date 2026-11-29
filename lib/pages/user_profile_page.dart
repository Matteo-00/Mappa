import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../services/language_service.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../widgets/premium_scaffold.dart';
import 'login_page.dart';
import 'favorites_page.dart';
import '../services/favorites_service.dart';
import '../widgets/guest_account_sheet.dart';

/// Schermata profilo utente che mostra le informazioni di registrazione.
class UserProfilePage extends StatelessWidget {
  const UserProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(
        context.watch<LanguageService>().currentLanguageCode);
    final authService = context.watch<AuthService>();
    final user = authService.currentUser;

    if (user == null) {
      return Scaffold(
        backgroundColor: AppColors.avorio,
        body: Column(
          children: [
            PremiumHeader(title: l10n.userNav),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Ospite: cosa può fare e come creare un account.
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.tortora),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.rossoGubbio
                                  .withValues(alpha: 0.08),
                            ),
                            child: const Icon(
                              Icons.person_outline_rounded,
                              size: 32,
                              color: AppColors.rossoGubbio,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            l10n.t('guestProfileTitle'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppColors.bluNotte,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.t('guestProfileText'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14.5,
                              height: 1.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 20),
                          const GuestAccountButtons(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    _buildFavoritesCard(context, l10n),
                    const SizedBox(height: 18),
                    _buildLanguageCard(context, l10n),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.avorio,
      body: Column(
        children: [
          PremiumHeader(title: l10n.userNav),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Avatar + nome
                  Center(
                    child: Column(
                      children: [
                        Container(
                          width: 108,
                          height: 108,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                AppColors.tortora.withValues(alpha: 0.5),
                                AppColors.avorio,
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.bluNotte.withValues(alpha: 0.08),
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Text(
                              _initials(user.nome, user.cognome),
                              style: const TextStyle(
                                fontSize: 40,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'serif',
                                color: AppColors.rossoGubbio,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          user.nomeCompleto,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: AppColors.bluNotte,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          user.email,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Card informazioni personali
                  _buildInfoCard(
                    title: l10n.personalInfoSection,
                    items: [
                      _InfoItem(
                        icon: Icons.badge_outlined,
                        label: l10n.nameLabel,
                        value: user.nome,
                      ),
                      _InfoItem(
                        icon: Icons.badge_outlined,
                        label: l10n.surnameLabel,
                        value: user.cognome,
                      ),
                      _InfoItem(
                        icon: Icons.email_outlined,
                        label: l10n.emailLabel,
                        value: user.email,
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Preferiti salvati con il cuore
                  _buildFavoritesCard(context, l10n),

                  const SizedBox(height: 20),

                  // Lingua dell'app (testi e contenuti si aggiornano subito)
                  _buildLanguageCard(context, l10n),

                  const SizedBox(height: 28),

                  // Logout
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: OutlinedButton.icon(
                      onPressed: () => _handleLogout(context),
                      icon: const Icon(Icons.logout_rounded, size: 20),
                      label: Text(l10n.logoutAccountButton),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.rossoGubbio,
                        side: const BorderSide(color: AppColors.rossoGubbio),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Eliminazione account (richiesto da Play Store/App Store)
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: TextButton.icon(
                      onPressed: () => _handleDeleteAccount(context),
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                      label: Text(l10n.deleteMyAccountButton),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.grey[700],
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _initials(String nome, String cognome) {
    final a = nome.isNotEmpty ? nome[0] : '';
    final b = cognome.isNotEmpty ? cognome[0] : '';
    final res = '$a$b'.toUpperCase();
    return res.isEmpty ? 'U' : res;
  }

  void _handleLogout(BuildContext context) async {
    final authService = context.read<AuthService>();
    await authService.logout();
    if (context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginPage()),
        (route) => false,
      );
    }
  }

  void _handleDeleteAccount(BuildContext context) async {
    final l10n = AppLocalizations.of(
        context.read<LanguageService>().currentLanguageCode);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(l10n.deleteAccountTitle),
        content: Text(l10n.deleteAccountMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              l10n.delete,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final authService = context.read<AuthService>();
    try {
      await authService.deleteAccount();
    } catch (_) {
      // Prosegue comunque con logout/navigazione anche in caso di errore parziale
    }
    if (context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginPage()),
        (route) => false,
      );
    }
  }

  Widget _buildFavoritesCard(BuildContext context, AppLocalizations l10n) {
    return ListenableBuilder(
      listenable: FavoritesService.instance,
      builder: (context, _) {
        final n = FavoritesService.instance.count;
        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FavoritesPage()),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.rossoGubbio.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.favorite_rounded,
                        size: 20, color: AppColors.rossoGubbio),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      l10n.t('favTitle'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.bluNotte,
                      ),
                    ),
                  ),
                  if (n > 0)
                    Text(
                      '$n',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.rossoGubbio,
                      ),
                    ),
                  const SizedBox(width: 6),
                  const Icon(Icons.chevron_right_rounded,
                      color: AppColors.tortora),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLanguageCard(BuildContext context, AppLocalizations l10n) =>
      _LanguageCard(l10n: l10n);

  Widget _buildInfoCard({
    required String title,
    required List<_InfoItem> items,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.bluNotte.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.bluNotte,
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.grigioChiaro),
          ...items.map((item) => _buildInfoRow(item)),
        ],
      ),
    );
  }

  Widget _buildInfoRow(_InfoItem item) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppColors.rossoGubbio.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(item.icon, size: 20, color: AppColors.rossoGubbio),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.label,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.bluNotte,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoItem {
  final IconData icon;
  final String label;
  final String value;

  _InfoItem({
    required this.icon,
    required this.label,
    required this.value,
  });
}

/// Scheda "Lingua": chiusa di base (mostra la lingua attuale); toccandola si
/// apre l'elenco delle lingue.
class _LanguageCard extends StatefulWidget {
  final AppLocalizations l10n;
  const _LanguageCard({required this.l10n});

  @override
  State<_LanguageCard> createState() => _LanguageCardState();
}

class _LanguageCardState extends State<_LanguageCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final languageService = context.watch<LanguageService>();
    final current = languageService.currentLanguageCode;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.bluNotte.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
                child: Row(
                  children: [
                    Text(
                      AppLocalizations.flagFor(current),
                      style: const TextStyle(fontSize: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.l10n.language,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.bluNotte,
                            ),
                          ),
                          Text(
                            AppLocalizations.nameFor(current),
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: const Icon(Icons.keyboard_arrow_down_rounded,
                          color: AppColors.bluNotte),
                    ),
                  ],
                ),
              ),
            ),
            if (_open) ...[
              const Divider(height: 1, color: AppColors.grigioChiaro),
              for (final code in AppLocalizations.supportedCodes)
                InkWell(
                  onTap: () {
                    languageService.setLanguage(code);
                    setState(() => _open = false);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                    child: Row(
                      children: [
                        Text(
                          AppLocalizations.flagFor(code),
                          style: const TextStyle(fontSize: 24),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            AppLocalizations.nameFor(code),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: code == current
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: AppColors.bluNotte,
                            ),
                          ),
                        ),
                        Icon(
                          code == current
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          size: 22,
                          color: code == current
                              ? AppColors.rossoGubbio
                              : AppColors.grigioChiaro,
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}
