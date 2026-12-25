import 'package:flutter/material.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/ui/screens/home_screen.dart';
import 'package:quran_ai/ui/screens/journey_screen.dart';
import 'package:quran_ai/ui/screens/mushaf_screen.dart';
import 'package:quran_ai/ui/screens/review_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  void _setTab(int index) {
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(onNavigateTab: _setTab),
      const MushafScreen(),
      const ReviewScreen(),
      const JourneyScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: SafeArea(
          top: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _NavItem(
                label: 'الرئيسية',
                icon: Icons.home_outlined,
                activeIcon: Icons.home_rounded,
                selected: _currentIndex == 0,
                onTap: () => _setTab(0),
              ),
              _NavItem(
                label: 'المصحف',
                icon: Icons.menu_book_outlined,
                activeIcon: Icons.menu_book_rounded,
                selected: _currentIndex == 1,
                onTap: () => _setTab(1),
              ),
              _NavItem(
                label: 'المراجعة',
                icon: Icons.fact_check_outlined,
                activeIcon: Icons.fact_check_rounded,
                selected: _currentIndex == 2,
                onTap: () => _setTab(2),
              ),
              _NavItem(
                label: 'رحلتي',
                icon: Icons.bar_chart_outlined,
                activeIcon: Icons.bar_chart_rounded,
                selected: _currentIndex == 3,
                onTap: () => _setTab(3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? AppColors.heroEmerald : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(
              selected ? activeIcon : icon,
              color: selected ? AppColors.mint : AppColors.textMuted,
              size: 22,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? AppColors.mint : AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
