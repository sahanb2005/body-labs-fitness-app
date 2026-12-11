import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/providers/auth_provider.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/login_screen.dart';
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

    Widget home;
    switch (auth.status) {
      case AuthStatus.loading:
        home = const SplashScreen();
        break;
      case AuthStatus.unauthenticated:
        home = const LoginScreen();
        break;
      case AuthStatus.authenticated:
        home = (auth.user?.isOwner ?? false) ? const OwnerShell() : const ClientShell();
        break;
    }

    return MaterialApp(
      title: 'BODY LABS FITNESS NETWORK',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme(),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: KeyedSubtree(
          key: ValueKey('${auth.status}_${auth.user?.role}'),
          child: home,
        ),
      ),
    );
  }
}
