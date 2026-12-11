import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';
import '../features/update/services/github_update_service.dart';
import '../features/update/services/shorebird_update_service.dart';
import '../features/update/viewmodels/update_view_model.dart';
import '../features/update/views/home_page.dart';

class WholesaleMarketApp extends StatefulWidget {
  const WholesaleMarketApp({super.key});

  @override
  State<WholesaleMarketApp> createState() => _WholesaleMarketAppState();
}

class _WholesaleMarketAppState extends State<WholesaleMarketApp> {
  late final UpdateViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = UpdateViewModel(
      shorebirdService: ShorebirdUpdateService(),
      githubService: GitHubUpdateService(),
    );
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'سوق الجملة',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: AppColors.pageBackground,
          colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
        ),
        home: HomePage(viewModel: _viewModel),
      );
}
