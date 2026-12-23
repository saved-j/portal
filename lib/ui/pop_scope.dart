import 'dart:async';

import 'package:flutter/widgets.dart';

import 'inherited.dart';

/// Supplies a back action only to the root view of a navigation destination.
/// Pushed pages and sheets retain their own route's native back behavior.
class RootPageBackScope extends StatelessWidget {
  const RootPageBackScope({super.key, required this.onBack, required this.child});
  final VoidCallback onBack;
  final Widget child;
  static VoidCallback? of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_RootPageBack>();
    return scope != null && identical(scope.route, ModalRoute.of(context))
        ? scope.onBack : null;
  }
  @override
  Widget build(BuildContext context) => _RootPageBack(
    route: ModalRoute.of(context), onBack: onBack, child: child,
  );
}
class _RootPageBack extends InheritedWidget {
  const _RootPageBack({required this.route, required this.onBack, required super.child});
  final ModalRoute<dynamic>? route;
  final VoidCallback onBack;
  @override
  bool updateShouldNotify(_RootPageBack old) => route != old.route || onBack != old.onBack;
}

/// Lets a page's own [CommonPopScope] take a Back event before the window-level
/// Back scope navigates the root destination away under it.
class BackClaimScope extends InheritedWidget {
  const BackClaimScope({super.key, required this.claim, required super.child});

  final VoidCallback claim;

  static VoidCallback? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<BackClaimScope>()?.claim;

  @override
  bool updateShouldNotify(BackClaimScope oldWidget) => false;
}

class CommonPopScope extends StatelessWidget {
  final Widget child;

  /// Any handler vetoes the pop up front, which also turns off the drag back,
  /// so pass one only while there is something to intercept.
  final FutureOr<bool> Function(BuildContext context)? onPop;
  final FutureOr<void> Function()? onPopSuccess;

  const CommonPopScope({
    super.key,
    required this.child,
    this.onPop,
    this.onPopSuccess,
  });

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    final hasBackLayer = route?.willHandlePopInternally == true;
    return PopScope(
      canPop: onPop == null || hasBackLayer,
      onPopInvokedWithResult: onPop == null
          ? null
          : (didPop, _) async {
              if (didPop) {
                return;
              }
              // Claim the Back synchronously so a window-level scope on this
              // route waits and lets this page's handler decide first.
              BackClaimScope.maybeOf(context)?.call();
              // BackLayerScope adds its entry a frame after this builds, which
              // rebuilds nothing here on a route with another below it.
              if (route?.willHandlePopInternally == true) {
                Navigator.of(context).pop();
                return;
              }
              final res = await onPop!(context);
              if (!context.mounted) {
                return;
              }
              if (!res) {
                return;
              }
              Navigator.of(context).pop();
              if (onPopSuccess != null) {
                await onPopSuccess!();
              }
            },
      child: child,
    );
  }
}

class BackLayerScope extends StatefulWidget {
  final Widget child;
  final VoidCallback onBack;
  @visibleForTesting
  final void Function(void Function(Duration) callback)?
  schedulePostFrameCallback;

  const BackLayerScope({
    super.key,
    required this.onBack,
    required this.child,
    @visibleForTesting this.schedulePostFrameCallback,
  });

  @override
  State<BackLayerScope> createState() => _BackLayerScopeState();
}

class _BackLayerScopeState extends State<BackLayerScope> {
  ModalRoute<dynamic>? _route;
  LocalHistoryEntry? _entry;
  bool _isDetaching = false;
  bool _isPageActive = true;
  int _syncRevision = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    final isPageActive = PageActivityScope.isActiveOf(context);
    if (identical(_route, route) && _isPageActive == isPageActive) {
      return;
    }
    _detach();
    _route = route;
    _isPageActive = isPageActive;
    final revision = ++_syncRevision;
    final schedulePostFrameCallback =
        widget.schedulePostFrameCallback ??
        WidgetsBinding.instance.addPostFrameCallback;
    schedulePostFrameCallback((_) {
      if (!mounted || revision != _syncRevision) {
        return;
      }
      if (!_isPageActive) {
        widget.onBack();
        return;
      }
      if (route == null) {
        return;
      }
      final entry = LocalHistoryEntry(
        impliesAppBarDismissal: false,
        onRemove: _handleRemove,
      );
      _entry = entry;
      route.addLocalHistoryEntry(entry);
    });
  }

  void _handleRemove() {
    _entry = null;
    if (!_isDetaching && mounted) {
      widget.onBack();
    }
  }

  void _detach() {
    final entry = _entry;
    if (entry == null) {
      return;
    }
    _entry = null;
    _isDetaching = true;
    entry.remove();
    _isDetaching = false;
  }

  @override
  void dispose() {
    _syncRevision++;
    _detach();
    _route = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
