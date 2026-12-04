import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

/// Presentation-only helper that links the pinned category bar to the menu
/// sections: it knows where every loaded section is, which one is under the
/// bar, and how to scroll to one.
///
/// It exposes two tiny notifiers, so only the widgets that care (the tabs and
/// the status bar style) rebuild while the page scrolls.
class MenuSectionsController {
  final _anchors = <_MenuSectionAnchorState>{};

  /// Put on the pinned bar so we can tell when it is stuck to the top.
  final GlobalKey barKey = GlobalKey(debugLabel: 'menu_tabs_bar');

  /// Id (lower-case) of the section under the pinned bar. `null` means the
  /// top of the page, before the first section.
  final ValueNotifier<String?> active = ValueNotifier<String?>(null);

  /// True once the pinned bar has reached the top of the screen.
  final ValueNotifier<bool> barPinned = ValueNotifier<bool>(false);

  // After a tap on a tab the tapped tab stays active until the person scrolls
  // by hand. Otherwise the last short section, which can never reach the top,
  // would hand the capsule back to the section before it.
  bool _sticky = false;

  BuildContext? _sectionContext(String categoryId) {
    for (final anchor in _anchors) {
      if (anchor.widget.categoryId == categoryId && anchor.widget.sectionStart) {
        return anchor.context;
      }
    }
    return null;
  }

  bool hasSection(String categoryId) =>
      _sectionContext(categoryId.toLowerCase()) != null;

  /// Call on every scroll tick. Notifies only when a value really changes.
  void update(ScrollController controller, {required double pinnedBottom}) {
    if (!controller.hasClients) return;

    final bar = barKey.currentContext?.findRenderObject();
    if (bar is RenderBox && bar.attached) {
      final pinned = bar.localToGlobal(Offset.zero).dy <= 0.5;
      if (barPinned.value != pinned) barPinned.value = pinned;
    }

    if (_sticky) {
      if (controller.position.userScrollDirection == ScrollDirection.idle) {
        return;
      }
      _sticky = false;
    }

    String? best;
    var bestTop = double.negativeInfinity;
    for (final anchor in _anchors) {
      final box = anchor.context.findRenderObject();
      if (box is! RenderBox || !box.attached) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top <= pinnedBottom + 12 && top > bestTop) {
        best = anchor.widget.categoryId;
        bestTop = top;
      }
    }
    if (active.value != best) active.value = best;
  }

  /// Scrolls so the section starts right under the pinned bar. Returns false
  /// when that section is not built, so the caller can fall back to filtering.
  Future<bool> scrollTo(
    String categoryId,
    ScrollController controller, {
    required double pinnedBottom,
    required bool animate,
  }) async {
    final key = categoryId.toLowerCase();
    final box = _sectionContext(key)?.findRenderObject();
    if (box is! RenderBox || !box.attached || !controller.hasClients) {
      return false;
    }
    final top = box.localToGlobal(Offset.zero).dy;
    final position = controller.position;
    final target = (position.pixels + top - pinnedBottom)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    _sticky = true;
    active.value = key;
    if (animate) {
      await controller.animateTo(target,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic);
    } else {
      controller.jumpTo(target);
    }
    return true;
  }

  /// Back to the top of the page ("All").
  Future<void> scrollToTop(ScrollController controller,
      {required bool animate}) async {
    if (!controller.hasClients) return;
    _sticky = false;
    active.value = null;
    if (animate) {
      await controller.animateTo(0,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic);
    } else {
      controller.jumpTo(0);
    }
  }

  void dispose() {
    _anchors.clear();
    active.dispose();
    barPinned.dispose();
  }
}

/// Registers only mounted scroll anchors. Each list row keeps its local key,
/// so Flutter never has to reparent an inactive row to follow the scroll.
class MenuSectionAnchor extends StatefulWidget {
  const MenuSectionAnchor({
    required this.sections,
    required this.categoryId,
    required this.sectionStart,
    required this.child,
    super.key,
  });

  final MenuSectionsController sections;
  final String categoryId;
  final bool sectionStart;
  final Widget child;

  @override
  State<MenuSectionAnchor> createState() => _MenuSectionAnchorState();
}

class _MenuSectionAnchorState extends State<MenuSectionAnchor> {
  @override
  void initState() {
    super.initState();
    widget.sections._anchors.add(this);
  }

  @override
  void didUpdateWidget(covariant MenuSectionAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sections == widget.sections) return;
    oldWidget.sections._anchors.remove(this);
    widget.sections._anchors.add(this);
  }

  @override
  void activate() {
    super.activate();
    widget.sections._anchors.add(this);
  }

  @override
  void deactivate() {
    widget.sections._anchors.remove(this);
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
