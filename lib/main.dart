import 'dart:math' as math;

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
  final state = await AppState.load();
  runApp(AppScope(state: state, child: const BilinovelApp()));
}

class BilinovelApp extends StatefulWidget {
  const BilinovelApp({super.key});

  @override
  State<BilinovelApp> createState() => _BilinovelAppState();
}

class _BilinovelAppState extends State<BilinovelApp>
    with WidgetsBindingObserver {
  Brightness _platformBrightness =
      WidgetsBinding.instance.platformDispatcher.platformBrightness;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    setState(() {
      _platformBrightness =
          WidgetsBinding.instance.platformDispatcher.platformBrightness;
    });
    AppScope.of(context, listen: false).refreshTheme();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final brightness = switch (state.themeSetting) {
      AppThemeSetting.system => _platformBrightness,
      AppThemeSetting.light => Brightness.light,
      AppThemeSetting.dark => Brightness.dark,
    };
    return MaterialApp(
      title: '哔哩轻小说',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(brightness),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: appSystemUiStyle(),
        child: child ?? const SizedBox.shrink(),
      ),
      home: const MainShell(),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  int? _prevIndex;
  bool _flipLeft = true;

  late final AnimationController _flipController;

  static const _tabs = [
    (label: '发现', icon: Icons.explore_outlined, activeIcon: Icons.explore),
    (
      label: '书架',
      icon: Icons.collections_bookmark_outlined,
      activeIcon: Icons.collections_bookmark,
    ),
    (
      label: '排行',
      icon: Icons.leaderboard_outlined,
      activeIcon: Icons.leaderboard,
    ),
    (label: '我的', icon: Icons.person_outline, activeIcon: Icons.person),
  ];

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
    );
  }

  @override
  void dispose() {
    _flipController.dispose();
    super.dispose();
  }

  void _switchTab(int target) {
    if (target == _index || _flipController.isAnimating) return;
    final state = AppScope.of(context, listen: false);
    final setting = state.tabFlipDirection;
    final bool flipLeft;
    if (setting == TabFlipDirection.left) {
      flipLeft = true;
    } else if (setting == TabFlipDirection.right) {
      flipLeft = false;
    } else {
      // 自动适应：向右切换标签时从右翻，向左切换时从左翻。
      flipLeft = target > _index;
    }
    setState(() {
      _prevIndex = _index;
      _index = target;
      _flipLeft = flipLeft;
    });
    _flipController.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      setState(() => _prevIndex = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    AppScope.of(context);
    final pages = <Widget>[
      const DiscoverPage(),
      ShelfPage(onExplore: () => _switchTab(0)),
      const RankingPage(),
      const ProfilePage(),
    ];
    final previous = _prevIndex;

    Widget slot(int i) {
      final outgoing = i == previous;
      return Positioned.fill(
        key: ValueKey('tab-$i'),
        child: _TabSlot(
          visible: i == _index || outgoing,
          active: i == _index,
          flipping: outgoing,
          animation: outgoing ? _flipController : kAlwaysDismissedAnimation,
          flipLeft: _flipLeft,
          child: pages[i],
        ),
      );
    }

    final List<Widget> bodyChildren;
    if (previous == null) {
      bodyChildren = [for (var i = 0; i < pages.length; i++) slot(i)];
    } else {
      bodyChildren = [
        // 其余页面留在树上保持状态（不绘制）
        for (var i = 0; i < pages.length; i++)
          if (i != _index && i != previous) slot(i),
        // 新页面在底层，旧页面在上层翻走
        slot(_index),
        slot(previous),
      ];
    }

    return Scaffold(
      backgroundColor: kPaper,
      body: Stack(fit: StackFit.expand, children: bodyChildren),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: kCard,
          border: Border(top: BorderSide(color: kLine, width: 0.8)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: Row(
              children: List.generate(_tabs.length, (i) {
                final tab = _tabs[i];
                final active = i == _index;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => _switchTab(i),
                    behavior: HitTestBehavior.opaque,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedScale(
                          scale: active ? 1.06 : 1.0,
                          duration: const Duration(milliseconds: 180),
                          child: Icon(
                            active ? tab.activeIcon : tab.icon,
                            size: 23,
                            color: active ? kInk : kInkFaint,
                          ),
                        ),
                        const SizedBox(height: 3),
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 180),
                          style: sans(
                            size: 10.5,
                            color: active ? kInk : kInkFaint,
                            weight: active ? FontWeight.w600 : FontWeight.w400,
                            letterSpacing: 0.4,
                          ),
                          child: Text(tab.label),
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

/// 每个底栏标签对应一个固定插槽，切换时保持页面状态不丢失。
class _TabSlot extends StatelessWidget {
  final bool visible;
  final bool active;
  final bool flipping;
  final Animation<double> animation;
  final bool flipLeft;
  final Widget child;

  const _TabSlot({
    required this.visible,
    required this.active,
    required this.flipping,
    required this.animation,
    required this.flipLeft,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Offstage(
      offstage: !visible,
      child: IgnorePointer(
        ignoring: !visible || !active,
        child: TickerMode(
          enabled: active,
          child: _FlipLayer(
            animation: animation,
            flipping: flipping,
            flipLeft: flipLeft,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 底栏切换时的翻书页动画：旧页面绕装订边立起翻走，露出下面的新页面。
class _FlipLayer extends StatelessWidget {
  final Animation<double> animation;
  final bool flipping;
  final bool flipLeft;
  final Widget child;

  const _FlipLayer({
    required this.animation,
    required this.flipping,
    required this.flipLeft,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = flipping
            ? Curves.easeInOutCubic.transform(animation.value)
            : 0.0;
        final angle = (flipLeft ? 1 : -1) * (math.pi / 2) * t;
        final alignment = flipLeft
            ? Alignment.centerLeft
            : Alignment.centerRight;
        final shadow = math.sin(math.pi * t);
        final hingeBegin = flipLeft
            ? Alignment.centerLeft
            : Alignment.centerRight;
        final hingeEnd = flipLeft
            ? Alignment.centerRight
            : Alignment.centerLeft;
        return Stack(
          fit: StackFit.expand,
          children: [
            // 翻起的书页投射在新页面上的阴影（t=0 时全透明，不拦截触控）
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: hingeBegin,
                    end: hingeEnd,
                    colors: [
                      Colors.black.withOpacity(0.22 * (1 - t) * t),
                      Colors.black.withOpacity(0.06 * (1 - t) * t),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.32, 0.7],
                  ),
                ),
              ),
            ),
            Transform(
              alignment: alignment,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateY(angle),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.30 * shadow),
                      blurRadius: 26,
                      offset: Offset(flipLeft ? 12 : -12, 0),
                    ),
                  ],
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child!,
                    // 翻动过程中的纸面明暗变化（仅用于绘制，不拦截页面触控）
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: hingeBegin,
                            end: hingeEnd,
                            colors: [
                              Colors.black.withOpacity(0.14 * t),
                              Colors.transparent,
                              Colors.white.withOpacity(0.10 * t),
                            ],
                            stops: const [0.0, 0.45, 1.0],
                          ),
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Colors.black.withOpacity(0.10 * t),
                            width: 1,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
