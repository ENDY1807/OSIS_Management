import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/app_settings_service.dart';
import '../services/localization_service.dart';
import '../main.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  final _userC = TextEditingController();
  final _passC = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;
  late AnimationController _anim;
  late Animation<double> _fade;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
    const curve = Cubic(0.22, 1, 0.36, 1);
    _fade = CurvedAnimation(parent: _anim, curve: curve);
    _slide = Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero)
        .animate(CurvedAnimation(parent: _anim, curve: curve));
    _anim.forward();
  }

  @override
  void dispose() {
    _anim.dispose();
    _userC.dispose();
    _passC.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final rawUsername = _userC.text.trim();
    if (rawUsername.isEmpty) {
      setState(() => _error = LocalizationService.tr('err_username_empty'));
      return;
    }
    if (_passC.text.isEmpty) {
      setState(() => _error = LocalizationService.tr('err_password_empty'));
      return;
    }
    setState(() { _loading = true; _error = null; });

    final uname = AuthService.normalizeUsername(rawUsername);
    final lockoutSec = await AuthService.getLockoutRemainingSeconds(uname);
    if (lockoutSec > 0) {
      if (!mounted) return;
      setState(() {
        _error = 'Terlalu banyak percobaan gagal. Coba lagi dalam $lockoutSec detik.';
        _loading = false;
      });
      return;
    }

    final ok = await AuthService.authenticate(uname, _passC.text);
    if (!mounted) return;

    if (ok) {
      await AuthService.saveSession(uname);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (context, anim1, anim2) => const HomeScreen(),
          transitionsBuilder: (context, anim, secondaryAnimation, child) =>
              FadeTransition(opacity: anim, child: child),
          transitionDuration: const Duration(milliseconds: 300),
        ),
      );
    } else {
      setState(() {
        _error = LocalizationService.tr('err_invalid_credentials');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width >= 800;

    final hairline = isDark ? const Color(0xFFEDEDED).withAlpha(20) : const Color(0xFF171717).withAlpha(20);
    final bg = isDark ? const Color(0xFF141415) : const Color(0xFFFAFAFA);
    final cardBg = isDark ? const Color(0xFF19191B) : Colors.white;
    final panelBg = isDark ? const Color(0xFF0F0F10) : const Color(0xFFF4F4F5);
    final primaryText = isDark ? const Color(0xFFEDEDED) : const Color(0xFF171717);
    final secondaryText = isDark ? const Color(0xFFA1A1A6) : const Color(0xFF525252);
    final mutedText = isDark ? const Color(0xFF85858B) : const Color(0xFF737373);

    if (isDesktop) {
      return Scaffold(
        backgroundColor: bg,
        body: SizedBox(
          width: double.infinity,
          height: double.infinity,
          child: Stack(
            children: [
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
              child: FadeTransition(
                opacity: _fade,
                child: SlideTransition(
                  position: _slide,
                  child: Container(
                    width: 840,
                    constraints: const BoxConstraints(minHeight: 480),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: hairline, width: 1),
                      boxShadow: isDark
                          ? null
                          : [
                              BoxShadow(
                                color: Colors.black.withAlpha(14),
                                blurRadius: 24,
                                offset: const Offset(0, 8),
                              ),
                            ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                        // Left Brand Panel (quiet architectural surface)
                        Expanded(
                          flex: 5,
                          child: Container(
                            decoration: BoxDecoration(
                              color: panelBg,
                              border: Border(right: BorderSide(color: hairline, width: 1)),
                            ),
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppSettingsService.buildLogoWidget(
                                  width: 56,
                                  height: 56,
                                  fit: BoxFit.contain,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                const SizedBox(height: 20),
                                ValueListenableBuilder<String>(
                                  valueListenable: AppSettingsService.appNameNotifier,
                                  builder: (context, appName, _) => Text(
                                    appName,
                                    style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w600,
                                      color: primaryText,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ValueListenableBuilder<String>(
                                  valueListenable: AppSettingsService.appSubtitleNotifier,
                                  builder: (context, sub, _) => Text(
                                    sub,
                                    style: TextStyle(
                                      fontSize: 13,
                                      height: 1.45,
                                      color: secondaryText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Right Form Panel
                        Expanded(
                          flex: 6,
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                // Top mini controls
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    InkWell(
                                      onTap: () {
                                        final current = LocalizationService.currentLocale.value.languageCode;
                                        LocalizationService.setLanguage(current == 'id' ? 'en' : 'id');
                                      },
                                      borderRadius: BorderRadius.circular(6),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: isDark ? const Color(0xFF232325) : const Color(0xFFF4F4F5),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: hairline),
                                        ),
                                        child: Text(
                                          LocalizationService.currentLocale.value.languageCode == 'id' ? 'ID' : 'EN',
                                          style: TextStyle(
                                            color: secondaryText,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    IconButton(
                                      icon: Icon(
                                        isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                                        color: secondaryText,
                                        size: 18,
                                      ),
                                      tooltip: LocalizationService.txt('Ganti Tema', 'Switch Theme'),
                                      onPressed: () {
                                        final newMode = isDark ? ThemeMode.light : ThemeMode.dark;
                                        AppSettingsService.setThemeMode(newMode);
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  LocalizationService.tr('btn_login'),
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w600,
                                    color: primaryText,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  LocalizationService.tr('login_instruction'),
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: secondaryText,
                                  ),
                                ),
                                const SizedBox(height: 24),

                                _inputBox(
                                  controller: _userC,
                                  hint: LocalizationService.tr('username'),
                                  icon: Icons.person_outline_rounded,
                                  capitalization: TextCapitalization.characters,
                                  isDark: isDark,
                                  onSubmitted: (_) => FocusScope.of(context).nextFocus(),
                                ),
                                const SizedBox(height: 12),

                                _passwordBox(isDark: isDark),
                                const SizedBox(height: 12),

                                if (_error != null) ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: (isDark ? const Color(0xFFE5484D) : const Color(0xFFDC2626)).withAlpha(24),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: (isDark ? const Color(0xFFE5484D) : const Color(0xFFDC2626)).withAlpha(90),
                                      ),
                                    ),
                                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Icon(
                                        Icons.error_outline_rounded,
                                        color: isDark ? const Color(0xFFE5484D) : const Color(0xFFDC2626),
                                        size: 16,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _error!,
                                          style: TextStyle(
                                            color: isDark ? const Color(0xFFEDEDED) : const Color(0xFF991B1B),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ]),
                                  ),
                                  const SizedBox(height: 12),
                                ],

                                SizedBox(
                                  height: 44,
                                  child: ElevatedButton(
                                    onPressed: _loading ? null : _login,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: primary,
                                      foregroundColor: ThemeData.estimateBrightnessForColor(primary) == Brightness.dark
                                          ? Colors.white
                                          : const Color(0xFF171717),
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    child: _loading
                                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                        : Text(
                                            LocalizationService.tr('btn_login'),
                                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                                          ),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                ValueListenableBuilder<String>(
                                  valueListenable: AppSettingsService.appNameNotifier,
                                  builder: (context, appName, child) => Center(
                                    child: Text(
                                      '$appName © ${DateTime.now().year}',
                                      style: TextStyle(fontSize: 12, color: mutedText),
                                    ),
                                  ),
                                ),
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
      ],
    ),
  ),
);
    }

    final h = size.height;

    return Scaffold(
      backgroundColor: bg,
      body: Stack(
        children: [
          Container(color: bg),
          SafeArea(
            child: SingleChildScrollView(
              child: SizedBox(
                height: h - MediaQuery.of(context).padding.top,
                child: Column(
                children: [
                  // Top controls (Quick Theme & Lang)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Language switcher button
                        InkWell(
                          onTap: () {
                            final current = LocalizationService.currentLocale.value.languageCode;
                            LocalizationService.setLanguage(current == 'id' ? 'en' : 'id');
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF232325) : const Color(0xFFF4F4F5),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: hairline),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  LocalizationService.currentLocale.value.languageCode == 'id' ? 'ID' : 'EN',
                                  style: TextStyle(color: secondaryText, fontSize: 12, fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Dark/Light switcher button
                        IconButton(
                          icon: Icon(
                            isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                            color: secondaryText,
                            size: 20,
                          ),
                          tooltip: LocalizationService.txt('Ganti Tema', 'Switch Theme'),
                          onPressed: () {
                            final newMode = isDark ? ThemeMode.light : ThemeMode.dark;
                            AppSettingsService.setThemeMode(newMode);
                          },
                        ),
                      ],
                    ),
                  ),

                  // Top section / Logo & Title
                  Expanded(
                    flex: 4,
                    child: FadeTransition(
                      opacity: _fade,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AppSettingsService.buildLogoWidget(
                            width: 64,
                            height: 64,
                            fit: BoxFit.contain,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          const SizedBox(height: 16),
                          ValueListenableBuilder<String>(
                            valueListenable: AppSettingsService.appNameNotifier,
                            builder: (context, appName, _) => Text(
                              appName,
                              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: primaryText),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ValueListenableBuilder<String>(
                            valueListenable: AppSettingsService.appSubtitleNotifier,
                            builder: (context, sub, _) => Text(
                              sub,
                              style: TextStyle(fontSize: 13, color: secondaryText),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Card form
                  SlideTransition(
                    position: _slide,
                    child: FadeTransition(
                      opacity: _fade,
                      child: Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                          border: Border(top: BorderSide(color: hairline, width: 1)),
                        ),
                        padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              LocalizationService.tr('btn_login'),
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : const Color(0xFF1A1A2E),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              LocalizationService.tr('login_instruction'),
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white60 : Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(height: 24),

                            // Username field
                            _inputBox(
                              controller: _userC,
                              hint: LocalizationService.tr('username'),
                              icon: Icons.person_outline_rounded,
                              capitalization: TextCapitalization.characters,
                              isDark: isDark,
                              onSubmitted: (_) => FocusScope.of(context).nextFocus(),
                            ),
                            const SizedBox(height: 12),

                            // Password field
                            _passwordBox(isDark: isDark),
                            const SizedBox(height: 12),

                            if (_error != null) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: Colors.red.withAlpha(isDark ? 40 : 25),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.red.shade300),
                                ),
                                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Icon(Icons.error_outline_rounded, color: Colors.red.shade400, size: 16),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(_error!,
                                      style: TextStyle(color: isDark ? Colors.red.shade300 : Colors.red.shade700, fontSize: 12))),
                                ]),
                              ),
                              const SizedBox(height: 12),
                            ],

                            // Login button
                            SizedBox(
                              height: 52,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [primary, primary.withAlpha(200)],
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: [
                                    BoxShadow(
                                      color: primary.withAlpha(80),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: ElevatedButton(
                                  onPressed: _loading ? null : _login,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    shadowColor: Colors.transparent,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  ),
                                  child: _loading
                                      ? const SizedBox(width: 22, height: 22,
                                          child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                                      : Text(
                                          LocalizationService.tr('btn_login'),
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: isDark ? Colors.black : Colors.white,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),
                            ValueListenableBuilder<String>(
                              valueListenable: AppSettingsService.appNameNotifier,
                              builder: (context, appName, child) => Center(
                                child: Text('$appName © ${DateTime.now().year}',
                                    style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.grey.shade400)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

  Widget _inputBox({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    required bool isDark,
    TextCapitalization capitalization = TextCapitalization.none,
    void Function(String)? onSubmitted,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E1626) : const Color(0xFFF7F8FA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? const Color(0xFF243452) : const Color(0xFFE8E8E8)),
      ),
      child: TextField(
        controller: controller,
        textCapitalization: capitalization,
        onSubmitted: onSubmitted,
        style: TextStyle(fontSize: 14, color: isDark ? Colors.white : Colors.black87),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: isDark ? const Color(0xFF64748B) : Colors.grey.shade400, fontSize: 13),
          prefixIcon: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }

  Widget _passwordBox({required bool isDark}) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E1626) : const Color(0xFFF7F8FA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? const Color(0xFF243452) : const Color(0xFFE8E8E8)),
      ),
      child: TextField(
        controller: _passC,
        obscureText: _obscure,
        onSubmitted: (_) => _login(),
        style: TextStyle(fontSize: 14, color: isDark ? Colors.white : Colors.black87),
        decoration: InputDecoration(
          hintText: LocalizationService.tr('password'),
          hintStyle: TextStyle(color: isDark ? const Color(0xFF64748B) : Colors.grey.shade400),
          prefixIcon: Icon(Icons.lock_outline_rounded, color: Theme.of(context).colorScheme.primary, size: 20),
          suffixIcon: IconButton(
            icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                color: isDark ? Colors.grey.shade500 : Colors.grey.shade400, size: 20),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }
}
