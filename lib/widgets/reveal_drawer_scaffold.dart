import 'package:flutter/material.dart';

import 'app_chrome.dart';

/// True underneath-stack **Reveal** side navigation scaffold:
///
/// The navigation menu sits strictly *underneath* the main screen in Z-order.
/// Opening it smoothly glides the opaque main [Scaffold] aside with a gentle
/// scale, rounded corners, and floating elevation shadow—making overlap or
/// collision between drawer items and main content mathematically impossible,
/// while preserving the exact original [Scaffold.backgroundColor] and
/// [Scaffold.bottomNavigationBar] appearance.
class RevealDrawerScaffold extends StatefulWidget {
  const RevealDrawerScaffold({
    super.key,
    required this.drawerItems,
    required this.drawerFooter,
    required this.body,
    this.appBarActions,
    this.bottomNavigationBar,
    this.onDrawerChanged,
  });

  final List<Widget> drawerItems;
  final Widget drawerFooter;
  final Widget body;
  final List<Widget>? appBarActions;
  final Widget? bottomNavigationBar;
  final ValueChanged<bool>? onDrawerChanged;

  static void close(BuildContext context) {
    context.findAncestorStateOfType<_RevealDrawerScaffoldState>()?.closeMenu();
  }

  static void open(BuildContext context) {
    context.findAncestorStateOfType<_RevealDrawerScaffoldState>()?.openMenu();
  }

  @override
  State<RevealDrawerScaffold> createState() => _RevealDrawerScaffoldState();
}

class _RevealDrawerScaffoldState extends State<RevealDrawerScaffold>
    with SingleTickerProviderStateMixin {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  late final AnimationController _controller;
  late final Animation<double> _curve;
  bool _isOpen = false;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 240),
    );
    _curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void openMenu() {
    if (!_isOpen) {
      setState(() => _isOpen = true);
      widget.onDrawerChanged?.call(true);
    }
    _controller.forward();
  }

  void closeMenu() {
    if (_isOpen) {
      setState(() => _isOpen = false);
      widget.onDrawerChanged?.call(false);
    }
    _controller.reverse();
  }

  void toggleMenu() {
    if (_isOpen) {
      closeMenu();
    } else {
      openMenu();
    }
  }

  void _onDragUpdate(DragUpdateDetails details, double drawerWidth, bool isRtl) {
    final delta = details.primaryDelta ?? 0;
    // In RTL, dragging left (negative delta) opens the right-side menu;
    // in LTR, dragging right (positive delta) opens the left-side menu.
    final signed = isRtl ? -delta : delta;
    final next = (_controller.value + signed / drawerWidth).clamp(0.0, 1.0);
    _controller.value = next;
  }

  void _onDragEnd(DragEndDetails details, bool isRtl) {
    _dragging = false;
    final velocity = details.primaryVelocity ?? 0;
    final signedVel = isRtl ? -velocity : velocity;
    if (signedVel > 320 || (signedVel >= -320 && _controller.value >= 0.45)) {
      openMenu();
    } else {
      closeMenu();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final drawerWidth = (screenWidth * 0.72).clamp(244.0, 296.0);
    final revealBg = isDark
        ? Color.alphaBlend(
            colors.primary.withValues(alpha: 0.12),
            colors.surfaceContainer,
          )
        : Color.alphaBlend(
            colors.primary.withValues(alpha: 0.08),
            colors.surfaceContainer,
          );

    final mainScaffold = RepaintBoundary(
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: theme.scaffoldBackgroundColor,
        drawerScrimColor: Colors.transparent,
        drawerEnableOpenDragGesture: false,
        drawer: const SizedBox.shrink(),
        onDrawerChanged: (opened) {
          if (opened) {
            openMenu();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && (_scaffoldKey.currentState?.isDrawerOpen ?? false)) {
                _scaffoldKey.currentState?.closeDrawer();
              }
            });
          }
        },
        appBar: barcodeAppBar(
          automaticallyImplyLeading: false,
          leading: IconButton(
            tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
            onPressed: toggleMenu,
            icon: AnimatedIcon(
              icon: AnimatedIcons.menu_close,
              progress: _curve,
            ),
          ),
          actions: widget.appBarActions,
        ),
        body: widget.body,
        bottomNavigationBar: widget.bottomNavigationBar,
      ),
    );

    return PopScope(
      canPop: !_isOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isOpen) closeMenu();
      },
      child: Material(
        color: revealBg,
        child: AnimatedBuilder(
          animation: _controller,
          child: mainScaffold,
          builder: (context, child) {
            final t = _dragging ? _controller.value : _curve.value;
            final showMenu = t > 0.001;
            final slideDir = isRtl ? -1.0 : 1.0;
            final dx = slideDir * drawerWidth * 0.96 * t;
            final scale = 1.0 - (0.10 * t);
            final radius = 24.0 * t;

            return Stack(
              fit: StackFit.expand,
              children: [
                // LAYER 0 (UNDERNEATH): Side Navigation Menu
                Offstage(
                  offstage: !showMenu,
                  child: IgnorePointer(
                    ignoring: !_isOpen && t < 0.85,
                    child: SafeArea(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: SizedBox(
                          key: const ValueKey('reveal-nav-menu'),
                          width: drawerWidth,
                          child: Opacity(
                            opacity: (0.25 + 0.75 * t).clamp(0.0, 1.0),
                            child: Transform.translate(
                              offset: Offset((isRtl ? 18.0 : -18.0) * (1.0 - t), 0),
                              child: Column(
                                children: [
                                  Expanded(
                                    child: ListView(
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        20,
                                        12,
                                        16,
                                      ),
                                      children: widget.drawerItems,
                                    ),
                                  ),
                                  Divider(
                                    height: 1,
                                    indent: 16,
                                    endIndent: 16,
                                    color: colors.outlineVariant.withValues(
                                      alpha: 0.7,
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Center(child: widget.drawerFooter),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // LAYER 1 (ALWAYS ON TOP): Opaque Main Screen Card
                Transform.translate(
                  offset: Offset(dx, 0),
                  child: Transform.scale(
                    scale: scale,
                    alignment: Alignment.center,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(radius),
                        boxShadow: showMenu
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: (isDark ? 0.45 : 0.20) * t,
                                  ),
                                  blurRadius: 34 * t,
                                  offset: Offset(
                                    isRtl ? 10 * t : -10 * t,
                                    14 * t,
                                  ),
                                ),
                              ]
                            : null,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(radius),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            child!,
                            // Smooth edge swipe strip to open menu when closed
                            if (!showMenu)
                              PositionedDirectional(
                                top: kToolbarHeight,
                                bottom: 0,
                                start: 0,
                                width: 24,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onHorizontalDragStart: (_) {
                                    _dragging = true;
                                  },
                                  onHorizontalDragUpdate: (d) =>
                                      _onDragUpdate(d, drawerWidth, isRtl),
                                  onHorizontalDragEnd: (d) =>
                                      _onDragEnd(d, isRtl),
                                ),
                              ),
                            // Tap or drag anywhere on the shifted screen to close smoothly
                            if (showMenu)
                              Positioned.fill(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: closeMenu,
                                  onHorizontalDragStart: (_) {
                                    _dragging = true;
                                  },
                                  onHorizontalDragUpdate: (d) =>
                                      _onDragUpdate(d, drawerWidth, isRtl),
                                  onHorizontalDragEnd: (d) =>
                                      _onDragEnd(d, isRtl),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
