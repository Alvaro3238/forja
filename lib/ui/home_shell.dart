import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'common.dart';
import 'exercises_screen.dart';
import 'history_screen.dart';
import 'progress_screen.dart';
import 'today_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _tabs = [
    (Icons.today_outlined, Icons.today, 'Hoy'),
    (Icons.history_outlined, Icons.history, 'Historial'),
    (Icons.show_chart_outlined, Icons.show_chart, 'Progreso'),
    (Icons.fitness_center_outlined, Icons.fitness_center, 'Ejercicios'),
  ];

  void _select(int i) {
    if (i == _index) return;
    HapticFeedback.selectionClick();
    setState(() => _index = i);
  }

  @override
  Widget build(BuildContext context) {
    final body = IndexedStack(
      index: _index,
      children: const [
        TodayScreen(),
        HistoryScreen(),
        ProgressScreen(),
        ExercisesScreen(),
      ],
    );

    if (isCupertino(context)) {
      return Scaffold(
        body: body,
        bottomNavigationBar: CupertinoTabBar(
          currentIndex: _index,
          onTap: _select,
          activeColor: Theme.of(context).colorScheme.primary,
          items: [
            for (final t in _tabs)
              BottomNavigationBarItem(
                icon: Icon(t.$1),
                activeIcon: Icon(t.$2),
                label: t.$3,
              ),
          ],
        ),
      );
    }

    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _select,
        destinations: [
          for (final t in _tabs)
            NavigationDestination(
              icon: Icon(t.$1),
              selectedIcon: Icon(t.$2),
              label: t.$3,
            ),
        ],
      ),
    );
  }
}
