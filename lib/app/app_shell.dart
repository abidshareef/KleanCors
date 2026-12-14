import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_theme.dart';
import 'providers.dart';

/// Destination metadata for the 5 primary top-level branches.
class _NavItem {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const List<_NavItem> _navItems = <_NavItem>[
  _NavItem(
    label: 'Home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
  ),
  _NavItem(
    label: 'Capture',
    icon: Icons.add_circle_outline_rounded,
    selectedIcon: Icons.add_circle_rounded,
  ),
  _NavItem(
    label: 'Tasks',
    icon: Icons.checklist_rounded,
    selectedIcon: Icons.checklist_rounded,
  ),
  _NavItem(
    label: 'Planner',
    icon: Icons.calendar_today_outlined,
    selectedIcon: Icons.calendar_today_rounded,
  ),
  _NavItem(
    label: 'Assistant',
    icon: Icons.auto_awesome_outlined,
    selectedIcon: Icons.auto_awesome_rounded,
  ),
];

/// Responsive editorial app shell using a bottom [NavigationBar] on mobile
/// (`< 720dp`) and a clean [NavigationRail] on wider screens (`>= 720dp`).
class AppShell extends ConsumerWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  void _onSelectBranch(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;

    // Route incoming Android shares directly to the Capture tab.
    ref.listen(pendingShareProvider, (previous, next) {
      if (next != null && !next.isEmpty && navigationShell.currentIndex != 1) {
        navigationShell.goBranch(1);
      }
    });

    final width = MediaQuery.sizeOf(context).width;
    final useRail = width >= 720;
    final extendedRail = width >= 1040;

    if (useRail) {
      return Scaffold(
        backgroundColor: colors.background,
        body: SafeArea(
          child: Row(
            children: <Widget>[
              NavigationRail(
                selectedIndex: navigationShell.currentIndex,
                onDestinationSelected: _onSelectBranch,
                extended: extendedRail,
                backgroundColor: colors.surface,
                indicatorColor: colors.accentSoft,
                selectedIconTheme: IconThemeData(color: colors.accent, size: 22),
                unselectedIconTheme: IconThemeData(
                  color: colors.inkSecondary,
                  size: 22,
                ),
                selectedLabelTextStyle: context.text.labelLarge?.copyWith(
                  color: colors.accent,
                ),
                unselectedLabelTextStyle: context.text.labelMedium?.copyWith(
                  color: colors.inkSecondary,
                ),
                leading: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KleanSpacing.md,
                    vertical: KleanSpacing.lg,
                  ),
                  child: extendedRail
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.grain_rounded,
                              color: colors.accent,
                              size: 22,
                            ),
                            const SizedBox(width: KleanSpacing.sm),
                            Text('Klean Cors', style: context.text.titleMedium),
                          ],
                        )
                      : Icon(
                          Icons.grain_rounded,
                          color: colors.accent,
                          size: 24,
                        ),
                ),
                destinations: <NavigationRailDestination>[
                  for (final item in _navItems)
                    NavigationRailDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
                      label: Text(item.label),
                    ),
                ],
              ),
              VerticalDivider(width: 1, thickness: 1, color: colors.border),
              Expanded(child: navigationShell),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: colors.background,
      body: navigationShell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(
            top: BorderSide(color: colors.border, width: 1),
          ),
        ),
        child: SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: navigationShell.currentIndex,
            onDestinationSelected: _onSelectBranch,
            destinations: <NavigationDestination>[
              for (final item in _navItems)
                NavigationDestination(
                  icon: Icon(item.icon),
                  selectedIcon: Icon(item.selectedIcon),
                  label: item.label,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
