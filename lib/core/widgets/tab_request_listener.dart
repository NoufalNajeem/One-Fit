import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/fit_providers.dart';

/// Opens the sub-tab a [PageRequest] asks for on page [tab] (from Kai),
/// whether the page was already open or opens because of the request.
class TabRequestListener extends ConsumerStatefulWidget {
  const TabRequestListener({
    super.key,
    required this.tab,
    required this.child,
    this.controller,
  });

  /// The bottom-bar tab id this page is.
  final int tab;

  /// The page's tab controller; else the nearest [DefaultTabController].
  final TabController? controller;
  final Widget child;

  @override
  ConsumerState<TabRequestListener> createState() => _TabRequestListenerState();
}

class _TabRequestListenerState extends ConsumerState<TabRequestListener> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _apply(ref.read(pageRequestProvider)),
    );
  }

  void _apply(PageRequest? r) {
    if (!mounted || r == null || r.tab != widget.tab) return;
    final c = widget.controller ?? DefaultTabController.maybeOf(context);
    if (c == null) return;
    if (r.sub >= 0 && r.sub < c.length) c.animateTo(r.sub);
    ref.read(pageRequestProvider.notifier).done();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(pageRequestProvider, (_, next) => _apply(next));
    return widget.child;
  }
}
