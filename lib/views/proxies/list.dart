import 'dart:math';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/outbound.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter/services.dart';

import '../dashboard/portal_controls.dart';
import '../tutorial/tutorial_bus.dart';
import 'card.dart';
import 'common.dart';

const _headerInset = 10.0;
const _headerButtonInset = 4.0;
const _groupInset = 16.0;
const _liftDistance = 16.0;
const _groupMinWidth = 360.0;
const _groupMaxColumns = 3;
const _lastRowGrowth = _headerInset - proxyGridSpacing;

class ProxiesListView extends ConsumerStatefulWidget {
  const ProxiesListView({super.key});

  @override
  ConsumerState<ProxiesListView> createState() => _ProxiesListViewState();
}

class _ProxiesListViewState extends ConsumerState<ProxiesListView> {
  late final ScrollController _controller;
  int _columns = 1;
  int _groupColumns = 1;
  double _gap = 0;

  @override
  void initState() {
    super.initState();
    _controller = sheetScrollController(context);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleChange(String groupName) {
    _autoScrollToGroup(groupName);
    final tempUnfoldSet = Set<String>.from(ref.read(unfoldSetProvider));
    if (!tempUnfoldSet.remove(groupName)) {
      tempUnfoldSet.add(groupName);
    }
    ref
        .read(proxiesActionProvider.notifier)
        .updateCurrentUnfoldSet(tempUnfoldSet);
  }

  GroupOffsets _getGroupOffsets() {
    final state = ref.read(proxiesListStateProvider);
    final offsets = <double>[];
    final rowExtent = getRowExtent(state.proxyCardType);
    final columnOffsets = List.filled(_groupColumns, 0.0);
    for (final (index, group) in state.groups.indexed) {
      final column = index % _groupColumns;
      offsets.add(columnOffsets[column]);
      columnOffsets[column] += listHeaderHeight + _gap;
      if (state.currentUnfoldSet.contains(group.name)) {
        final rowCount = (group.all.length + _columns - 1) ~/ _columns;
        columnOffsets[column] += _rowsExtent(rowCount, rowExtent);
      }
    }
    return GroupOffsets(state.groups, offsets);
  }

  double _getGroupOffset(String groupName) {
    if (!_controller.hasClients || _controller.position.maxScrollExtent == 0) {
      return 0;
    }
    return _getGroupOffsets().offsetOf(groupName);
  }

  void _scrollToMakeVisibleWithPadding({
    required double containerHeight,
    required double pixels,
    required double start,
    required double end,
    double padding = 24,
  }) {
    final visibleStart = pixels;
    final visibleEnd = pixels + containerHeight;

    final isElementVisible = start >= visibleStart && end <= visibleEnd;
    if (isElementVisible) {
      return;
    }

    double targetScrollOffset;

    if (end <= visibleStart) {
      targetScrollOffset = start;
    } else if (start >= visibleEnd) {
      targetScrollOffset = end - containerHeight + padding;
    } else {
      final visibleTopPart = end - visibleStart;
      final visibleBottomPart = visibleEnd - start;
      if (visibleTopPart.abs() >= visibleBottomPart.abs()) {
        targetScrollOffset = end - containerHeight + padding;
      } else {
        targetScrollOffset = start;
      }
    }

    targetScrollOffset = targetScrollOffset.clamp(
      _controller.position.minScrollExtent,
      _controller.position.maxScrollExtent,
    );

    _controller.jumpTo(targetScrollOffset);
  }

  void _autoScrollToGroup(String groupName) {
    final pixels = _controller.position.pixels;
    final offset = _getGroupOffset(groupName);
    _scrollToMakeVisibleWithPadding(
      containerHeight: max(
        _controller.position.viewportDimension - context.contentTopPadding,
        0,
      ),
      pixels: pixels,
      start: offset,
      end: offset + listHeaderHeight,
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return Consumer(
      builder: (_, ref, _) {
        final groups = ref.watch(
          proxiesListStateProvider.select((state) => state.groups),
        );
        final cardType = ref.watch(
          proxiesListStateProvider.select((state) => state.proxyCardType),
        );
        ref.watch(themeSettingProvider.select((state) => state.textScale));
        final viewMode = ref.watch(viewModeProvider);
        final proxiesLayout = ref.watch(
          proxiesStyleSettingProvider.select((state) => state.layout),
        );
        final isSearching = ref.watch(
          queryProvider(
            QueryTag.proxies,
          ).select((query) => SearchQuery(query).isNotEmpty),
        );
        return NullStatusSwitcher(
          isEmpty: groups.isEmpty,
          isSearching: isSearching,
          nullStatus: NullStatus(
            illustration: NullStatusIllustration.proxies,
            label: appLocalizations.nullTip(appLocalizations.proxies),
          ),
          child: WidthBuilder(
            builder: (_, maxWidth) {
              final gap = cardSpacingOf(context, viewMode);
              final width = max(maxWidth - _groupInset * 2, 0.0);
              final groupColumns = viewMode == ViewMode.mobile
                  ? 1
                  : ((width + gap) / (_groupMinWidth + gap)).floor().clamp(
                      1,
                      _groupMaxColumns,
                    );
              final groupWidth =
                  (width - gap * (groupColumns - 1)) / groupColumns;
              final columns = getProxiesColumns(
                max(groupWidth - _headerInset * 2, 0),
                proxiesLayout,
              );
              _columns = columns;
              _groupColumns = groupColumns;
              _gap = gap;
              Widget buildGroup(Group group) => _GroupSliver(
                key: _GroupSliverKey(group.name),
                group: group,
                columns: columns,
                cardType: cardType,
                gap: gap,
                onChange: _handleChange,
              );
              return CommonScrollBar(
                controller: _controller,
                thumbVisibility: true,
                child: CustomScrollView(
                  key: proxiesListStoreKey,
                  controller: _controller,
                  slivers: [
                    PinnedHeaderSliver(
                      child: SizedBox(height: context.contentTopPadding),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: _groupInset,
                      ),
                      sliver: groupColumns == 1
                          ? SliverMainAxisGroup(
                              slivers: groups.map(buildGroup).toList(),
                            )
                          : SliverCrossAxisGroup(
                              slivers: [
                                for (
                                  var column = 0;
                                  column < groupColumns;
                                  column++
                                ) ...[
                                  if (column > 0)
                                    SliverConstrainedCrossAxis(
                                      maxExtent: gap,
                                      sliver: const SliverToBoxAdapter(),
                                    ),
                                  SliverCrossAxisExpanded(
                                    flex: 1,
                                    sliver: SliverMainAxisGroup(
                                      slivers: [
                                        for (
                                          var index = column;
                                          index < groups.length;
                                          index += groupColumns
                                        )
                                          buildGroup(groups[index]),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                    ),
                    SliverToBoxAdapter(
                      child: SizedBox(height: 16 + context.bottomInset),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

double _rowsExtent(int rowCount, double rowExtent) =>
    rowCount == 0 ? 0 : rowCount * rowExtent + _lastRowGrowth;

class _GroupSliverKey extends ValueKey<String> {
  const _GroupSliverKey(super.value);
}

/// Watches only its own group's fold state, so folding one group leaves the
/// cards of every other group untouched, and keeps its rows sliver while the
/// inputs that shape it are equal.
class _GroupSliver extends ConsumerStatefulWidget {
  const _GroupSliver({
    super.key,
    required this.group,
    required this.columns,
    required this.cardType,
    required this.gap,
    required this.onChange,
  });

  final Group group;
  final int columns;
  final ProxyCardType cardType;
  final double gap;
  final void Function(String groupName) onChange;

  @override
  ConsumerState<_GroupSliver> createState() => _GroupSliverState();
}

class _GroupSliverState extends ConsumerState<_GroupSliver>
    with SingleTickerProviderStateMixin {
  Widget? _rows;
  double _rowExtent = 0;
  late final _controller = AnimationController(
    vsync: this,
    value: ref.read(unfoldSetProvider).contains(widget.group.name) ? 1 : 0,
  );
  late final _unfold = UnfoldEntryTransition.curveOf(_controller);

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((_) => setState(() {}));
    ref.listenManual(
      unfoldSetProvider.select((state) => state.contains(widget.group.name)),
      (_, isExpand) => _handleUnfold(isExpand),
    );
  }

  @override
  void dispose() {
    _unfold.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleUnfold(bool isExpand) {
    _controller.duration = context.motionDuration(
      UnfoldEntryTransition.duration,
    );
    isExpand ? _controller.forward() : _controller.reverse();
  }

  @override
  void didUpdateWidget(_GroupSliver oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.group != oldWidget.group ||
        widget.columns != oldWidget.columns ||
        widget.cardType != oldWidget.cardType) {
      _rows = null;
    }
  }

  // A delay sort reorders the cards, and a card keyed by its proxy keeps its
  // focus and state instead of handing them to whichever lands in its place.
  // mihomo lets a group list a proxy twice, so a key counts the name's repeats.
  List<(Proxy, ValueKey<(String, int)>)> _keyedProxies() {
    final seen = <String, int>{};
    return [
      for (final proxy in widget.group.all)
        (
          proxy,
          ValueKey((
            proxy.name,
            seen.update(proxy.name, (count) => count + 1, ifAbsent: () => 0),
          )),
        ),
    ];
  }

  Widget _buildCard(Proxy proxy, Key? key) {
    final group = widget.group;
    return ProxyCard(
      testUrl: group.testUrl,
      type: widget.cardType,
      groupType: group.type,
      key: key,
      proxy: proxy,
      groupName: group.name,
    );
  }

  Widget _buildRow(
    BuildContext context,
    List<(Proxy, ValueKey<(String, int)>)> proxies,
  ) {
    final cardType = widget.cardType;
    final children = proxies
        .map<Widget>(
          (keyed) => Flexible(
            child: SizedBox(
              height: getItemHeight(cardType),
              child: _buildCard(keyed.$1, keyed.$2),
            ),
          ),
        )
        .fill(widget.columns, filler: (_) => const Flexible(child: SizedBox()))
        .separated(const SizedBox(width: 8));
    return SurfaceScope(
      level: context.raisedSurfaceLevel,
      child: Padding(
        padding: const EdgeInsets.only(
          left: _headerInset,
          right: _headerInset,
          bottom: proxyGridSpacing,
        ),
        child: Row(children: children.toList()),
      ),
    );
  }

  /// The rows of [_buildRow] laid out as one grid, so a card moving to
  /// another row keeps its element.
  Widget _buildRows(double extent) {
    final keyed = _keyedProxies();
    final indexOf = {
      for (final (index, (_, key)) in keyed.indexed) key.value: index,
    };
    return SliverPadding(
      padding: const EdgeInsets.only(
        left: _headerInset,
        right: _headerInset,
        bottom: proxyGridSpacing,
      ),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: widget.columns,
          mainAxisSpacing: proxyGridSpacing,
          crossAxisSpacing: 8,
          mainAxisExtent: extent - proxyGridSpacing,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) => SurfaceScope(
            key: keyed[index].$2,
            level: context.raisedSurfaceLevel,
            child: _buildCard(keyed[index].$1, null),
          ),
          childCount: keyed.length,
          addAutomaticKeepAlives: false,
          findChildIndexCallback: (key) =>
              key is ValueKey<(String, int)> ? indexOf[key.value] : null,
        ),
      ),
    );
  }

  /// The card reaches up behind the header's rounded bottom corners, so the
  /// two read as one while the rows unfold or fold.
  Widget _buildUnfoldingRows(double extent, ShapeDecoration decoration) {
    final rows = _keyedProxies().chunks(widget.columns).toList();
    final visible = min(
      rows.length.toDouble(),
      MediaQuery.sizeOf(context).height / extent,
    );
    final count = min(rows.length, visible.floor() + 1);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: -AppCorner.xl.ap(context),
          left: 0,
          right: 0,
          bottom: 0,
          child: DecoratedBox(decoration: decoration),
        ),
        SizeTransition(
          sizeFactor: _unfold,
          alignment: Alignment.topCenter,
          child: Column(
            children: [
              for (var index = 0; index < count; index++)
                UnfoldEntryTransition(
                  animation: _unfold,
                  index: index,
                  visibleCount: visible,
                  child: SizedBox(
                    height: extent,
                    child: _buildRow(context, rows[index]),
                  ),
                ),
              if (count == rows.length) const SizedBox(height: _lastRowGrowth),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final groupName = widget.group.name;
    final isExpand = ref.watch(
      unfoldSetProvider.select((state) => state.contains(groupName)),
    );
    final unfolded = _controller.isCompleted;
    Widget? rows;
    if (!_controller.isDismissed && widget.group.all.isNotEmpty) {
      final extent = getRowExtent(widget.cardType);
      final decoration = ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(context.colorScheme),
        shape: AppShape.vertical(
          top: AppCorner.none,
          bottom: AppCorner.xl.ap(context),
        ),
      );
      if (!unfolded) {
        _rows = null;
        rows = SliverToBoxAdapter(
          child: _buildUnfoldingRows(extent, decoration),
        );
      } else {
        if (_rows == null || _rowExtent != extent) {
          _rows = _buildRows(extent);
          _rowExtent = extent;
        }
        rows = DecoratedSliver(
          decoration: decoration,
          sliver: SliverMainAxisGroup(
            slivers: [
              _rows!,
              const SliverToBoxAdapter(child: SizedBox(height: _lastRowGrowth)),
            ],
          ),
        );
      }
    } else {
      _rows = null;
    }
    Widget buildHeader({double floating = 0, double lift = 0}) => SizedBox(
      height: listHeaderHeight,
      child: ListHeader(
        enterAnimated: false,
        floating: floating,
        lift: lift,
        key: ValueKey(groupName),
        isExpand: isExpand,
        unfolded: unfolded,
        group: widget.group,
        onChange: widget.onChange,
      ),
    );
    return SliverPadding(
      padding: EdgeInsets.only(bottom: widget.gap),
      sliver: SliverMainAxisGroup(
        slivers: [_buildPinnedHeader(isExpand, buildHeader), ?rows],
      ),
    );
  }

  /// Over a panel backdrop the cover takes the app bar's scrim, so it blends
  /// with the picture instead of cutting a solid band through it.
  Color _coverColorOf(BuildContext context) {
    final page = context.surfaceLevel.colorOf(context.colorScheme);
    return PageBackdropScope.of(context)?.scrimOf(page) ?? page;
  }

  /// Rounds the header and lifts it as its own rows scroll under it, and lets
  /// the shadow go before the end of the group pushes it out. The page color
  /// behind its upper half hides the rows that went under it, which would
  /// otherwise show around its top corners and above it. Every header is laid
  /// out on every pass, so one beyond the cache area builds nothing.
  Widget _buildPinnedHeader(
    bool isExpand,
    Widget Function({double floating, double lift}) buildHeader,
  ) {
    final columns = widget.columns;
    final rowCount = (widget.group.all.length + columns - 1) ~/ columns;
    final rowsExtent = isExpand ? _rowsExtent(rowCount, _rowExtent) : 0.0;
    final groupExtent =
        listHeaderHeight +
        (_controller.isDismissed
            ? 0.0
            : _rowsExtent(rowCount, getRowExtent(widget.cardType)));
    (double, double, double, Color)? headerState;
    Widget? header;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final beyondCache =
            constraints.remainingCacheExtent <= 0 ||
            constraints.scrollOffset + constraints.cacheOrigin >= groupExtent;
        final under = isExpand
            ? constraints.scrollOffset + constraints.overlap
            : 0.0;
        final state = beyondCache
            ? null
            : (
                (under / _liftDistance).clamp(0.0, 1.0),
                (min(under, rowsExtent - under) / _liftDistance).clamp(
                  0.0,
                  1.0,
                ),
                isExpand ? constraints.overlap : 0.0,
                _coverColorOf(context),
              );
        if (header != null && state == headerState) {
          return header!;
        }
        headerState = state;
        if (state == null) {
          return header = PinnedHeaderSliver(
            child: SizedBox(height: listHeaderHeight),
          );
        }
        final (floating, lift, cover, pageColor) = state;
        return header = PinnedHeaderSliver(
          child: RepaintBoundary(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // At rest nothing lies under it, and a cover would show square
                // behind its corners over a translucent page.
                if (floating > 0)
                  Positioned(
                    top: -cover,
                    left: 0,
                    right: 0,
                    height: cover + listHeaderHeight / 2,
                    child: ColoredBox(color: pageColor),
                  ),
                buildHeader(floating: floating, lift: lift),
              ],
            ),
          ),
        );
      },
    );
  }
}

class ListHeader extends ConsumerWidget {
  final Group group;

  final Function(String groupName) onChange;
  final bool isExpand;

  /// Whether the rows have settled under the header, squaring its bottom.
  final bool unfolded;

  final bool enterAnimated;

  /// How far the group's own rows have scrolled under the pinned header, as a
  /// fraction of the distance that rounds its bottom corners.
  final double floating;

  /// The shadow that lifts the header off the rows under it.
  final double lift;

  const ListHeader({
    super.key,
    this.enterAnimated = true,
    this.floating = 0,
    this.lift = 0,
    required this.group,
    required this.onChange,
    required this.isExpand,
    required this.unfolded,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupName = group.name;
    final isDelayTesting = ref.watch(
      delayTestingGroupsProvider.select((state) => state.contains(groupName)),
    );
    final inMemoryBypassed = ref.watch(
      portalBypassProvider.select((state) => state.containsKey(groupName)),
    );
    final pendingByGroup = ref.watch(portalPendingProvider);
    final picked = pendingByGroup[groupName] != null;
    // The resolved pick the subtitle shows, so the 'DIRECT' line and the grey/red state agree.
    final selectedName =
        ref.watch(selectedProxyNameProvider(groupName)) ?? group.now ?? '';
    final bypassed =
        inMemoryBypassed || (isBuiltinOutboundName(selectedName) && !picked);
    final colorScheme = context.colorScheme;
    final level = floating > 0
        ? SurfaceLevel.floatingOf(colorScheme)
        : context.raisedSurfaceLevel;
    final radius = AppCorner.xl.ap(context);
    final card = CommonCard(
      enterActionsOnRight: true,
      enterAnimated: enterAnimated,
      key: key,
      radius: radius - _headerButtonInset,
      child: Padding(
        padding: const EdgeInsets.all(_headerInset - _headerButtonInset),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              // A long press on the filter's own name is the same gesture the portal theme
              // has: it takes this filter out of the portal (the engine is given DIRECT) and
              // the second press brings the previous server back.
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: () {
                  HapticFeedback.mediumImpact();
                  ref.read(portalBypassProvider.notifier).toggle(ref, group);
                },
                child: Opacity(
                  // A filter in DIRECT is not live: its icon and name go grey, exactly as the
                  // chip does on the portal screen, so the list and the dashboard agree.
                  opacity: bypassed ? 0.45 : 1,
                  child: Row(
                    children: [
                      _GroupIcon(src: group.icon, name: groupName),
                      Flexible(
                        child: _GroupSummary(
                          groupName: groupName,
                          description: group.serverDescription,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _GroupActions(
              group: group,
              isExpand: isExpand,
              isDelayTesting: isDelayTesting,
              onDelayTest: () {
                TutorialBus.fire(TutorialEvent.groupPinged);
                ref
                    .read(proxiesActionProvider.notifier)
                    .delayTestPageGroup(groupName);
              },
              onToggle: () {
                TutorialBus.fire(TutorialEvent.filterExpanded);
                onChange(groupName);
              },
            ),
          ],
        ),
      ),
      onPressed: () {
        // Tapping the header body expands/collapses the group exactly as the chevron does,
        // so the tour counts it as the same expand/collapse interaction, not only the chevron.
        TutorialBus.fire(TutorialEvent.filterExpanded);
        onChange(groupName);
      },
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: level.colorOf(colorScheme),
        shape: AppShape.vertical(
          top: radius,
          bottom: unfolded ? radius * floating : radius,
        ),
        shadows: lift == 0 ? null : _floatingShadows(colorScheme, lift),
      ),
      child: Padding(
        padding: const EdgeInsets.all(_headerButtonInset),
        child: SurfaceScope(
          // CommonCard fills one level above its scope.
          level: SurfaceLevel.values[level.index - 1],
          child: card,
        ),
      ),
    );
  }
}

List<BoxShadow> _floatingShadows(ColorScheme colorScheme, double lift) {
  final strength = colorScheme.brightness == Brightness.dark ? 3.0 : 1.0;
  return [
    BoxShadow(
      color: colorScheme.shadow.withValues(alpha: 0.08 * strength * lift),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
    BoxShadow(
      color: colorScheme.shadow.withValues(alpha: 0.04 * strength * lift),
      blurRadius: 3,
      offset: const Offset(0, 1),
    ),
  ];
}

class _GroupIcon extends ConsumerWidget {
  const _GroupIcon({required this.src, required this.name});

  final String src;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final iconStyle = ref.watch(
      proxiesStyleSettingProvider.select((state) => state.iconStyle),
    );
    return switch (iconStyle) {
      ProxiesIconStyle.filled => LayoutBuilder(
        builder: (_, constraints) {
          return Container(
            margin: const EdgeInsets.only(right: 12),
            child: AspectRatio(
              aspectRatio: 1,
              child: Container(
                height: constraints.maxHeight,
                width: constraints.maxWidth,
                alignment: Alignment.center,
                padding: EdgeInsets.all(6.ap(context)),
                decoration: ShapeDecoration(
                  color: context.raisedSurfaceLevel.colorOf(
                    context.colorScheme,
                  ),
                  shape: AppShape.all(AppCorner.xl.ap(context) - _headerInset),
                ),
                clipBehavior: Clip.antiAlias,
                child: IconTheme.merge(
                  data: IconThemeData(
                    size: constraints.maxHeight - 12.ap(context),
                    color: context.colorScheme.onSurfaceVariant,
                  ),
                  child: CommonTargetIcon(
                    src: src,
                    fallback: GroupMonogram(name),
                  ),
                ),
              ),
            ),
          );
        },
      ),
      ProxiesIconStyle.plain => Container(
        margin: const EdgeInsets.only(left: 2, right: 10),
        child: LayoutBuilder(
          builder: (_, constraints) {
            return IconTheme.merge(
              data: IconThemeData(
                size: constraints.maxHeight,
                color: context.colorScheme.primary,
              ),
              child: CommonTargetIcon(src: src, fallback: GroupMonogram(name)),
            );
          },
        ),
      ),
      // Lines the title up with the proxy card names below, which sit at the
      // row inset plus the card padding.
      ProxiesIconStyle.hidden => const SizedBox(width: 4),
    };
  }
}

class _GroupSummary extends StatelessWidget {
  const _GroupSummary({required this.groupName, required this.description});

  final String groupName;
  final String? description;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EmojiText(
          groupName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.callout.of(context, emphasized: true),
        ),
        const SizedBox(height: 2),
        Flexible(
          flex: 1,
          child: _GroupSubtitle(groupName: groupName, description: description),
        ),
      ],
    );
  }
}

class _GroupSubtitle extends ConsumerWidget {
  const _GroupSubtitle({required this.groupName, required this.description});

  final String groupName;
  final String? description;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subtitle =
        description ??
        ref.watch(selectedProxyNameProvider(groupName)).takeFirstValid([]);
    if (subtitle.isEmpty) {
      return const SizedBox.shrink();
    }
    return EmojiText(
      subtitle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyle.caption1.of(context, emphasized: true).toLight,
    );
  }
}

class _GroupActions extends ConsumerWidget {
  const _GroupActions({
    required this.group,
    required this.isExpand,
    required this.isDelayTesting,
    required this.onDelayTest,
    required this.onToggle,
  });

  final Group group;
  final bool isExpand;
  final bool isDelayTesting;
  final VoidCallback onDelayTest;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inMemoryBypassed = ref.watch(
      portalBypassProvider.select((state) => state.containsKey(group.name)),
    );
    final pendingByGroup = ref.watch(portalPendingProvider);
    final picked = pendingByGroup[group.name] != null;
    // A filter already routed to DIRECT is a bypass by definition: the power icon shows it red
    // and grey before anyone touches it. The truth is the resolved pick the subtitle shows,
    // not the raw group.now, so the icon and the 'DIRECT' line can never disagree.
    final selectedName =
        ref.watch(selectedProxyNameProvider(group.name)) ?? group.now ?? '';
    final bypassed =
        inMemoryBypassed || (isBuiltinOutboundName(selectedName) && !picked);
    final canTogglePower =
        !bypassed ||
        portalFallbackFor(group) != null ||
        ref.read(portalBypassProvider)[group.name] != null;
    return TonalButtonTheme(
      size: TonalButtonSize.compact,
      child: Row(
        children: [
          // Power: this filter out of the portal for a while, and back. The same switch the
          // portal theme has on its chips, in the place the list already keeps its controls.
          _TutorialProxyPowerButton(
            id: group.name,
            eligible: canTogglePower,
            tooltip: bypassed
                ? context.appLocalizations.portalRestoreFilter
                : context.appLocalizations.portalBypassFilter,
            onPressed: () {
              HapticFeedback.selectionClick();
              TutorialBus.fire(TutorialEvent.filterToggled);
              ref.read(portalBypassProvider.notifier).toggle(ref, group);
            },
            icon: Icon(
              Icons.power_settings_new,
              size: TonalButtonSize.compact.icon,
              // Green while the filter runs, red when it is out of the portal (DIRECT): the
              // power icon tells the owner whether this filter is live, the opposite of a
              // plain on/off. Matches the portal chip: a bypassed filter is dimmed.
              color: bypassed
                  ? context.colorScheme.error
                  : const Color(0xFF00F5A0),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: context.appLocalizations.delayTest,
            onPressed: isDelayTesting ? null : onDelayTest,
            icon: isDelayTesting
                ? CommonCircleLoading(size: TonalButtonSize.compact.icon)
                : const GlyphIcon(AppGlyphs.bolt),
          ),
          const SizedBox(width: 6),
          ElasticPress(
            child: IconButton(
              tooltip: isExpand
                  ? context.appLocalizations.showLess
                  : context.appLocalizations.showMore,
              onPressed: onToggle,
              icon: CommonExpandIcon(expand: isExpand),
            ),
          ),
        ],
      ),
    );
  }
}

/// Registers the filter's real power control with the tour's spotlight registry.
///
/// The key sits on the production [IconButton], so the cutout frames the live
/// hitbox and a tap inside the hole presses this same power handler.
class _TutorialProxyPowerButton extends StatefulWidget {
  const _TutorialProxyPowerButton({
    required this.id,
    required this.eligible,
    required this.tooltip,
    required this.onPressed,
    required this.icon,
  });

  final String id;
  final bool eligible;
  final String tooltip;
  final VoidCallback onPressed;
  final Widget icon;

  @override
  State<_TutorialProxyPowerButton> createState() =>
      _TutorialProxyPowerButtonState();
}

class _TutorialProxyPowerButtonState
    extends State<_TutorialProxyPowerButton> {
  final GlobalKey _key = GlobalKey(debugLabel: 'tutorial-proxy-power');
  bool _registered = false;
  String? _registeredId;

  @override
  void initState() {
    super.initState();
    _syncRegistration();
  }

  @override
  void didUpdateWidget(_TutorialProxyPowerButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncRegistration();
  }

  void _syncRegistration() {
    final shouldRegister = widget.eligible && widget.id.isNotEmpty;
    if (_registered && (!shouldRegister || _registeredId != widget.id)) {
      tutorialSpotlightRegistry.unregister(
        TutorialScreenTarget.portalPowerButton,
        _registeredId ?? widget.id,
        _key,
      );
      _registered = false;
      _registeredId = null;
    }
    if (shouldRegister && (!_registered || _registeredId != widget.id)) {
      tutorialSpotlightRegistry.register(
        TutorialScreenTarget.portalPowerButton,
        widget.id,
        _key,
      );
      _registered = true;
      _registeredId = widget.id;
    }
  }

  @override
  void dispose() {
    if (_registered) {
      tutorialSpotlightRegistry.unregister(
        TutorialScreenTarget.portalPowerButton,
        _registeredId ?? widget.id,
        _key,
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: _key,
      tooltip: widget.tooltip,
      onPressed: widget.onPressed,
      icon: widget.icon,
    );
  }
}
