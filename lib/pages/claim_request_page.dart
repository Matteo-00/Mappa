import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../services/activity_service.dart';
import '../services/auth_service.dart';
import '../services/language_service.dart';
import '../theme/app_colors.dart';
import '../widgets/error_snack.dart';
import '../widgets/premium_scaffold.dart';
import '../widgets/privacy_policy_link.dart';
import 'admin/admin_widgets.dart';

/// "Gestisci questa attività": il titolare chiede di gestire la scheda.
/// Modulo corto: nome e cognome, telefono (per verificare con una
/// telefonata) e un messaggio di almeno 50 caratteri. L'email è quella
/// dell'account.
class ClaimRequestPage extends StatefulWidget {
  final String table;
  final String id;
  final String name;

  const ClaimRequestPage({
    super.key,
    required this.table,
    required this.id,
    required this.name,
  });

  @override
  State<ClaimRequestPage> createState() => _ClaimRequestPageState();
}

class _ClaimRequestPageState extends State<ClaimRequestPage> {
  static const _minChars = 50;

  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  final _phone = TextEditingController();
  final _message = TextEditingController();
  bool _declared = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final u = context.read<AuthService>().currentUser;
    _name = TextEditingController(
      text: u == null ? '' : '${u.nome} ${u.cognome}'.trim(),
    );
    _message.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _message.dispose();
    super.dispose();
  }

  AppLocalizations get _l =>
      AppLocalizations.of(context.read<LanguageService>().currentLanguageCode);

  Future<void> _send() async {
    if (!_form.currentState!.validate() || !_declared) return;
    setState(() => _sending = true);
    try {
      await ActivityService.requestClaim(
        table: widget.table,
        id: widget.id,
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        message: _message.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_l.t('claimSent'))));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      showErrorSnackBar(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(
        context.watch<LanguageService>().currentLanguageCode);
    final email = context.read<AuthService>().currentUser?.email ?? '';
    final chars = _message.text.trim().length;
    return Scaffold(
      backgroundColor: AppColors.avorio,
      body: Column(
        children: [
          PremiumHeader(title: l.t('claimTitle')),
          Expanded(
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  Text(
                    l.fmt('claimIntro', {'name': widget.name}),
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    key: const Key('claimName'),
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: adminInputDecoration(l.t('claimName'),
                        icon: Icons.person_outline),
                    validator: (v) => (v ?? '').trim().length < 3
                        ? l.t('editRequired')
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    initialValue: email,
                    enabled: false,
                    decoration: adminInputDecoration('Email',
                        icon: Icons.mail_outline),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const Key('claimPhone'),
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: adminInputDecoration(l.t('claimPhone'),
                            icon: Icons.phone_outlined)
                        .copyWith(helperText: l.t('claimPhoneHelp')),
                    validator: (v) => RegExp(r'^[+0-9 ()./-]{6,30}$')
                            .hasMatch((v ?? '').trim())
                        ? null
                        : l.t('editInvalidPhone'),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const Key('claimMessage'),
                    controller: _message,
                    minLines: 5,
                    maxLines: 10,
                    maxLength: 2000,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: adminInputDecoration(l.t('claimMessage'))
                        .copyWith(
                      hintText: l.t('claimMessageHint'),
                      hintMaxLines: 3,
                      alignLabelWithHint: true,
                      helperText: l.fmt('claimMinChars',
                          {'n': '$_minChars', 'c': '$chars'}),
                      helperStyle: TextStyle(
                        color: chars >= _minChars
                            ? const Color(0xFF2E7D32)
                            : AppColors.textMuted,
                      ),
                    ),
                    validator: (v) => (v ?? '').trim().length < _minChars
                        ? l.fmt('claimMinChars',
                            {'n': '$_minChars', 'c': '$chars'})
                        : null,
                  ),
                  const SizedBox(height: 6),
                  CheckboxListTile(
                    key: const Key('claimDeclare'),
                    value: _declared,
                    onChanged: (v) => setState(() => _declared = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    activeColor: AppColors.rossoGubbio,
                    title: Text(
                      l.t('claimDeclare'),
                      style: const TextStyle(fontSize: 13.5, height: 1.4),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => launchUrl(Uri.parse(kPrivacyPolicyUrl),
                          mode: LaunchMode.externalApplication),
                      child: Text(l.privacyPolicy),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      key: const Key('claimSend'),
                      onPressed: _sending || !_declared ? null : _send,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.rossoGubbio,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _sending
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : Text(l.t('claimSend'),
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700)),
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
}
