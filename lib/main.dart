import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'pages/discover_page.dart';
import 'pages/profile_page.dart';
import 'pages/ranking_page.dart';
import 'pages/shelf_page.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: kCard,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  final state = await AppState.load();
  runApp(AppScope(state: state, child: const BilinovelApp()));
}

class BilinovelApp extends StatelessWidget {
  const BilinovelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '哔哩轻小说',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const MainShell(),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  static const _tabs = [
    (label: '发现', icon: Icons.explore_outlined, activeIcon: Icons.explore),
    (
      label: '书架',
      icon: Icons.collections_bookmark_outlined,
      activeIcon: Icons.collections_bookmark
    ),
    (
      label: '排行',
      icon: Icons.leaderboard_outlined,
      activeIcon: Icons.leaderboard
    ),
    (label: '我的', icon: Icons.person_outline, activeIcon: Icons.person),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPaper,
      body: IndexedStack(
        index: _index,
        children: [
          const DiscoverPage(),
          ShelfPage(onExplore: () => setState(() => _index = 0)),
          const RankingPage(),
          const ProfilePage(),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: kPaper,
          border: Border(top: BorderSide(color: kLine.withOpacity(0.8))),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 56,
            child: Row(
              children: List.generate(_tabs.length, (i) {
                final tab = _tabs[i];
                final active = i == _index;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _index = i),
                    behavior: HitTestBehavior.opaque,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 18,
                          height: 1.5,
                          color: active ? kInk : Colors.transparent,
                        ),
                        const SizedBox(height: 7),
                        Icon(
                          active ? tab.activeIcon : tab.icon,
                          size: 21,
                          color: active ? kInk : kInkFaint,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          tab.label,
                          style: serif(
                            size: 10.5,
                            color: active ? kInk : kInkFaint,
                            weight: active ? FontWeight.w600 : FontWeight.w400,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
