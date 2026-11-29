import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../pages/login_page.dart';
import '../pages/register_page.dart';
import '../services/auth_service.dart';
import '../services/language_service.dart';
import '../theme/app_colors.dart';

/// Pannellino per chi usa l'app come ospite e tocca una funzione che richiede
/// l'account (es. scrivere o segnalare una recensione): spiega in breve il
/// perché e offre di accedere o di creare un account.
Future<void> showGuestAccountSheet(BuildContext context) {
  final l = AppLocalizations.of(
    context.read<LanguageService>().currentLanguageCode,
  );
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.avorio,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.tortora,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 22),
            const Icon(
              Icons.lock_outline_rounded,
              size: 34,
              color: AppColors.rossoGubbio,
            ),
            const SizedBox(height: 12),
            Text(
              l.t('guestSheetTitle'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.bluNotte,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l.t('guestSheetText'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14.5,
                height: 1.5,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 22),
            GuestAccountButtons(onDone: () => Navigator.pop(sheetContext)),
          ],
        ),
      ),
    ),
  );
}

/// "Accedi" e "Crea account": usati nel pannellino e nel profilo ospite.
class GuestAccountButtons extends StatelessWidget {
  final VoidCallback? onDone;

  const GuestAccountButtons({super.key, this.onDone});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(
      context.watch<LanguageService>().currentLanguageCode,
    );
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: () {
              onDone?.call();
              context.read<AuthService>().logout();
              Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const LoginPage()),
                (_) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.rossoGubbio,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(l.login),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton(
            onPressed: () {
              onDone?.call();
              Navigator.of(
                context,
                rootNavigator: true,
              ).push(MaterialPageRoute(builder: (_) => const RegisterPage()));
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.rossoGubbio,
              side: const BorderSide(color: AppColors.rossoGubbio),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(l.t('guestCreateAccount')),
          ),
        ),
      ],
    );
  }
}
