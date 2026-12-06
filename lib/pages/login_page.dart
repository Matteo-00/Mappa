import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/auth_service.dart';
import '../services/language_service.dart';
import '../services/saved_login_service.dart';
import '../l10n/app_localizations.dart';
import 'home_landing_page.dart';
import 'register_page.dart';
import 'forgot_password_page.dart';
import '../widgets/privacy_policy_link.dart';

/// Schermata di Login con stile Visit Gubbio
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;

  /// Casella "Ricorda password": se attiva, email e password restano salvate
  /// (in modo sicuro) sul telefono e al prossimo accesso sono già compilate.
  bool _rememberMe = false;

  @override
  void initState() {
    super.initState();
    _loadSavedLogin();
  }

  Future<void> _loadSavedLogin() async {
    final saved = await SavedLoginService.load();
    if (saved == null || !mounted) return;
    setState(() {
      _emailController.text = saved.email;
      _passwordController.text = saved.password;
      _rememberMe = true;
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _syncLanguageMetadata(SupabaseClient supabase) async {
    try {
      await supabase.auth.updateUser(
        UserAttributes(
          data: {'lang': context.read<LanguageService>().currentLanguageCode},
        ),
      );
    } catch (_) {
      // Non essenziale: se fallisce l'accesso prosegue comunque.
    }
  }

  /// Entra senza account: si vede tutto, ma niente recensioni.
  void _continueAsGuest() {
    context.read<AuthService>().continueAsGuest();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const HomeLandingPage()),
    );
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final supabase = Supabase.instance.client;
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    try {
      // Login con Supabase Auth
      await supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );

      final user = supabase.auth.currentUser;
      if (user == null) {
        throw 'Login fallito';
      }

      // Ricorda (o dimentica) le credenziali secondo la casella spuntata.
      if (_rememberMe) {
        await SavedLoginService.save(email, password);
      } else {
        await SavedLoginService.clear();
      }
      // Dice ad Android/Google che il login è andato bene: può proporre di
      // salvare la password nel gestore password del telefono.
      TextInput.finishAutofillContext(shouldSave: true);

      // Recupera dati utente dalla tabella utenti
      final userData = await supabase
          .from('utenti')
          .select()
          .eq('id', user.id)
          .single();

      if (!mounted) return;

      // Aggiorna AuthService con i dati utente
      final authService = context.read<AuthService>();
      authService.loginWithSupabase(userData);

      // Tiene aggiornata la lingua dell'utente su Supabase: serve a mandargli le
      // email (conferma, recupero password) nella lingua scelta.
      _syncLanguageMetadata(supabase);

      // Naviga alla home
      if (!mounted) return;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeLandingPage()),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);

      // Gestione errori specifici
      final langService = context.read<LanguageService>();
      final l10n = AppLocalizations.of(langService.currentLanguageCode);
      String errorMessage = l10n.loginError;

      final errorString = e.toString().toLowerCase();
      if (errorString.contains('invalid') && (errorString.contains('email') || errorString.contains('password') || errorString.contains('credentials'))) {
        errorMessage = l10n.invalidCredentials;
      } else if (errorString.contains('429') || errorString.contains('too many')) {
        errorMessage = l10n.tooManyAttempts;
      } else if (errorString.contains('email not confirmed')) {
        errorMessage = l10n.emailNotConfirmed;
      } else if (errorString.contains('network') || errorString.contains('connection')) {
        errorMessage = l10n.connectionError;
      } else if (errorString.contains('user not found')) {
        errorMessage = l10n.userNotFound;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red[700],
          behavior: SnackBarBehavior.floating,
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
final double contentHeight = size.height - padding.top - padding.bottom;

    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF),
      // La tastiera restringe l'area visibile del body (comportamento standard)
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                // Tocca fuori dai campi = chiude la tastiera
                behavior: HitTestBehavior.opaque,
                onTap: () => FocusScope.of(context).unfocus(),
                child: SingleChildScrollView(
                  // Trascinando la pagina la tastiera si chiude
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: SizedBox(
                    height: contentHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 16,
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Logo
                              SizedBox(
                                width: 400,
                                height: 400,
                                child: Image.asset(
                                  'assets/geo/logo.png',
                                  fit: BoxFit.contain,
                                ),
                              ),
                              const SizedBox(height: 16),
                              AutofillGroup(
                                child: Form(
                                key: _formKey,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    // Campo Email
                                    Container(
                                      constraints:
                                          const BoxConstraints(maxWidth: 400),
                                      child: TextFormField(
                                        controller: _emailController,
                                        autofillHints: const [
                                          AutofillHints.username,
                                          AutofillHints.email,
                                        ],
                                        keyboardType:
                                            TextInputType.emailAddress,
                                        cursorColor: Colors.black,
                                        textInputAction: TextInputAction.next,
                                        scrollPadding:
                                            const EdgeInsets.only(bottom: 40),
                                        decoration: InputDecoration(
                                          labelText: l10n.email,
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

                                    // Campo Password
                                    Container(
                                      constraints:
                                          const BoxConstraints(maxWidth: 400),
                                      child: TextFormField(
                                        controller: _passwordController,
                                        autofillHints: const [
                                          AutofillHints.password,
                                        ],
                                        obscureText: _obscurePassword,
                                        cursorColor: Colors.black,
                                        textInputAction: TextInputAction.done,
                                        scrollPadding:
                                            const EdgeInsets.only(bottom: 40),
                                        onFieldSubmitted: (_) {
                                          if (!_isLoading) _handleLogin();
                                        },
                                        decoration: InputDecoration(
                                          labelText: l10n.password,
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
                                            Icons.lock_outline,
                                            color: Colors.grey[600],
                                          ),
                                          suffixIcon: IconButton(
                                            icon: Icon(
                                              _obscurePassword
                                                  ? Icons.visibility_outlined
                                                  : Icons
                                                      .visibility_off_outlined,
                                              color: Colors.grey[600],
                                            ),
                                            onPressed: () {
                                              setState(() {
                                                _obscurePassword =
                                                    !_obscurePassword;
                                              });
                                            },
                                          ),
                                        ),
                                        validator: (value) {
                                          if (value == null || value.isEmpty) {
                                            return l10n.enterPassword;
                                          }
                                          return null;
                                        },
                                      ),
                                    ),

                                    const SizedBox(height: 8),

                                    // Ricorda password
                                    Container(
                                      constraints:
                                          const BoxConstraints(maxWidth: 400),
                                      alignment: Alignment.centerLeft,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: () => setState(
                                            () => _rememberMe = !_rememberMe),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 4, horizontal: 2),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              SizedBox(
                                                width: 24,
                                                height: 24,
                                                child: Checkbox(
                                                  value: _rememberMe,
                                                  activeColor:
                                                      const Color(0xFFB13B2E),
                                                  materialTapTargetSize:
                                                      MaterialTapTargetSize
                                                          .shrinkWrap,
                                                  onChanged: (v) => setState(
                                                      () => _rememberMe =
                                                          v ?? false),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                l10n.t('rememberPassword'),
                                                style: const TextStyle(
                                                  fontSize: 14.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFF162B3D),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),

                                    const SizedBox(height: 8),

                                    // Password dimenticata
                                    Container(
                                      constraints:
                                          const BoxConstraints(maxWidth: 400),
                                      alignment: Alignment.center,
                                      child: TextButton(
                                        onPressed: () {
                                          Navigator.of(context).push(
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  const ForgotPasswordPage(),
                                            ),
                                          );
                                        },
                                        child: Text(
                                          l10n.forgotPassword,
                                          style: const TextStyle(
                                            color: Color(0xFFB13B2E),
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ),

                                    const SizedBox(height: 24),

                                    // Pulsante Login
                                    Container(
                                      constraints:
                                          const BoxConstraints(maxWidth: 400),
                                      width: double.infinity,
                                      height: 56,
                                      child: ElevatedButton(
                                        onPressed:
                                            _isLoading ? null : _handleLogin,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xFFB13B2E),
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          shadowColor: const Color(0xFFB13B2E)
                                              .withValues(alpha: 0.3),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                        ),
                                        child: _isLoading
                                            ? const SizedBox(
                                                width: 24,
                                                height: 24,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  valueColor:
                                                      AlwaysStoppedAnimation<
                                                          Color>(Colors.white),
                                                ),
                                              )
                                            : Text(
                                                l10n.login,
                                                style: const TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600,
                                                  letterSpacing: 0.5,
                                                ),
                                              ),
                                      ),
                                    ),

                                    const SizedBox(height: 32),

                                    // Divider
                                    Container(
                                      constraints:
                                          const BoxConstraints(maxWidth: 400),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Divider(
                                              color: const Color(0xFFE5E1DB),
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 16,
                                            ),
                                            child: Text(
                                              'o',
                                              style: TextStyle(
                                                color: Colors.grey[600],
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            child: Divider(
                                              color: const Color(0xFFE5E1DB),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                    const SizedBox(height: 24),

                                    // Accesso senza account (ospite)
                                    Container(
                                      constraints:
                                          const BoxConstraints(maxWidth: 400),
                                      width: double.infinity,
                                      height: 52,
                                      child: ElevatedButton.icon(
                                        key: const Key('loginGuest'),
                                        onPressed: _isLoading
                                            ? null
                                            : _continueAsGuest,
                                        icon: const Icon(
                                          Icons.explore_outlined,
                                          size: 21,
                                        ),
                                        label: Text(
                                          l10n.t('guestContinue'),
                                          style: const TextStyle(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: 0.3,
                                          ),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xFF3E5A72),
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Container(
                                      constraints:
                                          const BoxConstraints(maxWidth: 400),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEAF0F5),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Icon(
                                            Icons.info_outline_rounded,
                                            size: 18,
                                            color: Color(0xFF3E5A72),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              l10n.t('guestLoginNote'),
                                              style: const TextStyle(
                                                color: Color(0xFF3E5A72),
                                                fontSize: 13,
                                                height: 1.4,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                    const SizedBox(height: 26),

                                    // Link registrazione
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          l10n.noAccount + ' ',
                                          style: TextStyle(
                                            color: Colors.grey[700],
                                            fontSize: 14,
                                          ),
                                        ),
                                        GestureDetector(
                                          onTap: () {
                                            Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    const RegisterPage(),
                                              ),
                                            );
                                          },
                                          child: Text(
                                            l10n.register,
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
                                  ],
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
              ),
            ),

            // Selettore lingua in alto a destra
            Positioned(
              top: 16,
              right: 16,
              child: Container(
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
                  color: Colors.white,
                  offset: const Offset(0, 40),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  itemBuilder: (BuildContext context) => [
                    PopupMenuItem(
                      value: 'it',
                      child: Row(
                        children: [
                          Text(
                            '🇮🇹',
                            style: TextStyle(fontSize: 20),
                          ),
                          const SizedBox(width: 12),
                          const Text('Italiano'),
                          if (langService.currentLanguageCode == 'it') ...[
                            const SizedBox(width: 8),
                            const Icon(Icons.check, size: 16, color: Color(0xFFB13B2E)),
                          ],
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'en',
                      child: Row(
                        children: [
                          Text(
                            '🇬🇧',
                            style: TextStyle(fontSize: 20),
                          ),
                          const SizedBox(width: 12),
                          const Text('English'),
                          if (langService.currentLanguageCode == 'en') ...[
                            const SizedBox(width: 8),
                            const Icon(Icons.check, size: 16, color: Color(0xFFB13B2E)),
                          ],
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'de',
                      child: Row(
                        children: [
                          Text(
                            '🇩🇪',
                            style: TextStyle(fontSize: 20),
                          ),
                          const SizedBox(width: 12),
                          const Text('Deutsch'),
                          if (langService.currentLanguageCode == 'de') ...[
                            const SizedBox(width: 8),
                            const Icon(Icons.check, size: 16, color: Color(0xFFB13B2E)),
                          ],
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'fr',
                      child: Row(
                        children: [
                          Text(
                            '🇫🇷',
                            style: TextStyle(fontSize: 20),
                          ),
                          const SizedBox(width: 12),
                          const Text('Français'),
                          if (langService.currentLanguageCode == 'fr') ...[
                            const SizedBox(width: 8),
                            const Icon(Icons.check, size: 16, color: Color(0xFFB13B2E)),
                          ],
                        ],
                      ),
                    ),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
            ),
          ],
        ),
      ),
    );
  }
}
