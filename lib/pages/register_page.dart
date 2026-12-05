import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/language_service.dart';
import '../l10n/app_localizations.dart';
import 'login_page.dart';
import '../widgets/privacy_policy_link.dart';

/// Schermata di registrazione semplificata
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _nomeController = TextEditingController();
  final _cognomeController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void dispose() {
    _nomeController.dispose();
    _cognomeController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  /// Funzione di registrazione
  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;

    final langService = context.read<LanguageService>();
    final l10n = AppLocalizations.of(langService.currentLanguageCode);

    // Controllo conferma password
    if (_passwordController.text != _confirmPasswordController.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.passwordsDontMatch),
          backgroundColor: const Color(0xFFB71C1C),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    final supabase = Supabase.instance.client;
    final nome = _nomeController.text.trim();
    final cognome = _cognomeController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    try {
      // Registrazione con Supabase Auth (include metadata per il trigger)
      final response = await supabase.auth.signUp(
        email: email,
        password: password,
        // `lang`: lingua scelta nell'app, usata per l'email di conferma e
        // per quelle successive (vedi modello email in supabase_email_templates.md).
        data: {
          'nome': nome,
          'cognome': cognome,
          'lang': langService.currentLanguageCode,
        },
        emailRedirectTo: 'https://visitgubbio.eu/confirm-email.html',
      );

      final user = response.user;
      if (user == null) {
        throw 'Registrazione fallita';
      }

      // Salvataggio dati utente nella tabella utenti (fallback se il trigger non funziona)
      //      try {
      //   await supabase.from('utenti').insert({
      //     'id': user.id,
      //     'nome': nome,
      //     'cognome': cognome,
      //     'email': email,
      //   });

      //   print('UTENTE INSERITO CORRETTAMENTE');
      // } catch (insertError) {
      //   print('ERRORE INSERT UTENTI: $insertError');
      // }

      // if (!mounted) return;

      // // Successo - torna al login
      // ScaffoldMessenger.of(context).showSnackBar(
      //   SnackBar(
      //     content: Text(l10n.registrationSuccess),
      //     backgroundColor: const Color(0xFF4CAF50),
      //   ),
      // );

      // Navigator.of(context).pushReplacement(
      //   MaterialPageRoute(builder: (_) => const LoginPage()),
      // );

      if (!mounted) return;

      setState(() => _isLoading = false);

      // Mostra il messaggio di conferma email
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              const Icon(Icons.email_outlined, color: Color(0xFFB13B2E)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.t('confirmEmailTitle'),
                  style: const TextStyle(
                    color: Color(0xFF162B3D),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            l10n.confirmEmailMessage(email),
            style: const TextStyle(
              color: Color(0xFF8C857D),
              fontSize: 14,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();

                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                );
              },
              child: Text(
                l10n.goToLoginOk,
                style: const TextStyle(
                  color: Color(0xFFB13B2E),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);

      // Gestione errori specifici
      String errorMessage = l10n.registrationError;

      final errorString = e.toString().toLowerCase();
      if (errorString.contains('429') || errorString.contains('too many')) {
        errorMessage = l10n.tooManyAttempts;
      } else if (errorString.contains('email') &&
          errorString.contains('already')) {
        errorMessage = l10n.emailAlreadyInUse;
      } else if (errorString.contains('weak password')) {
        errorMessage = l10n.weakPassword;
      } else if (errorString.contains('invalid email')) {
        errorMessage = l10n.invalidEmail;
      } else if (errorString.contains('sending') ||
          errorString.contains('confirmation email') ||
          errorString.contains('unexpected_failure')) {
        // Mail di conferma non partita (es. dominio di Resend non verificato)
        errorMessage = l10n.t('regEmailSendError');
      } else if (errorString.contains('network') ||
          errorString.contains('connection')) {
        errorMessage = l10n.connectionError;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: const Color(0xFFB71C1C),
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'OK',
            textColor: Colors.white,
            onPressed: () {},
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final langService = context.watch<LanguageService>();
    final l10n = AppLocalizations.of(langService.currentLanguageCode);

    // Altezza "fissa" dell'area contenuto: NON cambia quando si apre la
    // tastiera (size.height non include la tastiera), così il layout e la
    // scala dei testi restano identici. Quando la tastiera si apre, l'area
    // visibile si accorcia e il contenuto scorre automaticamente fino al
    // campo selezionato.
   final size = MediaQuery.sizeOf(context);
final padding = MediaQuery.paddingOf(context);
final double contentHeight =
    size.height - padding.top - padding.bottom - kToolbarHeight;

    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF),
      // La tastiera restringe l'area visibile del body (comportamento standard)
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF424242)),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          // Selettore lingua
          Container(
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: PopupMenuButton<String>(
              initialValue: langService.currentLanguageCode,
              onSelected: (String code) {
                langService.setLanguage(code);
              },
              offset: const Offset(0, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              itemBuilder: (BuildContext context) => [
                PopupMenuItem(
                  value: 'it',
                  child: Row(
                    children: [
                      const Text('🇮🇹', style: TextStyle(fontSize: 20)),
                      const SizedBox(width: 12),
                      const Text('Italiano'),
                      if (langService.currentLanguageCode == 'it') ...[
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.check,
                          size: 16,
                          color: Color(0xFFB13B2E),
                        ),
                      ],
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'en',
                  child: Row(
                    children: [
                      const Text('🇬🇧', style: TextStyle(fontSize: 20)),
                      const SizedBox(width: 12),
                      const Text('English'),
                      if (langService.currentLanguageCode == 'en') ...[
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.check,
                          size: 16,
                          color: Color(0xFFB13B2E),
                        ),
                      ],
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'de',
                  child: Row(
                    children: [
                      const Text('🇩🇪', style: TextStyle(fontSize: 20)),
                      const SizedBox(width: 12),
                      const Text('Deutsch'),
                      if (langService.currentLanguageCode == 'de') ...[
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.check,
                          size: 16,
                          color: Color(0xFFB13B2E),
                        ),
                      ],
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'fr',
                  child: Row(
                    children: [
                      const Text('🇫🇷', style: TextStyle(fontSize: 20)),
                      const SizedBox(width: 12),
                      const Text('Français'),
                      if (langService.currentLanguageCode == 'fr') ...[
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.check,
                          size: 16,
                          color: Color(0xFFB13B2E),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppLocalizations.flagFor(langService.currentLanguageCode),
                      style: const TextStyle(fontSize: 20),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.arrow_drop_down, color: Colors.grey[700]),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: GestureDetector(
          // Tocca fuori dai campi = chiude la tastiera
          behavior: HitTestBehavior.opaque,
          onTap: () => FocusScope.of(context).unfocus(),
          child: SingleChildScrollView(
            // Trascinando la pagina la tastiera si chiude
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: SizedBox(
              height: contentHeight,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 8),
                        // Logo: stessa larghezza del login (400) per mantenere
                        // la stessa scala, ma più basso per far stare tutti i
                        // campi. Regola "height" per ingrandire/rimpicciolire.
                        SizedBox(
                          width: 400,
                          height: 320,
                          child: Image.asset(
                            'assets/geo/logo.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Form(
                          key: _formKey,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              // Nome e Cognome in riga
                              Container(
                                constraints:
                                    const BoxConstraints(maxWidth: 400),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _nomeController,
                                        cursorColor: Colors.black,
                                        textInputAction: TextInputAction.next,
                                        scrollPadding: const EdgeInsets.only(
                                          bottom: 40,
                                        ),
                                        decoration: InputDecoration(
                                          labelText: l10n.firstName,
                                          filled: true,
                                          fillColor: Colors.white,
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            borderSide: BorderSide.none,
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            borderSide: const BorderSide(
                                              color: Color(0xFFE5E1DB),
                                              width: 1,
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            borderSide: const BorderSide(
                                              color: Color(0xFFE5E1DB),
                                              width: 1,
                                            ),
                                          ),
                                          errorBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            borderSide: const BorderSide(
                                              color: Color(0xFFB71C1C),
                                              width: 1,
                                            ),
                                          ),
                                          prefixIcon: Icon(
                                            Icons.person_outline,
                                            color: Colors.grey[600],
                                          ),
                                        ),
                                        validator: (value) {
                                          if (value == null || value.isEmpty) {
                                            return l10n.enterFirstName;
                                          }
                                          return null;
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: TextFormField(
                                        controller: _cognomeController,
                                        cursorColor: Colors.black,
                                        textInputAction: TextInputAction.next,
                                        scrollPadding: const EdgeInsets.only(
                                          bottom: 40,
                                        ),
                                        decoration: InputDecoration(
                                          labelText: l10n.lastName,
                                          filled: true,
                                          fillColor: Colors.white,
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            borderSide: BorderSide.none,
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            borderSide: const BorderSide(
                                              color: Color(0xFFE5E1DB),
                                              width: 1,
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            borderSide: const BorderSide(
                                              color: Color(0xFFE5E1DB),
                                              width: 1,
                                            ),
                                          ),
                                          errorBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            borderSide: const BorderSide(
                                              color: Color(0xFFB71C1C),
                                              width: 1,
                                            ),
                                          ),
                                          prefixIcon: Icon(
                                            Icons.person_outline,
                                            color: Colors.grey[600],
                                          ),
                                        ),
                                        validator: (value) {
                                          if (value == null || value.isEmpty) {
                                            return l10n.enterLastName;
                                          }
                                          return null;
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 16),

                              // Email
                              Container(
                                constraints:
                                    const BoxConstraints(maxWidth: 400),
                                child: TextFormField(
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  cursorColor: Colors.black,
                                  textInputAction: TextInputAction.next,
                                  scrollPadding:
                                      const EdgeInsets.only(bottom: 40),
                                  decoration: InputDecoration(
                                    labelText: l10n.email,
                                    filled: true,
                                    fillColor: Colors.white,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFE5E1DB),
                                        width: 1,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFE5E1DB),
                                        width: 1,
                                      ),
                                    ),
                                    errorBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFB71C1C),
                                        width: 1,
                                      ),
                                    ),
                                    prefixIcon: Icon(
                                      Icons.email_outlined,
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return l10n.enterEmail;
                                    }
                                    if (!value.contains('@')) {
                                      return l10n.invalidEmail;
                                    }
                                    return null;
                                  },
                                ),
                              ),

                              const SizedBox(height: 16),

                              // Password
                              Container(
                                constraints:
                                    const BoxConstraints(maxWidth: 400),
                                child: TextFormField(
                                  controller: _passwordController,
                                  obscureText: _obscurePassword,
                                  cursorColor: Colors.black,
                                  textInputAction: TextInputAction.next,
                                  scrollPadding:
                                      const EdgeInsets.only(bottom: 40),
                                  decoration: InputDecoration(
                                    labelText: l10n.password,
                                    filled: true,
                                    fillColor: Colors.white,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFE5E1DB),
                                        width: 1,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFE5E1DB),
                                        width: 1,
                                      ),
                                    ),
                                    errorBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFB71C1C),
                                        width: 1,
                                      ),
                                    ),
                                    prefixIcon: Icon(
                                      Icons.lock_outline,
                                      color: Colors.grey[600],
                                    ),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                        color: Colors.grey[600],
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _obscurePassword = !_obscurePassword;
                                        });
                                      },
                                    ),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return l10n.enterPassword;
                                    }
                                    if (value.length < 6) {
                                      return l10n.passwordMinLength;
                                    }
                                    return null;
                                  },
                                ),
                              ),

                              const SizedBox(height: 16),

                              // Conferma Password
                              Container(
                                constraints:
                                    const BoxConstraints(maxWidth: 400),
                                child: TextFormField(
                                  controller: _confirmPasswordController,
                                  obscureText: _obscureConfirmPassword,
                                  cursorColor: Colors.black,
                                  textInputAction: TextInputAction.done,
                                  scrollPadding:
                                      const EdgeInsets.only(bottom: 40),
                                  onFieldSubmitted: (_) {
                                    if (!_isLoading) _register();
                                  },
                                  decoration: InputDecoration(
                                    labelText: l10n.confirmPassword,
                                    filled: true,
                                    fillColor: Colors.white,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFE5E1DB),
                                        width: 1,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFE5E1DB),
                                        width: 1,
                                      ),
                                    ),
                                    errorBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFB71C1C),
                                        width: 1,
                                      ),
                                    ),
                                    prefixIcon: Icon(
                                      Icons.lock_outline,
                                      color: Colors.grey[600],
                                    ),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscureConfirmPassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                        color: Colors.grey[600],
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _obscureConfirmPassword =
                                              !_obscureConfirmPassword;
                                        });
                                      },
                                    ),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return l10n.confirmPasswordText;
                                    }
                                    if (value != _passwordController.text) {
                                      return l10n.passwordsDontMatch;
                                    }
                                    return null;
                                  },
                                ),
                              ),

                              const SizedBox(height: 32),

                              // Pulsante Registrati
                              Container(
                                constraints:
                                    const BoxConstraints(maxWidth: 400),
                                width: double.infinity,
                                height: 56,
                                child: ElevatedButton(
                                  onPressed: _isLoading ? null : _register,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFB13B2E),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: _isLoading
                                      ? const SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                              Colors.white,
                                            ),
                                          ),
                                        )
                                      : Text(
                                          l10n.register,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                ),
                              ),

                              const SizedBox(height: 24),

                              // Link per tornare al login
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    l10n.haveAccount + ' ',
                                    style: TextStyle(
                                      color: Colors.grey[700],
                                      fontSize: 14,
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () {
                                      Navigator.of(context).pushReplacement(
                                        MaterialPageRoute(
                                          builder: (_) => const LoginPage(),
                                        ),
                                      );
                                    },
                                    child: Text(
                                      l10n.signIn,
                                      style: const TextStyle(
                                        color: Color(0xFFB13B2E),
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 8),
                              LegalLinksRow(l10n: l10n),
                              const SizedBox(height: 8),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
