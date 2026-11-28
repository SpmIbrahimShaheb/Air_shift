import 'package:flutter/material.dart';

import 'core/demo_data.dart';
import 'services/airshift_firebase.dart';
import 'screens/explore_and_ai_screens.dart';
import 'screens/home_and_plan_screens.dart';
import 'state/app_state.dart';
import 'theme/airshift_theme.dart';
import 'widgets/shared_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AirShiftFirebase.initialize();
  runApp(const AirShiftApp());
}

class AirShiftApp extends StatefulWidget {
  const AirShiftApp({super.key, this.controller});
  final AirShiftController? controller;
  @override
  State<AirShiftApp> createState() => _AirShiftAppState();
}

class _AirShiftAppState extends State<AirShiftApp> {
  late final AirShiftController _controller = widget.controller ?? _createDefault();

  AirShiftController _createDefault() {
    final c = AirShiftController()..loadLocalPreferences();
    if (c.isBackendConfigured) c.refreshCurrentStation();
    return c;
  }
  int _tabIndex = 0;

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final lang = _controller.language;
          return MaterialApp(
            title: 'AirShift — Urban Air Quality Assistant',
            debugShowCheckedModeBanner: false,
            theme: AirShiftTheme.lightTheme,
            darkTheme: AirShiftTheme.darkTheme,
            themeMode: _controller.calmNightMode ? ThemeMode.dark : ThemeMode.light,
            home: LayoutBuilder(builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 960;
              return Scaffold(
                appBar: AirShiftHeader(controller: _controller, currentIndex: _tabIndex, isDesktop: isDesktop, onSelectTab: (i) => setState(() => _tabIndex = i)),
                body: Column(children: [
                  AirShiftControlBar(controller: _controller),
                  Expanded(
                    child: IndexedStack(index: _tabIndex, children: [
                      HomeScreen(controller: _controller, onOpenExplore: () => setState(() => _tabIndex = 2), onOpenAskAi: () => setState(() => _tabIndex = 3)),
                      PlanScreen(controller: _controller),
                      ExploreScreen(controller: _controller),
                      AskAiScreen(controller: _controller),
                    ]),
                  ),
                ]),
                bottomNavigationBar: isDesktop
                    ? null
                    : NavigationBar(
                        selectedIndex: _tabIndex,
                        onDestinationSelected: (i) => setState(() => _tabIndex = i),
                        destinations: [
                          NavigationDestination(icon: const Icon(Icons.air), label: AirShiftStrings.t('home', lang)),
                          NavigationDestination(icon: const Icon(Icons.calendar_today_outlined), label: AirShiftStrings.t('plan', lang)),
                          NavigationDestination(icon: const Icon(Icons.insights_outlined), label: AirShiftStrings.t('explore', lang)),
                          NavigationDestination(icon: const Icon(Icons.psychology_outlined), label: AirShiftStrings.t('ask_ai', lang)),
                        ],
                      ),
              );
            }),
          );
        },
      );
}

