import 'package:flutter/material.dart';

import 'common.dart';

/// Windows that are at least this wide get the PC layout (sidebar, grids, split views).
const wideBreakpoint = 900.0;

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= wideBreakpoint;

/// Page route that, on a wide window, shows the page as a centered column
/// instead of stretching it across the whole screen.
MaterialPageRoute<T> pageRoute<T>(WidgetBuilder builder) => MaterialPageRoute<T>(builder: (c) => PageFrame(child: builder(c)));

class PageFrame extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const PageFrame({super.key, required this.child, this.maxWidth = 860});

  @override
  Widget build(BuildContext context) {
    if (!isWide(context)) return child;
    final dark = isDark(context);
    return ColoredBox(
      color: Surfaces.bg(dark),
      child: Center(
        child: Container(
          constraints: BoxConstraints(maxWidth: maxWidth),
          decoration: BoxDecoration(
            border: Border.symmetric(vertical: BorderSide(color: Surfaces.border(dark))),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Keeps page content at a readable width on large screens.
class ContentWidth extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const ContentWidth({super.key, required this.child, this.maxWidth = 1240});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

typedef NavItem = (IconData icon, IconData activeIcon, String label);

/// Bottom bar on phones, sidebar on PC.
class AppShell extends StatefulWidget {
  /// Main sections: bottom bar on phones, top of the sidebar on PC.
  final List<NavItem> items;

  /// PC only: extra sections listed under "More" in the sidebar.
  final List<NavItem> extraItems;

  /// One page per item, then one per extra item.
  final List<Widget> pages;

  /// PC only: shown beside the sidebar when Settings is picked.
  final Widget? settingsPage;
  final int selected;
  final ValueChanged<int> onTap;
  final String roleLabel;
  final VoidCallback onOpenSettings;
  final String? accountEmail;
  final double contentMaxWidth;
  const AppShell({
    super.key,
    required this.items,
    required this.pages,
    required this.selected,
    required this.onTap,
    required this.roleLabel,
    required this.onOpenSettings,
    this.extraItems = const [],
    this.settingsPage,
    this.accountEmail,
    this.contentMaxWidth = 1240,
  });

  int get settingsIndex => items.length + extraItems.length;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  // Pages are built the first time they are opened, then kept alive.
  final _visited = <int>{};

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final wide = isWide(context);
    final all = [...w.pages, if (w.settingsPage != null) w.settingsPage!];
    final count = wide ? all.length : w.items.length;
    final index = w.selected < count ? w.selected : 0;
    _visited.add(index);
    final stack = IndexedStack(
      index: index,
      children: [for (var i = 0; i < count; i++) _visited.contains(i) ? all[i] : const SizedBox.shrink()],
    );
    if (!wide) {
      return Scaffold(
        body: stack,
        bottomNavigationBar: GlassNavBar(selected: index, onTap: w.onTap, items: w.items),
      );
    }
    final dark = isDark(context);
    return Scaffold(
      body: Row(
        children: [
          _Sidebar(
            items: w.items,
            extraItems: w.extraItems,
            selected: index,
            settingsIndex: w.settingsPage == null ? -1 : w.settingsIndex,
            onTap: w.onTap,
            roleLabel: w.roleLabel,
            onOpenSettings: w.settingsPage == null ? w.onOpenSettings : () => w.onTap(w.settingsIndex),
            email: w.accountEmail ?? _currentEmail(),
          ),
          VerticalDivider(width: 1, thickness: 1, color: Surfaces.border(dark)),
          Expanded(
            child: ContentWidth(maxWidth: w.contentMaxWidth, child: stack),
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  final String email;
  final List<NavItem> items;
  final List<NavItem> extraItems;
  final int settingsIndex;
  final int selected;
  final ValueChanged<int> onTap;
  final String roleLabel;
  final VoidCallback onOpenSettings;
  const _Sidebar({
    required this.email,
    required this.items,
    required this.extraItems,
    required this.settingsIndex,
    required this.selected,
    required this.onTap,
    required this.roleLabel,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: 248,
      color: Surfaces.card(dark),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // brand
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 26),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(gradient: Brand.gradient, borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.wifi_rounded, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text('ISP Manager', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 20, 8),
              child: Text(
                'MENU',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1, color: cs.outline),
              ),
            ),
            for (var i = 0; i < items.length; i++) _SideItem(item: items[i], active: i == selected, onTap: () => onTap(i)),
            if (extraItems.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 20, 8),
                child: Text(
                  'MORE',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1, color: cs.outline),
                ),
              ),
              for (var i = 0; i < extraItems.length; i++)
                _SideItem(item: extraItems[i], active: items.length + i == selected, onTap: () => onTap(items.length + i)),
            ],
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: _SideItem(
                item: (Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
                active: selected == settingsIndex,
                onTap: onOpenSettings,
                inset: false,
              ),
            ),
            Divider(height: 1, color: Surfaces.border(dark)),
            InkWell(
              onTap: onOpenSettings,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Row(
                  children: [
                    InitialsAvatar(email, size: 36),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                          Text(roleLabel, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  final NavItem item;
  final bool active;
  final VoidCallback onTap;
  final bool inset;
  const _SideItem({required this.item, required this.active, required this.onTap, this.inset = true});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = isDark(context);
    final fg = active ? Brand.primary : cs.onSurfaceVariant;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset ? 12 : 0, vertical: 2),
      child: Material(
        color: active ? Brand.primary.withValues(alpha: dark ? 0.22 : 0.09) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(active ? item.$2 : item.$1, size: 21, color: active && dark ? Colors.white : fg),
                const SizedBox(width: 12),
                Text(
                  item.$3,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: active ? (dark ? Colors.white : Brand.primary) : cs.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _currentEmail() {
  try {
    return db.auth.currentUser?.email ?? '';
  } catch (_) {
    return ''; // not connected (previews)
  }
}

/// A scrolling list on phones that becomes 2–3 columns on wide windows.
class ResponsiveGrid extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final EdgeInsetsGeometry padding;
  final double minItemWidth, spacing;
  const ResponsiveGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 100),
    this.minItemWidth = 400,
    this.spacing = 14,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final cols = (box.maxWidth / minItemWidth).floor().clamp(1, 3);
        if (cols == 1) {
          return ListView.builder(
            padding: padding,
            itemCount: itemCount,
            itemBuilder: (c, i) => Padding(
              padding: EdgeInsets.only(bottom: spacing),
              child: itemBuilder(c, i),
            ),
          );
        }
        final rows = (itemCount / cols).ceil();
        return ListView.builder(
          padding: padding,
          itemCount: rows,
          itemBuilder: (c, r) => Padding(
            padding: EdgeInsets.only(bottom: spacing),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var k = 0; k < cols; k++) ...[
                    if (k > 0) SizedBox(width: spacing),
                    Expanded(child: r * cols + k < itemCount ? itemBuilder(c, r * cols + k) : const SizedBox()),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
