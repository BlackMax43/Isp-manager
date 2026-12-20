import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

/// App-wide light/dark choice. Saved by main.dart.
final themeMode = ValueNotifier<ThemeMode>(ThemeMode.light);

/// Performance mode: turns off the remaining animations for slower phones. Saved by main.dart.
final performanceMode = ValueNotifier<bool>(false);

/// Put once above the app's pages (MaterialApp.builder) so widgets rebuild when performance mode changes.
class PerfScope extends InheritedNotifier<ValueNotifier<bool>> {
  PerfScope({super.key, required super.child}) : super(notifier: performanceMode);
}

/// True when performance mode is on. Widgets that call this rebuild when it changes.
bool isLite(BuildContext context) {
  context.dependOnInheritedWidgetOfExactType<PerfScope>();
  return performanceMode.value;
}

/// Brand and status colours. One brand blue; the rest are reserved for meaning
/// (green = paid/online, amber = due, rose = overdue/problem, sky = info).
class Brand {
  static const primary = Color(0xFF0B5CD5); // ISP blue
  static const primaryDark = Color(0xFF0847A6);
  static const navy = Color(0xFF0B1F3A);

  static const green = Color(0xFF16A34A);
  static const amber = Color(0xFFD97706);
  static const rose = Color(0xFFDC2626);
  static const sky = Color(0xFF0284C7);
  static const teal = Color(0xFF0D9488);
  static const cyan = Color(0xFF0891B2);
  static const violet = Color(0xFF6D28D9);
  static const pink = Color(0xFFBE185D);
  static const slate = Color(0xFF64748B);

  /// Kept for older call sites: a near-flat brand fill rather than a showy gradient.
  static const gradient = LinearGradient(
    colors: [Color(0xFF0A47B8), Color(0xFF1266E6), Color(0xFF2E86FF)],
    stops: [0, 0.6, 1],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const darkGradient = LinearGradient(
    colors: [Color(0xFF0C2F6B), Color(0xFF12448F), Color(0xFF1A5BB8)],
    stops: [0, 0.6, 1],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const tealGradient = gradient;
  static const sunsetGradient = gradient;
  static const greenGradient = LinearGradient(colors: [Color(0xFF15803D), Color(0xFF166534)]);
  static const planGradients = [gradient];

  /// Muted colours for avatars and plan accents.
  static const palette = [
    Color(0xFF0B5CD5),
    Color(0xFF0D9488),
    Color(0xFF7C3AED),
    Color(0xFFB45309),
    Color(0xFF0369A1),
    Color(0xFFBE185D),
    Color(0xFF15803D),
    Color(0xFF475569),
  ];
  static Color forText(String s) => palette[s.codeUnits.fold<int>(0, (a, b) => a + b) % palette.length];
}

bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

/// Neutral surfaces used across the app.
class Surfaces {
  static Color bg(bool dark) => dark ? const Color(0xFF0D1117) : const Color(0xFFF3F5F8);
  static Color card(bool dark) => dark ? const Color(0xFF161B22) : Colors.white;
  static Color border(bool dark) => dark ? const Color(0xFF2A313C) : const Color(0xFFE2E6EC);
  static Color subtle(bool dark) => dark ? const Color(0xFF1C222B) : const Color(0xFFF7F8FA);
}

const _font = 'Inter';
const _fallback = ['NotoSans'];

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.primary,
    brightness: b,
    primary: dark ? const Color(0xFF5B9BFF) : Brand.primary,
    onPrimary: dark ? const Color(0xFF04162F) : Colors.white,
    secondary: dark ? const Color(0xFF7DB0FF) : Brand.primaryDark,
    surface: Surfaces.card(dark),
    onSurface: dark ? const Color(0xFFE6EAF0) : const Color(0xFF111827),
    onSurfaceVariant: dark ? const Color(0xFFA3ADBB) : const Color(0xFF4B5563),
    outline: dark ? const Color(0xFF8B95A3) : const Color(0xFF6B7280),
    outlineVariant: Surfaces.border(dark),
    error: dark ? const Color(0xFFF87171) : Brand.rose,
  );
  final border = Surfaces.border(dark);
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b);
  final text = base.textTheme.apply(
    fontFamily: _font,
    fontFamilyFallback: _fallback,
    bodyColor: scheme.onSurface,
    displayColor: scheme.onSurface,
  );
  return base.copyWith(
    scaffoldBackgroundColor: Surfaces.bg(dark),
    canvasColor: scheme.surface,
    textTheme: text,
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: _font, fontFamilyFallback: _fallback),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: AuroraPageTransitionsBuilder(), TargetPlatform.linux: AuroraPageTransitionsBuilder()},
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Surfaces.bg(dark),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: scheme.onSurface,
      titleTextStyle: TextStyle(fontFamily: _font, fontSize: 19, fontWeight: FontWeight.w600, color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      labelStyle: TextStyle(color: scheme.onSurfaceVariant),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w600, fontSize: 15),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: BorderSide(color: border),
        textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w600, fontSize: 14),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: dark ? const Color(0xFF1A5BD0) : scheme.primary,
      foregroundColor: Colors.white,
      elevation: 2,
      highlightElevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      side: BorderSide(color: border),
      backgroundColor: scheme.surface,
      labelStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w500),
    ),
    searchBarTheme: SearchBarThemeData(
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(scheme.surface),
      side: WidgetStatePropertyAll(BorderSide(color: border)),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
      constraints: const BoxConstraints(minHeight: 48),
      textStyle: const WidgetStatePropertyAll(TextStyle(fontFamily: _font, fontSize: 14)),
      hintStyle: WidgetStatePropertyAll(TextStyle(fontFamily: _font, fontSize: 14, color: scheme.outline)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primary.withValues(alpha: dark ? 0.22 : 0.12),
      height: 66,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: _font,
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant),
      ),
    ),
    listTileTheme: ListTileThemeData(iconColor: scheme.onSurfaceVariant),
    dividerTheme: DividerThemeData(color: border, space: 1, thickness: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: border),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.transparent : border),
    ),
  );
}

/// Standard Android page transition; a plain fade in performance mode.
class AuroraPageTransitionsBuilder extends PageTransitionsBuilder {
  const AuroraPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (isLite(context)) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      );
    }
    return const FadeForwardsPageTransitionsBuilder().buildTransitions(route, context, animation, secondaryAnimation, child);
  }
}

/// Plain page background (kept as a widget so older layouts still work).
class AuroraBackground extends StatelessWidget {
  final bool animate;
  const AuroraBackground({super.key, this.animate = false});

  @override
  Widget build(BuildContext context) => ColoredBox(color: Surfaces.bg(isDark(context)));
}

/// Card: solid surface with a hairline border. A [gradient] gives a filled brand card.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Gradient? gradient;
  final double radius;
  final Color? glow; // ignored; kept for older call sites
  final Color? color;
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.gradient,
    this.radius = 12,
    this.glow,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final filled = gradient != null;
    final r = radius > 16 ? 14.0 : radius;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(r),
        gradient: filled ? (dark && gradient == Brand.gradient ? Brand.darkGradient : gradient) : null,
        color: filled ? null : (color ?? Surfaces.card(dark)),
        border: filled ? null : Border.all(color: Surfaces.border(dark)),
        boxShadow: dark
            ? null
            : filled
            ? [BoxShadow(color: Brand.primary.withValues(alpha: 0.28), blurRadius: 20, offset: const Offset(0, 8))]
            : const [
                BoxShadow(color: Color(0x0D0F172A), blurRadius: 14, offset: Offset(0, 4)),
                BoxShadow(color: Color(0x080F172A), blurRadius: 2, offset: Offset(0, 1)),
              ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(r),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: filled
              ? CustomPaint(
                  painter: const _Rings(),
                  child: Padding(padding: padding, child: child),
                )
              : Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Two faint rings in the corner of brand-coloured surfaces.
class _Rings extends CustomPainter {
  const _Rings();

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: 0.09);
    final c = Offset(s.width + 10, -10);
    canvas.drawCircle(c, s.height * 0.75, p);
    canvas.drawCircle(c, s.height * 1.05, p);
    canvas.drawCircle(Offset(s.width - 30, s.height + 40), s.height * 0.5, Paint()..color = Colors.white.withValues(alpha: 0.05));
  }

  @override
  bool shouldRepaint(_) => false;
}

/// Small tinted square holding an icon.
class IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final bool onDark;
  const IconTile(this.icon, this.color, {super.key, this.size = 40, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: onDark ? Colors.white.withValues(alpha: 0.16) : color.withValues(alpha: dark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(size * 0.25),
      ),
      child: Icon(icon, color: onDark ? Colors.white : (dark ? Color.lerp(color, Colors.white, 0.35) : color), size: size * 0.52),
    );
  }
}

/// Circle with a person's initials.
class InitialsAvatar extends StatelessWidget {
  final String name;
  final double size;
  const InitialsAvatar(this.name, {super.key, this.size = 44});

  String get initials {
    final base = name.contains('@') ? name.split('@').first : name;
    final parts = base.trim().split(RegExp(r'[\s._-]+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = Brand.forText(name);
    final dark = isDark(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.withValues(alpha: dark ? 0.28 : 0.12),
      ),
      child: Text(
        initials,
        style: TextStyle(color: dark ? Color.lerp(c, Colors.white, 0.5) : c, fontWeight: FontWeight.w600, fontSize: size * 0.36),
      ),
    );
  }
}

/// Solid brand-coloured banner at the top of a page.
class GradientHeader extends StatelessWidget {
  final Widget child;
  final Gradient gradient;
  final EdgeInsetsGeometry padding;
  const GradientHeader({
    super.key,
    required this.child,
    this.gradient = Brand.gradient,
    this.padding = const EdgeInsets.fromLTRB(20, 8, 20, 24),
  });

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: BoxDecoration(gradient: isDark(context) ? Brand.darkGradient : gradient),
    child: CustomPaint(
      painter: const _Rings(),
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// Heading text. (Formerly gradient-filled; now plain, which reads as more professional.)
class GradientText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final Gradient gradient;
  const GradientText(this.text, {super.key, required this.style, this.gradient = Brand.gradient});

  @override
  Widget build(BuildContext context) => Text(text, style: style.copyWith(color: style.color ?? Theme.of(context).colorScheme.onSurface));
}

/// Shows a number. (No count-up animation: figures should be readable immediately.)
class CountUp extends StatelessWidget {
  final num value;
  final String Function(num) format;
  final TextStyle? style;
  final Duration duration;
  const CountUp(this.value, {super.key, required this.format, this.style, this.duration = Duration.zero});

  @override
  Widget build(BuildContext context) => Text(format(value), style: style);
}

/// Small status dot, e.g. "online".
class PulseDot extends StatelessWidget {
  final Color color;
  final double size;
  const PulseDot({super.key, this.color = Brand.green, this.size = 8});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

/// Floating bottom bar. The selected tab slides into a blue pill with its label.
class GlassNavBar extends StatelessWidget {
  final List<(IconData icon, IconData activeIcon, String label)> items;
  final int selected;
  final ValueChanged<int> onTap;
  const GlassNavBar({super.key, required this.items, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final cs = Theme.of(context).colorScheme;
    final d = isLite(context) ? Duration.zero : const Duration(milliseconds: 300);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: Surfaces.card(dark),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Surfaces.border(dark)),
            boxShadow: [
              BoxShadow(
                color: dark ? Colors.black.withValues(alpha: 0.45) : const Color(0x1F0F172A),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              for (var i = 0; i < items.length; i++)
                Semantics(
                  button: true,
                  selected: i == selected,
                  label: items[i].$3,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onTap(i),
                    child: AnimatedContainer(
                      duration: d,
                      curve: Curves.easeOutCubic,
                      padding: EdgeInsets.symmetric(horizontal: i == selected ? 14 : 12, vertical: 10),
                      decoration: BoxDecoration(
                        gradient: i == selected ? (dark ? Brand.darkGradient : Brand.gradient) : null,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: i == selected && !dark
                            ? [BoxShadow(color: Brand.primary.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))]
                            : null,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            i == selected ? items[i].$2 : items[i].$1,
                            size: 23,
                            color: i == selected ? Colors.white : cs.onSurfaceVariant,
                          ),
                          AnimatedSize(
                            duration: d,
                            curve: Curves.easeOutCubic,
                            child: i == selected
                                ? Padding(
                                    padding: const EdgeInsets.only(left: 7),
                                    child: Text(
                                      items[i].$3,
                                      maxLines: 1,
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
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

/// Section heading with an optional link on the right.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;
  const SectionHeader(this.title, {super.key, this.action, this.onAction, this.padding = const EdgeInsets.fromLTRB(2, 22, 2, 10)});

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.1)),
        ),
        if (action != null)
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                action!,
                style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Kept for older call sites. Content appears immediately.
class FadeIn extends StatelessWidget {
  final Widget child;
  final int index;
  const FadeIn({super.key, required this.child, this.index = 0});

  @override
  Widget build(BuildContext context) {
    if (isLite(context)) return child;
    final delay = index.clamp(0, 6) * 40;
    final total = 260 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 10), child: c),
      ),
      child: child,
    );
  }
}

/// Placeholder shown while data loads.
class SkeletonList extends StatelessWidget {
  final int count;
  const SkeletonList({super.key, this.count = 6});

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final base = dark ? const Color(0xFF1F2630) : const Color(0xFFE7EAEF);
    final hi = dark ? const Color(0xFF2A323D) : const Color(0xFFF5F6F8);
    Widget box(double w, double h, [double r = 4]) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: base, borderRadius: BorderRadius.circular(r)),
    );
    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: hi,
      enabled: !isLite(context),
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          for (var i = 0; i < count; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                border: Border.all(color: base),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  box(40, 40, 20),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [box(double.infinity, 12), const SizedBox(height: 8), box(120, 10)],
                    ),
                  ),
                  const SizedBox(width: 14),
                  box(52, 20, 10),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Horizontal row of filter chips.
class FilterPills extends StatelessWidget {
  final List<String> values;
  final String selected;
  final String Function(String) label;
  final ValueChanged<String> onSelected;
  const FilterPills({super.key, required this.values, required this.selected, required this.label, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = isDark(context);
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        children: values.map((v) {
          final on = v == selected;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Material(
              color: on ? cs.primary.withValues(alpha: dark ? 0.22 : 0.10) : Surfaces.card(dark),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: on ? cs.primary.withValues(alpha: 0.55) : Surfaces.border(dark)),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onSelected(v),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Text(
                    label(v),
                    style: TextStyle(
                      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                      fontSize: 13,
                      color: on ? cs.primary : cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Simple horizontal meter, e.g. bill paid progress.
class Meter extends StatelessWidget {
  final double value;
  final Color? color;
  final double height;
  const Meter(this.value, {super.key, this.color, this.height = 6});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height),
    child: LinearProgressIndicator(
      value: value.clamp(0, 1).toDouble(),
      minHeight: height,
      color: color ?? Theme.of(context).colorScheme.primary,
      backgroundColor: Surfaces.border(isDark(context)),
    ),
  );
}
