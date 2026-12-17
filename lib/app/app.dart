import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_styles.dart';
import '../core/theme/app_text_sizes.dart';
import '../features/update/services/github_update_service.dart';
import '../features/update/services/shorebird_update_service.dart';
import '../features/update/viewmodels/update_view_model.dart';
import '../features/update/views/home_page.dart';
import '../features/dashboard/views/dashboard_overview.dart';

class WholesaleMarketApp extends StatefulWidget {
  const WholesaleMarketApp({super.key});

  @override
  State<WholesaleMarketApp> createState() => _WholesaleMarketAppState();
}

class _WholesaleMarketAppState extends State<WholesaleMarketApp> {
  late final UpdateViewModel _viewModel;
  Timer? _splashTimer;
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _viewModel = UpdateViewModel(
      shorebirdService: ShorebirdUpdateService(),
      githubService: GitHubUpdateService(),
    );

    // يعرض صورة الهوية على كامل الشاشة دون أشرطة النظام أثناء البداية.
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    _splashTimer = Timer(const Duration(milliseconds: 1400), _finishSplash);
  }

  Future<void> _finishSplash() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (!mounted) return;
    setState(() => _showSplash = false);
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    _viewModel.dispose();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'سوق الجملة',
        debugShowCheckedModeBanner: false,
        navigatorObservers: [dashboardRouteObserver],
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: AppColors.pageBackground,
          colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
          textTheme: AppStyles.textTheme,
          appBarTheme: const AppBarTheme(
            titleTextStyle: TextStyle(
              color: AppStyles.pageAppBarForeground,
              fontSize: AppTextSizes.title,
              fontWeight: FontWeight.w700,
            ),
            backgroundColor: AppStyles.pageAppBar,
            foregroundColor: AppStyles.pageAppBarForeground,
            surfaceTintColor: AppStyles.pageAppBar,
            elevation: 0,
          ),
        ),
        home: _showSplash
            ? const _BrandSplashScreen()
            : HomePage(viewModel: _viewModel),
      );
}

class _BrandSplashScreen extends StatelessWidget {
  const _BrandSplashScreen();

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: SizedBox.expand(
          child: Image(
            image: AssetImage('assets/images/app_splash.jpg'),
            fit: BoxFit.cover,
            alignment: Alignment.center,
          ),
        ),
      );
}
