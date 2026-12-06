import 'package:flutter/material.dart';

import '../pages/admin/admin_widgets.dart';
import '../services/activity_service.dart';
import '../theme/app_colors.dart';

/// Campi "Email del locale" e "Nome e cognome del titolare" nei moduli
/// degli admin: se l'email è compilata, dopo il salvataggio parte
/// un'email di benvenuto da info@visitgubbio.eu (una volta sola per
/// attività e indirizzo).
class WelcomeEmailController {
  final email = TextEditingController();
  final owner = TextEditingController();

  bool get hasEmail => email.text.trim().isNotEmpty;

  void dispose() {
    email.dispose();
    owner.dispose();
  }

  /// Manda l'email (se c'è) e restituisce il messaggio da mostrare, oppure
  /// null se non c'era niente da mandare.
  Future<String?> sendIfNeeded(String table, String id) async {
    if (!hasEmail) return null;
    final to = email.text.trim();
    try {
      final sent = await ActivityService.sendWelcome(
        table: table,
        id: id,
        email: to,
        owner: owner.text,
      );
      return sent
          ? 'Email di benvenuto inviata a $to'
          : 'Email di benvenuto già inviata in passato a $to';
    } catch (e) {
      return 'Scheda salvata, ma email non inviata: '
          '${e.toString().replaceFirst('Exception: ', '')}';
    }
  }
}

class WelcomeEmailFields extends StatelessWidget {
  final WelcomeEmailController controller;

  const WelcomeEmailFields({super.key, required this.controller});

  static final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF0F5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.mark_email_read_outlined,
                  color: AppColors.bluNotte, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Email di benvenuto (facoltativa)',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.bluNotte,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            "Se inserisci l'email del locale, al salvataggio gli mandiamo "
            "da info@visitgubbio.eu un messaggio che lo avvisa che è "
            "nell'app e come può gestire la scheda. Non compare nell'app.",
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: controller.email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: adminInputDecoration('Email del locale',
                icon: Icons.alternate_email),
            validator: (v) {
              final t = v?.trim() ?? '';
              if (t.isEmpty) return null;
              return _emailRe.hasMatch(t) ? null : 'Email non valida';
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: controller.owner,
            textCapitalization: TextCapitalization.words,
            decoration: adminInputDecoration(
                'Titolare (nome e cognome)',
                icon: Icons.person_outline),
          ),
        ],
      ),
    );
  }
}

/// Finestra per gli admin, dalla scheda di un locale già inserito:
/// "Invia email di benvenuto" (la stessa che parte quando lo si inserisce).
Future<void> showWelcomeEmailDialog(
  BuildContext context, {
  required String table,
  required String id,
  required String name,
}) async {
  final c = WelcomeEmailController();
  final formKey = GlobalKey<FormState>();
  final last = await ActivityService.lastWelcome(table, id);
  if (!context.mounted) return;
  var sending = false;
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Email di benvenuto'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Mandiamo a $name, da info@visitgubbio.eu, l'email che lo "
                  "avvisa che è nell'app e come può gestire la scheda.",
                  style: const TextStyle(
                      fontSize: 13.5, height: 1.4, color: AppColors.textMuted),
                ),
                if (last != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Già inviata a ${last.email} il '
                    '${last.date.day.toString().padLeft(2, '0')}/'
                    '${last.date.month.toString().padLeft(2, '0')}/'
                    '${last.date.year}.',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.bluNotte,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                TextFormField(
                  controller: c.email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: adminInputDecoration('Email del locale',
                      icon: Icons.alternate_email),
                  validator: (v) {
                    final t = v?.trim() ?? '';
                    if (t.isEmpty) return "Inserisci l'email";
                    return WelcomeEmailFields._emailRe.hasMatch(t)
                        ? null
                        : 'Email non valida';
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: c.owner,
                  textCapitalization: TextCapitalization.words,
                  decoration: adminInputDecoration('Titolare (nome e cognome)',
                      icon: Icons.person_outline),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: sending ? null : () => Navigator.pop(ctx),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: sending
                ? null
                : () async {
                    if (!formKey.currentState!.validate()) return;
                    setState(() => sending = true);
                    final msg = await c.sendIfNeeded(table, id);
                    if (ctx.mounted) Navigator.pop(ctx, msg);
                  },
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.rossoGubbio),
            child: sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Invia'),
          ),
        ],
      ),
    ),
  );
  c.dispose();
  if (result != null && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(result)));
  }
}
