import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/providers/auth_provider.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/client_onboarding_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/owner_security_setup_screen.dart';
import 'features/auth/splash_screen.dart';
import 'features/client/client_shell.dart';
import 'features/owner/owner_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.voidBlack,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const ProviderScope(child: BodyLabsApp()));
}

class BodyLabsApp extends ConsumerWidget {
  const BodyLabsApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final user = auth.user;

    Widget home;
    String routeKey;
    switch (auth.status) {
      case AuthStatus.loading:
        home = const SplashScreen();
        routeKey = 'loading';
        break;
      case AuthStatus.unauthenticated:
        home = const LoginScreen();
        routeKey = 'login';
        break;
      case AuthStatus.authenticated:
        if (user?.isOwner ?? false) {
          final needsOwnerSetup =
              (user?.mustChangePassword ?? false) || !(user?.profileCompleted ?? true);
          home = needsOwnerSetup
              ? const OwnerSecuritySetupScreen(isInitialSetup: true)
              : const OwnerShell();
          routeKey = needsOwnerSetup ? 'owner_setup' : 'owner_shell';
        } else {
          final needsClientSetup = !(user?.profileCompleted ?? true);
          home = needsClientSetup
              ? const ClientOnboardingScreen(isInitialSetup: true)
              : const ClientShell();
          routeKey = needsClientSetup ? 'client_setup' : 'client_shell';
        }
        break;
    }

    return MaterialApp(
      title: 'BODY LABS FITNESS NETWORK',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme(),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: KeyedSubtree(
          key: ValueKey(routeKey),
          child: home,
        ),
      ),
    );
  }
}
