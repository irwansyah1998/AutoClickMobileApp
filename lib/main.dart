import 'package:autoclickmobileapp/core/constants/app_constants.dart';
import 'package:autoclickmobileapp/core/theme/app_theme.dart';
import 'package:autoclickmobileapp/features/clicker/presentation/clicker_view_model.dart';
import 'package:autoclickmobileapp/features/clicker/presentation/home_page.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const AutoClickApp());
}

class AutoClickApp extends StatelessWidget {
  final ClickerViewModel? viewModel;

  const AutoClickApp({super.key, this.viewModel});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: HomePage(viewModel: viewModel),
    );
  }
}
