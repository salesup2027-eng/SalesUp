import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../quick_add/quick_add.dart';
import '../providers/home_providers.dart';

/// App shell: bottom bar with four tabs around a centre "+" (quick add).
/// Row order mirrors automatically in Arabic (Home on the right).
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  void _go(int index) =>
      shell.goBranch(index, initialLocation: index == shell.currentIndex);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final overdue = ref.watch(dashboardProvider).value?.overdue ?? 0;
    final i = shell.currentIndex;

    return PopScope(
      canPop: i == Tabs.home,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _go(Tabs.home);
      },
      child: Scaffold(
        body: shell,
        floatingActionButton: FloatingActionButton(
          tooltip: l.add,
          onPressed: () => openQuickAdd(context),
          child: const Icon(Icons.add),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        bottomNavigationBar: BottomAppBar(
          height: 80,
          padding: EdgeInsets.zero,
          color: scheme.surfaceContainerLowest,
          surfaceTintColor: Colors.transparent,
          shape: const CircularNotchedRectangle(),
          notchMargin: 8,
          child: Row(
            children: [
              _NavItem(
                icon: Icons.home_outlined,
                selectedIcon: Icons.home,
                label: l.navHome,
                selected: i == Tabs.home,
                onTap: () => _go(Tabs.home),
              ),
              _NavItem(
                icon: Icons.groups_outlined,
                selectedIcon: Icons.groups,
                label: l.customers,
                selected: i == Tabs.customers,
                onTap: () => _go(Tabs.customers),
              ),
              const SizedBox(width: 88),
              _NavItem(
                icon: Icons.event_repeat_outlined,
                selectedIcon: Icons.event_repeat,
                label: l.navFollowUps,
                selected: i == Tabs.followUps,
                badge: overdue,
                onTap: () => _go(Tabs.followUps),
              ),
              _NavItem(
                icon: Icons.bar_chart_outlined,
                selectedIcon: Icons.bar_chart,
                label: l.navReports,
                selected: i == Tabs.reports,
                onTap: () => _go(Tabs.reports),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
    Widget glyph = Icon(selected ? selectedIcon : icon, size: 24, color: color);
    if (badge > 0) {
      glyph = Badge(label: Text('$badge'), child: glyph);
    }
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 56,
                height: 32,
                decoration: BoxDecoration(
                  color: selected ? scheme.primaryContainer : Colors.transparent,
                  borderRadius: const BorderRadius.all(Radius.circular(16)),
                ),
                alignment: Alignment.center,
                child: glyph,
              ),
              const SizedBox(height: Space.xs),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.2),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
