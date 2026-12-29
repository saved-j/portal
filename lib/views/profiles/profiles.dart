import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/portal_window_visual.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/haptics.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/portal_visual_focus.dart';
import 'package:fl_clash/views/dashboard/widgets/profile_detail.dart'
    show showProfileDetailSheet;
import 'package:fl_clash/views/profiles/custom/custom.dart';
import 'package:fl_clash/views/profiles/extend/extend.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'add.dart';
import 'subscription_share.dart';
import 'edit.dart';
import 'subscription_facts.dart';
import 'subscription_lights.dart';
import 'preview.dart';
import '../navigation.dart';

const _infoGap = 4.0;

/// Tall enough for the name and both facts, since every subscription row carries three
/// lines by design; a two-line height clipped the expiry.
double get _profileItemHeight {
  final measure = globalState.measure;
  return measure.textHeight(AppTextStyle.headline) +
      _infoGap +
      measure.textHeight(AppTextStyle.footnote) +
      _infoGap +
      measure.textHeight(AppTextStyle.footnote) +
      2 * listRowVerticalPadding;
}

class ProfilesView extends ConsumerStatefulWidget {
  const ProfilesView({
    super.key,
    this.picker = false,
    this.readHealth = readSubscriptionHealth,
    this.onApplyActiveProfile,
  });

  /// Clears the bar and opens at the top, for switching profiles from a sheet.
  final bool picker;

  /// The format lights' reader, injectable so a test can show them without files.
  final SubscriptionHealthReader readHealth;

  /// Test seam for installing the selected profile after resolving its assignment.
  final Future<bool> Function()? onApplyActiveProfile;

  @override
  ConsumerState<ProfilesView> createState() => _ProfilesViewState();
}

class _ProfilesViewState extends ConsumerState<ProfilesView> {
  bool? _receiverExpanded;
  bool _isUpdating = false;
  bool _isApplying = false;
  bool _queued = false;
  ({Object? intent})? _resume;
  bool _writingSelection = false;
  Object? _checkingFile;
  ({Mode mode, int id})? _localChoice;
  Timer? _quiet;
  VoidCallback? _pendingExit;
  late final CurrentPageLabel _navigation;
  final _openedProfiles = <int, Profile>{};
  late PortalProfileSlots _openedSlots;
  late ({Mode mode, int? id}) _applied;
  late Map<int, int> _openedDocumentChanges;

  @override
  void initState() {
    super.initState();
    _resetBaseline();
    // The database can finish loading after the page mounts. Its first row is
    // the baseline, not a user edit.
    ref.listenManual(profilesProvider, (_, next) {
      for (final profile in next) {
        _openedProfiles.putIfAbsent(profile.id, () => profile);
      }
    });
    _navigation = ref.read(currentPageLabelProvider.notifier);
    if (!widget.picker) {
      _navigation.deferProfilesExit = _applyOnRootExit;
      ref.listenManual(currentPageLabelProvider, (previous, next) {
        if (next == PageLabel.profiles && !_isApplying && !_queued) {
          _resetBaseline();
        }
      });
    }
  }

  @override
  void dispose() {
    _quiet?.cancel();
    if (_navigation.deferProfilesExit == _applyOnRootExit) {
      _navigation.deferProfilesExit = null;
    }
    super.dispose();
  }

  void _resetBaseline() {
    _localChoice = null;
    _openedProfiles
      ..clear()
      ..addEntries(ref.read(profilesProvider).map((p) => MapEntry(p.id, p)));
    _openedSlots = ref.read(portalProfileSlotsProvider);
    _applied = (
      mode: ref.read(patchClashConfigProvider).mode,
      id: ref.read(currentProfileIdProvider),
    );
    _openedDocumentChanges = {...ref.read(profileDocumentChangesProvider)};
  }

  // Local/custom cards have no format checkboxes. Resolve a file's engine
  // before assigning it; a slower read must never overtake a later choice.
  Future<void> _selectLocal(Profile profile) async {
    unawaited(AppHaptics.tap());
    final current = ref.read(portalProfileSlotsProvider);
    if (current.networkProfileId == null && current.simpleProfileId == null) {
      // A legacy library with no mode assignments uses the selected file
      // directly. Do not invent a slot or wait for disk I/O to make the pick.
      _localChoice = (
        mode: ref.read(patchClashConfigProvider).mode,
        id: profile.id,
      );
      _selectionChanged(local: true);
      return;
    }
    final request = Object();
    setState(() => _checkingFile = request);
    final health = profile.type == ProfileType.file
        ? await globalState.safeRun(() => widget.readHealth(profile))
        : null;
    if (!mounted || _checkingFile != request) return;
    setState(() => _checkingFile = null);
    if (ref.read(profilesProvider).getProfile(profile.id) == null) {
      unawaited(_drain());
      return;
    }
    final slots = ref.read(portalProfileSlotsProvider.notifier);
    _writingSelection = true;
    try {
      if (health != null && health.wireguard.usable) {
        _localChoice = (mode: Mode.global, id: profile.id);
        slots.selectSimple(
          profile.id,
          health.amnezia
              ? SimplePortalFormat.amneziawg
              : SimplePortalFormat.wireguard,
        );
      } else {
        _localChoice = (mode: Mode.rule, id: profile.id);
        slots.selectNetwork(profile.id);
      }
    } finally {
      _writingSelection = false;
    }
    _selectionChanged(local: true);
  }

  // One leading apply and one replaceable trailing choice. The timer belongs
  // to the selection, not the progress animation or the duration of a fetch.
  void _selectionChanged({bool local = false}) {
    if (_writingSelection) return;
    _checkingFile = null;
    if (!local) _localChoice = null;
    final leading = _quiet == null && !_isApplying;
    if (leading && !_needsApply() && _pendingExit == null) return;
    _quiet?.cancel();
    _quiet = Timer(const Duration(seconds: 2), () {
      _quiet = null;
      if (_queued) unawaited(_drain());
    });
    _queued = true;
    unawaited(_drain(leading: leading));
  }

  Future<void> _drain({bool leading = false}) async {
    if (_isApplying || _checkingFile != null) return;
    while (_needsApply()) {
      if (_queued && !leading && _quiet != null) return;
      leading = false;
      _queued = false;
      setState(() => _isApplying = true);
      final applied = await globalState.safeRun(
        _needsInstall() ? _applyActiveProfile : _resumeTunnel,
      );
      if (!mounted) return;
      setState(() => _isApplying = false);
      if (_checkingFile != null) return;
      if (applied != true && !_queued) {
        // A refusal is not an applied baseline. Stay here until the user
        // retries or chooses a different configuration.
        _pendingExit = null;
        return;
      }
      if (!_queued && _pendingExit == null && _resume == null) return;
    }
    _queued = false;
    final exit = _pendingExit;
    if (exit == null) return;
    _pendingExit = null;
    _endBurst();
    exit();
  }

  void _endBurst() {
    _quiet?.cancel();
    _quiet = null;
  }

  bool _applyOnRootExit(PageLabel destination) {
    if (!_isApplying && _checkingFile == null && !_needsApply()) {
      _endBurst();
      return false;
    }
    _pendingExit = () => _navigation.toPage(destination);
    unawaited(_drain());
    return true;
  }

  void _leave() {
    _pendingExit ??= closeRootDestination(context, ref, PageLabel.profiles);
    unawaited(_drain());
  }

  // Only the active mode's assignment identifies a runtime configuration.
  // Changing the other checkbox must not supersede a valid pending fetch.
  bool _sameAssignment(Mode mode, PortalProfileSlots a, PortalProfileSlots b) =>
      mode == Mode.rule
      ? a.networkProfileId == b.networkProfileId
      : a.simpleProfileId == b.simpleProfileId &&
            a.simpleProfileFormat == b.simpleProfileFormat &&
            a.simpleProfileVariantId == b.simpleProfileVariantId;

  ({Mode mode, int? id, bool reload}) _selection() {
    final slots = ref.read(portalProfileSlotsProvider);
    final configured = ref.read(patchClashConfigProvider).mode;
    final active = ref.read(currentProfileIdProvider);
    final selected = portalSelection(
      _localChoice?.mode ?? configured,
      slots,
      ref.read(profilesProvider).map((p) => p.id),
    );
    // Legacy profiles have no assignment until the first explicit choice.
    final id =
        selected.id ??
        _localChoice?.id ??
        (slots == _openedSlots ? active : null);
    final changed = !_sameAssignment(selected.mode, slots, _openedSlots);
    return (
      mode: selected.mode,
      id: id,
      reload:
          changed ||
          selected.mode != configured ||
          selected.mode != _applied.mode ||
          (_localChoice != null && id != _applied.id) ||
          id != active,
    );
  }

  bool _documentChanged(int id) =>
      ref.read(profileDocumentChangesProvider)[id] !=
      _openedDocumentChanges[id];

  bool _needsApply() => _resume != null || _needsInstall();

  bool _needsInstall() {
    final selection = _selection();
    if (selection.reload) return true;
    final id = selection.id;
    if (id == null) return false;
    final opened = _openedProfiles[id];
    return _documentChanged(id) ||
        (opened != null && opened != ref.read(profilesProvider).getProfile(id));
  }

  // A later tap may supersede an apply after it stopped the old core. Keep
  // the stop intent until the queue settles, even if the user toggled back.
  Future<bool> _resumeTunnel() async {
    final setup = ref.read(setupActionProvider.notifier);
    final resume = _resume!;
    if (!identical(resume.intent, setup.runIntent) ||
        ref.read(currentProfileIdProvider) == null) {
      _resume = null;
      return true;
    }
    var started = false;
    try {
      started = await setup.setRunning(true);
      return started;
    } finally {
      // Retry the start, not the download. Never override a manual stop.
      _resume = !started && setup.requestedRunning != false
          ? (intent: setup.runIntent)
          : null;
    }
  }

  Future<bool> _applyActiveProfile() async {
    final container = ProviderScope.containerOf(context, listen: false);
    final selection = _selection();
    final id = selection.id;
    final slots = container.read(portalProfileSlotsProvider);
    final mode = container.read(patchClashConfigProvider).mode;
    final previous = container.read(currentProfileIdProvider);
    final profile = container.read(profilesProvider).getProfile(id);
    final setup = container.read(setupActionProvider.notifier);
    bool stillSelected() {
      if (!mounted) return false;
      final latest = _selection();
      return latest.id == id &&
          latest.mode == selection.mode &&
          _sameAssignment(
            selection.mode,
            slots,
            container.read(portalProfileSlotsProvider),
          ) &&
          container.read(patchClashConfigProvider).mode == mode &&
          container.read(currentProfileIdProvider) == previous &&
          (id == null ||
              container.read(profilesProvider).getProfile(id) != null);
    }

    // A restore/edit is already the requested document. Never overwrite it
    // with an immediate automatic download on the way out of the editor.
    if (selection.reload &&
        id != null &&
        profile?.type == ProfileType.url &&
        !_documentChanged(id)) {
      await container.read(profilesActionProvider.notifier).refreshForApply(id);
      if (!stillSelected()) return false;
    }
    final running = _resume == null && container.read(isStartProvider);
    final wasChild =
        _applied.mode == Mode.global &&
        (_openedSlots.simpleProfileFormat ?? SimplePortalFormat.xray) ==
            SimplePortalFormat.xray;
    final child =
        selection.mode == Mode.global &&
        (slots.simpleProfileFormat ?? SimplePortalFormat.xray) ==
            SimplePortalFormat.xray;
    final restart =
        running &&
        (wasChild != child || _applied.mode != selection.mode || id == null);
    if (restart) {
      final stopped = setup.setRunning(false);
      final intent = setup.runIntent;
      if (!await stopped) return false;
      _resume = (intent: intent);
      if (!stillSelected()) return false;
    }
    if (selection.mode != mode) {
      _writingSelection = true;
      try {
        container
            .read(patchClashConfigProvider.notifier)
            .update((config) => config.copyWith(mode: selection.mode));
      } finally {
        _writingSelection = false;
      }
    }
    if (id != previous) {
      container.read(currentProfileIdProvider.notifier).selectForApply(id);
    }
    // File-only changes and a new variant of the same subscription keep the
    // same id. Force a fresh projection, including when the tunnel is off.
    container.invalidate(xrayServersProvider);
    container.invalidate(profilePortalGroupsProvider);
    container.invalidate(profilePortalRowsProvider);
    if (running && !restart && child && !await setup.reapplyPortalDocument()) {
      return false;
    }
    // Commit the snapshot that actually entered setup, never a later tap
    // (including a different variant of the very same profile).
    final document = container.read(profileDocumentChangesProvider)[id];
    final installed = container.read(profilesProvider).getProfile(id);
    final apply = widget.onApplyActiveProfile;
    final applied = apply != null
        ? await apply()
        : id != previous
        ? await setup.fullSetup()
        : await setup.applyProfile(force: true, silence: true);
    if (!applied ||
        container.read(currentProfileIdProvider) != id ||
        container.read(patchClashConfigProvider).mode != selection.mode) {
      return false;
    }
    _openedSlots = slots;
    _applied = (mode: selection.mode, id: id);
    if (_localChoice == (mode: selection.mode, id: id)) {
      _localChoice = null;
    }
    if (id != null && installed != null) {
      _openedProfiles[id] = installed;
      if (document == null) {
        _openedDocumentChanges.remove(id);
      } else {
        _openedDocumentChanges[id] = document;
      }
    }
    return true;
  }

  Future<void> _updateProfiles(List<Profile> profiles) async {
    if (_isUpdating == true) {
      return;
    }
    _isUpdating = true;
    final appLocalizations = context.appLocalizations;
    final profilesAction = ref.read(profilesActionProvider.notifier);
    final List<UpdatingMessage> messages = [];
    final updateProfiles = profiles.map<Future>((profile) async {
      if (profile.type != ProfileType.url) return;
      try {
        await profilesAction.updateProfile(profile, showLoading: true);
      } catch (e) {
        messages.add(
          UpdatingMessage(
            label: profile.realLabel,
            message: userFacingErrorMessage(e, appLocalizations),
          ),
        );
      }
    });
    await Future.wait(updateProfiles);
    dialogs.showFailures(messages);
    _isUpdating = false;
  }

  List<IconButtonData> _buildActions(List<Profile> profiles) {
    return profiles.isNotEmpty
        ? [
            IconButtonData(
              glyph: AppGlyphs.sync,
              onPressed: () {
                _updateProfiles(profiles);
              },
              tooltip: context.appLocalizations.update,
            ),
            IconButtonData(
              glyph: AppGlyphs.sort,
              onPressed: () {
                showSheet(
                  context: context,
                  builder: (_) {
                    return ReorderableProfilesSheet(profiles: profiles);
                  },
                );
              },
              tooltip: context.appLocalizations.profilesSort,
            ),
          ]
        : [];
  }

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (_, ref, _) {
        final appLocalizations = context.appLocalizations;
        final isLoading = ref.watch(loadingProvider(LoadingTag.profiles));
        final state = ref.watch(profilesStateProvider);
        final spacing = cardSpacingOf(context, ref.watch(viewModeProvider));
        final picker = widget.picker;
        // A first import or removal of the last profile changes the default;
        // refreshes, route changes and edits must not override a manual toggle.
        ref.listen(profilesProvider.select((items) => items.isEmpty), (_, _) {
          _receiverExpanded = null;
        });
        final expanded = _receiverExpanded ?? state.profiles.isEmpty;
        ref.watch(portalProfileSlotsProvider);
        if (PageActivityScope.isActiveOf(context)) {
          void onChoice() {
            if (ModalRoute.isCurrentOf(context) ?? true) _selectionChanged();
          }

          ref.listen(portalProfileSlotsProvider, (_, _) => onChoice());
          ref.listen(
            patchClashConfigProvider.select((c) => c.mode),
            (_, _) => onChoice(),
          );
        }
        ref.watch(profileDocumentChangesProvider);
        ref.watch(patchClashConfigProvider.select((config) => config.mode));
        final needsApply = _needsApply();
        final busy =
            _isApplying || _checkingFile != null || (_queued && needsApply);
        final interceptBack =
            busy || needsApply || isRootDestination(ref, PageLabel.profiles);
        final list = NullStatusSwitcher(
          isEmpty: state.profiles.isEmpty,
          nullStatus: NullStatus(
            label: appLocalizations.nullTip(appLocalizations.profiles),
            description: appLocalizations.nullProfileDesc,
            illustration: NullStatusIllustration.profile,
            action: AddProfileMenu(
              builder: (open) => TonalButton(
                size: TonalButtonSize.bar,
                glyph: AppGlyphs.addCircle,
                label: appLocalizations.addProfile,
                onPressed: open,
              ),
            ),
          ),
          child: _ProfilesGrid(
            profiles: state.profiles,
            currentProfileId: state.currentProfileId,
            spacing: spacing,
            revealsSelected: !picker,
            receiverExpanded: expanded,
            readHealth: widget.readHealth,
            onSelect: _selectLocal,
          ),
        );
        return CommonPopScope(
          onPop: interceptBack
              ? (_) {
                  _leave();
                  return false;
                }
              : null,
          child: CommonScaffold(
            isLoading: isLoading || busy,
            loadingIndicator: const PortalVisualFocusScope(
              child: _ApplyProgress(),
            ),
            backAction: interceptBack ? _leave : null,
            title: appLocalizations.profiles,
            backgroundColor: picker
                ? null
                : SurfaceLevel.page.colorOf(context.colorScheme),
            iconActions: picker ? const [] : _buildActions(state.profiles),
            actions: picker
                ? null
                : [
                    Semantics(
                      expanded: expanded,
                      child: IconButton(
                        key: const Key('receive-qr-toggle'),
                        tooltip: expanded
                            ? '${appLocalizations.close} ${appLocalizations.qrcode}'
                            : appLocalizations.pairingReceive,
                        isSelected: expanded,
                        color: expanded ? context.colorScheme.primary : null,
                        icon: const GlyphIcon(AppGlyphs.qrCode),
                        onPressed: () =>
                            setState(() => _receiverExpanded = !expanded),
                      ),
                    ),
                    if (state.profiles.isNotEmpty)
                      AddProfileMenu(
                        builder: (open) => IconButton(
                          tooltip: appLocalizations.addProfile,
                          onPressed: open,
                          icon: const GlyphIcon(AppGlyphs.addCircle),
                        ),
                      ),
                  ],
            body: picker || state.profiles.isNotEmpty
                ? list
                : SubscriptionShareLayout(expanded: expanded, child: list),
          ),
        );
      },
    );
  }
}

/// Only the bar's animation follows visual focus. A hidden window must not
/// pause the selection queue, or prevent the last apply from completing.
class _ApplyProgress extends StatelessWidget {
  const _ApplyProgress();

  @override
  Widget build(BuildContext context) => TickerMode(
    enabled: PortalVisualFocusScope.isActiveOf(context),
    child: const LinearProgressIndicator(),
  );
}

class _ProfilesGrid extends ConsumerStatefulWidget {
  const _ProfilesGrid({
    required this.profiles,
    required this.currentProfileId,
    required this.spacing,
    required this.revealsSelected,
    required this.receiverExpanded,
    required this.readHealth,
    required this.onSelect,
  });

  final List<Profile> profiles;
  final int? currentProfileId;
  final double spacing;
  final bool revealsSelected;
  final bool receiverExpanded;
  final SubscriptionHealthReader readHealth;
  final ValueChanged<Profile> onSelect;

  @override
  ConsumerState<_ProfilesGrid> createState() => _ProfilesGridState();
}

class _ProfilesGridState extends ConsumerState<_ProfilesGrid> {
  static const _horizontalPadding = 16.0;

  late final ScrollController _controller;
  final _selectedKey = GlobalKey();
  final _receiverKey = GlobalKey();
  var _revealed = false;

  @override
  void initState() {
    super.initState();
    _controller = sheetScrollController(context);
  }

  @override
  void didUpdateWidget(_ProfilesGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.receiverExpanded &&
        !oldWidget.receiverExpanded &&
        _controller.hasClients) {
      _controller.jumpTo(0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_revealed ||
        !widget.revealsSelected ||
        !PageActivityScope.isActiveOf(context)) {
      return;
    }
    _revealed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealSelected());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  EdgeInsets get _padding => EdgeInsets.only(
    left: _horizontalPadding,
    right: _horizontalPadding,
    top: widget.revealsSelected ? 8 : context.contentTopPadding,
    bottom: 16 + context.bottomInset,
  );

  // Measure the usable list pane, not the screen: a sidebar or a sheet can
  // leave a phone-sized viewport on a wide desktop. Larger type needs more
  // room per ticket. The picker remains a single list.
  int _columnsFor(double width) {
    if (!widget.revealsSelected) return 1;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final minimum = 380 * math.max(1.0, scale);
    // The grid depends on the pane, not on how many tickets happen to exist:
    // a lone ticket keeps one column's width instead of stretching across a
    // wide desktop window.
    return ((width - _padding.horizontal + widget.spacing) /
            (minimum + widget.spacing))
        .floor()
        .clamp(1, 4);
  }

  void _revealSelected() {
    if (!mounted || !_controller.hasClients) {
      return;
    }
    final index = widget.profiles.indexWhere(
      (profile) => profile.id == widget.currentProfileId,
    );
    if (index == -1) {
      return;
    }
    _reveal(index);
  }

  /// Scrolls until [index] is laid out, then aligns it to the viewport with its
  /// real box — URL cards are taller than [_profileItemHeight], so the fixed
  /// three-line estimate left them off-screen.
  void _reveal(int index) {
    if (!mounted || !_controller.hasClients) {
      return;
    }
    if (index == 0) {
      _controller.jumpTo(0);
      return;
    }
    final itemContext = _selectedKey.currentContext;
    if (itemContext != null && itemContext.mounted) {
      _alignSelected(itemContext);
      return;
    }
    // Not laid out yet: jump toward the card's estimated slot and retry after
    // the next frame. Advancing a full viewport at a time guarantees progress
    // until the card builds, whatever its real height.
    final position = _controller.position;
    final row = index ~/ _columnsFor(context.size!.width);
    final estimate = _profileItemHeight + widget.spacing;
    final target = math
        .max(row * estimate, position.pixels + position.viewportDimension)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (target > position.pixels) {
      _controller.jumpTo(target);
    } else {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(index));
  }

  /// Centers [itemContext]'s box in the viewport unless it already fits.
  void _alignSelected(BuildContext itemContext) {
    final box = itemContext.findRenderObject();
    if (box is! RenderBox || !box.hasSize) {
      return;
    }
    final position = _controller.position;
    final viewport = RenderAbstractViewport.of(box);
    final atTop = viewport.getOffsetToReveal(box, 0).offset;
    final atBottom = viewport.getOffsetToReveal(box, 1).offset;
    if (position.pixels >= atBottom && position.pixels <= atTop) {
      return;
    }
    _controller.jumpTo(
      viewport
          .getOffsetToReveal(box, 0.5)
          .offset
          .clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _viewport(context, _columnsFor(constraints.maxWidth)),
  );

  Widget _viewport(BuildContext context, int columns) {
    final profiles = widget.profiles;
    final rowCount = (profiles.length + columns - 1) ~/ columns;
    Widget ticket(int index) => ProfileItem(
      key: profiles[index].id == widget.currentProfileId
          ? _selectedKey
          : ValueKey(profiles[index].id),
      profile: profiles[index],
      groupValue: widget.currentProfileId,
      readHealth: widget.readHealth,
      onChanged: (_) => widget.onSelect(profiles[index]),
    );
    // A row takes the tallest ticket's real height (variants, QR, enlarged
    // text). Empty trailing cells keep an incomplete row aligned to the grid.
    Widget row(int rowIndex) {
      final first = rowIndex * columns;
      if (columns == 1) return ticket(first);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: widget.spacing,
        children: [
          for (var i = first; i < first + columns; i++)
            Expanded(
              child: i < profiles.length ? ticket(i) : const SizedBox.shrink(),
            ),
        ],
      );
    }

    final padding = _padding;
    // Reuse the ticket subtree as the viewport clips the header. Rebuilding
    // it on every pixel of scroll also interrupts keyboard traversal.
    final shortList = profiles.length > 8
        ? null
        : Column(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: widget.spacing,
            children: [for (var i = 0; i < rowCount; i++) row(i)],
          );
    // The toolbar toggles the invitation. While open it scrolls with the
    // tickets and releases the session once fully clipped.
    return Padding(
      padding: EdgeInsets.only(
        top: widget.revealsSelected ? context.contentTopPadding : 0,
      ),
      child: CustomScrollView(
        key: profilesStoreKey,
        controller: _controller,
        slivers: [
          if (widget.revealsSelected)
            SliverLayoutBuilder(
              builder: (context, constraints) {
                final height = constraints.viewportMainAxisExtent;
                // Retain exactly the measured extent when fully clipped. The
                // receiver can then release its socket, token and clock without
                // moving any of the cards. Re-entry issues a fresh invitation.
                final receiver = _receiverKey.currentContext
                    ?.findRenderObject();
                final extent = receiver is RenderSliver
                    ? receiver.geometry?.scrollExtent
                    : null;
                if (widget.receiverExpanded &&
                    extent != null &&
                    extent > 0 &&
                    constraints.scrollOffset >= extent) {
                  return SliverToBoxAdapter(
                    key: _receiverKey,
                    child: SizedBox(height: extent),
                  );
                }
                return SliverToBoxAdapter(
                  key: _receiverKey,
                  child: SubscriptionReceiver(
                    expanded: widget.receiverExpanded,
                    qrSize: (height * .65 - 224).clamp(144.0, 200.0),
                  ),
                );
              },
            ),
          if (profiles.length > 8)
            SliverPadding(
              padding: padding,
              sliver: SliverList.separated(
                itemCount: rowCount,
                separatorBuilder: (_, _) => SizedBox(height: widget.spacing),
                itemBuilder: (_, index) => row(index),
              ),
            )
          else
            SliverLayoutBuilder(
              builder: (context, constraints) {
                // Real remaining height, not an intrinsic pass over LayoutBuilders.
                final remaining =
                    constraints.viewportMainAxisExtent -
                    constraints.precedingScrollExtent -
                    padding.vertical;
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: padding,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: math.max(0, remaining),
                      ),
                      child: shortList,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class ProfileItem extends ConsumerStatefulWidget {
  final Profile profile;
  final int? groupValue;
  final void Function(int? value) onChanged;
  final SubscriptionHealthReader readHealth;
  final VariantBodyReader readVariantBody;

  const ProfileItem({
    super.key,
    required this.profile,
    required this.groupValue,
    required this.onChanged,
    this.readHealth = readSubscriptionHealth,
    this.readVariantBody = readProfileVariantBody,
  });

  @override
  ConsumerState<ProfileItem> createState() => _ProfileItemState();
}

class _ProfileItemState extends ConsumerState<ProfileItem>
    with WidgetsBindingObserver {
  Profile get profile => widget.profile;
  int? get groupValue => widget.groupValue;
  SubscriptionHealthReader get readHealth => widget.readHealth;
  void onChanged(int? id) => widget.onChanged(id);

  bool _qrVisible = false;
  bool _restoreMode = false;
  void _dismissTicket() {
    if (!mounted || (!_restoreMode && !_qrVisible)) return;
    setState(() {
      _restoreMode = false;
      _qrVisible = false;
    });
  }

  void _toggleRestore() {
    if (!mounted || ref.read(isUpdatingProvider(profile.updatingKey))) return;
    setState(() {
      _qrVisible = false;
      _restoreMode = !_restoreMode;
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!isDesktopTargetPlatform &&
        state != AppLifecycleState.resumed &&
        _qrVisible) {
      _dismissTicket();
    }
  }

  // Subscribe to page/route changes only when revealing a credential. A
  // covered ticket must not reveal it again on return to the subscriptions.
  bool get _ticketVisible =>
      PageActivityScope.isActiveOf(context) &&
      ModalRoute.isCurrentOf(context) != false;

  void _toggleQr() {
    if (!_ticketVisible) return;
    setState(() {
      _restoreMode = false;
      _qrVisible = !_qrVisible;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_qrVisible && !_ticketVisible) _qrVisible = false;
  }

  @override
  void didUpdateWidget(ProfileItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != profile.id ||
        oldWidget.profile.url != profile.url) {
      _restoreMode = false;
      _qrVisible = false;
    }
  }

  Future<void> _handleDeleteProfile(BuildContext context, WidgetRef ref) async {
    final profilesAction = ref.read(profilesActionProvider.notifier);
    final appLocalizations = context.appLocalizations;
    final users = await profilesAction.providerUsers(profile);
    final res = await dialogs.showMessage(
      title: appLocalizations.tip,
      message: TextSpan(
        text: users.isEmpty
            ? appLocalizations.deleteTip(appLocalizations.profile)
            : appLocalizations.providerInUse(
                profile.realLabel,
                users.map((item) => item.realLabel).join(', '),
              ),
      ),
      destructive: true,
      confirmText: appLocalizations.delete,
    );
    if (res != true) {
      return;
    }
    await profilesAction.deleteProfile(profile.id);
  }

  Future<void> _handlePreview(BuildContext context) async {
    unawaited(
      BaseNavigator.push<String>(context, PreviewProfileView(profile: profile)),
    );
  }

  Future updateProfile(WidgetRef ref) async {
    if (profile.type != ProfileType.url) return;
    await globalState.loadingRun(() async {
      await ref
          .read(profilesActionProvider.notifier)
          .updateProfile(profile, showLoading: true);
    }, tag: LoadingTag.profiles);
  }

  void _handleShowEditExtendPage(BuildContext context) {
    showExtend(
      context,
      builder: (context) => EditProfileView(profile: profile),
    );
  }

  SubscriptionInfo? get _subscriptionInfo =>
      profile.type == ProfileType.url ? profile.subscriptionInfo : null;

  /// Three lines, always the same three: what it is, how much is used, until when.
  /// A panel that sends no numbers still gets the shape — with dashes, never a missing line.
  List<String> _subtitle(BuildContext context) {
    if (_subscriptionInfo == null) {
      final appLocalizations = context.appLocalizations;
      return [
        switch (profile.type) {
          ProfileType.url => appLocalizations.profileTypeSubscription,
          ProfileType.file => appLocalizations.profileTypeFile,
          ProfileType.custom => appLocalizations.profileTypeCustom,
        },
      ];
    }
    final facts = SubscriptionFacts.of(profile);
    final l10n = context.appLocalizations;
    return [l10n.trafficLine(facts.traffic), l10n.expiresLine(facts.expiry)];
  }

  /// ✅ while the plan is alive, ❌ once it is not, ⏳ when the panel gave no date.
  String _statusMark() => SubscriptionFacts.of(profile).mark;

  Widget _buildTrailing(
    BuildContext context, {
    required bool isUpdating,
    bool compact = true,
  }) {
    return AnimatedSwitcher(
      duration: context.motionDuration(commonDuration),
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: AlignmentDirectional.centerEnd,
        children: [...previousChildren, ?currentChild],
      ),
      child: isUpdating
          ? const CommonCircleLoading(key: ValueKey('updating'), size: 24)
          : LastUpdateTimeText(
              key: const ValueKey('lastUpdate'),
              lastUpdateDate: profile.lastUpdateDate,
              style: AppTextStyle.footnote.of(context).toLighter,
              compact: compact,
            ),
    );
  }

  Future<void> _handleCopyLink(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: profile.url));
    if (context.mounted) {
      context.showNotifier(
        context.appLocalizations.copySuccess,
        level: MessageLevel.success,
      );
    }
  }

  Future<void> _handleExportFile(BuildContext context) async {
    final appLocalizations = context.appLocalizations;
    final res = await globalState.safeRun<bool>(() async {
      final mFile = await profile.file;
      final value = await picker.saveFile(
        profile.exportFileName,
        mFile.readAsBytesSync(),
      );
      if (value == null) return false;
      return true;
    }, title: appLocalizations.tip);
    if (res == true && context.mounted) {
      context.showNotifier(
        appLocalizations.exportSuccess,
        level: MessageLevel.success,
      );
    }
  }

  void _handlePushGenProfilePage(BuildContext context, int id) {
    BaseNavigator.push(context, ExtendView(profileId: id));
  }

  void _handlePushCustomProfilePage(BuildContext context, int id) {
    BaseNavigator.push(context, CustomProfileView(profileId: id));
  }

  void _handleEdit(BuildContext context) {
    if (profile.type == ProfileType.custom) {
      _handlePushCustomProfilePage(context, profile.id);
    } else {
      _handleShowEditExtendPage(context);
    }
  }

  List<CommonPopupMenuItem> _menuItems(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final isUrl = profile.type == ProfileType.url;
    final isCustom = profile.type == ProfileType.custom;
    return [
      if (isUrl) ...[
        CommonPopupMenuItem(
          glyph: AppGlyphs.undo,
          label: appLocalizations.restore,
          onPressed: _toggleRestore,
        ),
        if (profile.headers.fullAnnouncement?.isNotEmpty ?? false)
          CommonPopupMenuItem(
            glyph: AppGlyphs.textShort,
            label: appLocalizations.announcement,
            onPressed: () => _passport(context),
          ),
      ],
      CommonPopupMenuItem(
        glyph: AppGlyphs.edit,
        label: appLocalizations.edit,
        onPressed: () => _handleEdit(context),
      ),
      if (isCustom) ...[
        CommonPopupMenuItem(
          glyph: AppGlyphs.textShort,
          label: appLocalizations.rename,
          onPressed: () {
            renameProfile(context, ref, profile);
          },
        ),
        CommonPopupMenuItem(
          glyph: AppGlyphs.eye,
          label: appLocalizations.runtimeConfig,
          onPressed: () {
            _handlePreview(context);
          },
        ),
      ] else
        CommonPopupMenuItem(
          glyph: AppGlyphs.puzzle,
          label: appLocalizations.extend,
          onPressed: () {
            _handlePushGenProfilePage(context, profile.id);
          },
        ),
      if (isUrl)
        CommonPopupMenuItem(
          glyph: AppGlyphs.sync,
          label: appLocalizations.sync,
          onPressed: () {
            updateProfile(ref);
          },
        ),
      if (isUrl || profile.id == groupValue)
        CommonPopupMenuItem(
          glyph: AppGlyphs.info,
          label: appLocalizations.profileDetails,
          onPressed: () => isUrl
              ? _showTicketDetails(context)
              : showProfileDetailSheet(context),
        ),
      if (!isCustom)
        CommonPopupMenuItem(
          glyph: AppGlyphs.moreCircle,
          label: appLocalizations.more,
          subItems: [
            CommonPopupMenuItem(
              glyph: AppGlyphs.eye,
              label: appLocalizations.runtimeConfig,
              onPressed: () {
                _handlePreview(context);
              },
            ),
            // URL credentials are shared only through the card's explicit QR
            // button; files and custom profiles retain their existing exports.
            if (!isUrl) ...[
              CommonPopupMenuItem(
                glyph: AppGlyphs.copy,
                label: appLocalizations.copyLink,
                onPressed: () {
                  _handleCopyLink(context);
                },
              ),
              CommonPopupMenuItem(
                glyph: AppGlyphs.export,
                label: appLocalizations.exportFile,
                onPressed: () {
                  _handleExportFile(context);
                },
              ),
            ],
          ],
        ),
      CommonPopupMenuItem(
        danger: true,
        glyph: AppGlyphs.delete,
        label: appLocalizations.delete,
        onPressed: () {
          _handleDeleteProfile(context, ref);
        },
      ),
    ];
  }

  void _showTicketDetails(BuildContext context) {
    if (groupValue == profile.id) {
      showProfileDetailSheet(context);
      return;
    }
    _passport(context, allowExtend: true);
  }

  void _passport(BuildContext context, {bool allowExtend = false}) {
    final strings = context.appLocalizations;
    final identity = SubscriptionIdentity.of(profile);
    showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(identity.title),
        content: SingleChildScrollView(child: _ticketAccount(dialog, identity)),
        actions: [
          if (allowExtend)
            TextButton.icon(
              key: Key('profile-extend-${profile.id}'),
              onPressed: () {
                Navigator.pop(dialog);
                _handlePushGenProfilePage(context, profile.id);
              },
              icon: const GlyphIcon(AppGlyphs.puzzle, size: 18),
              label: Text(strings.extend),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(allowExtend ? strings.confirm : strings.close),
          ),
        ],
      ),
    );
  }

  Widget _ticketQr(BuildContext context, double side, bool busy) {
    final strings = context.appLocalizations;
    final colors = context.colorScheme;
    final visible = _qrVisible && !busy;
    final tooLong = visible && !QrCodeView.fits(profile.url);
    return InkWell(
      key: Key('profile-qr-${profile.id}'),
      mouseCursor: clickableCursor,
      customBorder: AppShape.md,
      onTap: busy ? null : _toggleQr,
      child: Semantics(
        button: true,
        enabled: !busy,
        expanded: visible,
        value: tooLong ? strings.qrcodeTooLongTip : null,
        label: '${visible ? strings.close : strings.show} ${strings.qrcode}',
        // QrCodeView's fallback and semantics would disclose the raw URL.
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (tooLong)
                  Text(
                    strings.qrcodeTooLongTip,
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: colors.onSurface),
                  )
                else if (visible)
                  QrCodeView(data: profile.url, size: side - 8)
                else
                  LayoutBuilder(
                    builder: (_, box) => GlyphIcon(
                      AppGlyphs.qrCode,
                      size: box.maxWidth * .72,
                      color: busy ? colors.onSurfaceVariant : colors.primary,
                    ),
                  ),
                const SizedBox(height: 4),
                if (tooLong) Text(strings.close),
                SizedBox.square(
                  key: const Key('profile-qr-toggle'),
                  dimension: visible ? 24 : 48,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: visible
                          ? Colors.transparent
                          : colors.primaryContainer,
                    ),
                    child: Center(
                      child: GlyphIcon(
                        visible ? AppGlyphs.eyeOff : AppGlyphs.eye,
                        size: visible ? 18 : 26,
                        color: busy
                            ? Theme.of(context).disabledColor
                            : visible
                            ? colors.primary
                            : colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _actionSize = 48.0;

  Widget _ticketActions(BuildContext context, bool busy) {
    final strings = context.appLocalizations;
    final colors = context.colorScheme;
    Widget action(String name, Glyph glyph, String label, VoidCallback run) {
      final restoring = name == 'restore' && _restoreMode;
      return IconButton(
        key: Key('profile-$name-${profile.id}'),
        tooltip: label,
        constraints: const BoxConstraints.tightFor(
          width: _actionSize,
          height: _actionSize,
        ),
        visualDensity: VisualDensity.standard,
        style: IconButton.styleFrom(
          foregroundColor: restoring
              ? colors.primary
              : name == 'delete'
              ? colors.error
              : colors.onSurfaceVariant,
          backgroundColor: restoring ? colors.primaryContainer : null,
          disabledForegroundColor: colors.onSurfaceVariant.withValues(
            alpha: .5,
          ),
        ),
        onPressed: busy
            ? null
            : () {
                if (name != 'restore') _dismissTicket();
                run();
              },
        icon: busy && name == 'refresh'
            ? const CommonCircleLoading(key: ValueKey('updating'), size: 18)
            : GlyphIcon(glyph, size: 19),
      );
    }

    return Column(
      key: Key('profile-rail-${profile.id}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        action(
          'details',
          AppGlyphs.info,
          strings.profileDetails,
          () => _showTicketDetails(context),
        ),
        action(
          'edit',
          AppGlyphs.edit,
          strings.edit,
          () => _handleEdit(context),
        ),
        action(
          'delete',
          AppGlyphs.delete,
          strings.delete,
          () => _handleDeleteProfile(context, ref),
        ),
        action(
          'restore',
          _restoreMode ? AppGlyphs.close : AppGlyphs.undo,
          _restoreMode ? strings.close : strings.restore,
          _toggleRestore,
        ),
        action(
          'refresh',
          AppGlyphs.sync,
          strings.sync,
          () => updateProfile(ref),
        ),
      ],
    );
  }

  Widget _ticket(BuildContext context, bool busy, bool failed) {
    final strings = context.appLocalizations;
    final colors = context.colorScheme;
    final headers = profile.headers;
    final facts = SubscriptionFacts.of(profile);
    final info = profile.subscriptionInfo;
    final identity = SubscriptionIdentity.of(profile);
    final title = identity.title;
    final contact = identity.email ?? identity.username;
    final account = Uri.tryParse(headers.webPageUrl ?? '');
    final showAccount =
        account != null &&
        account.isScheme('https') &&
        account.host.isNotEmpty &&
        account.userInfo.isEmpty &&
        account.toString() != profile.url;
    final ratio = info != null && info.total > 0
        ? ((info.upload + info.download) / info.total).clamp(0.0, 1.0)
        : null;
    final expired = info?.expireDate?.isBefore(DateTime.now()) ?? false;
    final meta = AppTextStyle.caption2
        .of(context)
        .copyWith(color: colors.onSurfaceVariant);
    final strong = AppTextStyle.footnote
        .of(context, emphasized: true)
        .copyWith(color: colors.onSurface);
    int? count(String key) {
      final n = int.tryParse(headers.text(key) ?? '');
      return n != null && n >= 0 ? n : null;
    }

    final used = count('subscription-devices');
    final limit =
        count('subscription-device-limit') ?? count('x-hwid-device-limit');
    void details() => _passport(context);
    Widget cell(String key, Color color, Widget child) => Material(
      color: color,
      shape: AppShape.sm,
      child: InkWell(
        mouseCursor: clickableCursor,
        key: Key('profile-$key-${profile.id}'),
        onTap: details,
        customBorder: AppShape.sm,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            child: child,
          ),
        ),
      ),
    );
    final traffic = cell(
      'summary',
      SurfaceLevel.block.colorOf(colors),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              Text(facts.traffic, style: strong),
              if (ratio != null)
                Text(
                  '${(ratio * 100).round()}%',
                  style: meta.copyWith(color: colors.primary),
                ),
            ],
          ),
          if (ratio != null) ...[
            const SizedBox(height: 5),
            Semantics(
              value: strings.trafficLine(facts.traffic),
              child: Container(
                height: 5,
                decoration: ShapeDecoration(
                  color: colors.outlineVariant,
                  shape: AppShape.full,
                ),
                child: FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: ratio,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      gradient: LinearGradient(
                        colors: [colors.secondary, colors.primary],
                      ),
                      shape: AppShape.full,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
    final expiry = cell(
      'expiry',
      colors.secondary.withValues(alpha: .10),
      Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            expired
                ? strings.profileExpired
                : strings.expiresUntil('').trim().toUpperCase(),
            style: meta.copyWith(
              color: expired ? colors.error : colors.secondary,
            ),
          ),
          Text(facts.expiry, style: strong),
        ],
      ),
    );
    final header = InkWell(
      key: Key('profile-passport-${profile.id}'),
      mouseCursor: clickableCursor,
      customBorder: AppShape.sm,
      onTap: details,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            runAlignment: WrapAlignment.center,
            spacing: 5,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    label: headers.accountStatus ?? facts.mark,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: expired || failed
                            ? colors.error
                            : info?.expireDate == null
                            ? colors.onSurfaceVariant
                            : const Color(0xFF00CFA8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      title,
                      style: AppTextStyle.headline
                          .of(context)
                          .copyWith(color: colors.onSurface),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (contact != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('•', style: meta),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        contact,
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: colors.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
    final updated = InkWell(
      key: Key('profile-updated-${profile.id}'),
      mouseCursor: clickableCursor,
      customBorder: AppShape.sm,
      onTap: busy
          ? null
          : () {
              _dismissTicket();
              updateProfile(ref);
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: failed
            ? Text(
                strings.subscriptionUpdateFailed,
                style: meta.copyWith(color: colors.error),
              )
            : profile.lastUpdateDate == null
            ? Text(strings.sync, style: meta)
            : LastUpdateTimeText(
                key: const ValueKey('lastUpdate'),
                compact: true,
                prefix: strings.ticketUpdated,
                lastUpdateDate: profile.lastUpdateDate,
                style: meta,
              ),
      ),
    );
    final modes = SubscriptionFormatsLights(
      key: ValueKey(profile.id),
      profile: profile,
      readHealth: readHealth,
      readVariantBody: widget.readVariantBody,
      ticketMode: true,
      restoreMode: _restoreMode,
    );
    return LayoutBuilder(
      key: Key(profile.id.toString()),
      builder: (context, limits) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final width = limits.maxWidth - _actionSize;
        final expanded = _qrVisible && !busy;
        // On compact phones put a revealed code above the selectors rather
        // than squeezing them into a sliver. Keep the same subtree and focus.
        final narrow = width < 324 * math.max(1.0, scale);
        final closedSide = (width * .235).clamp(68.0, 100.0);
        final openSide = narrow
            ? math.min(200.0, width)
            : math.min(192.0, width - 170);
        final duration = MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220);
        // Animate the band, not the credential. Encode once per reveal and
        // remove immediately on close, even while the paper is shrinking.
        Widget layout(BuildContext context, double progress, Widget? qr) {
          final side = closedSide + (openSide - closedSide) * progress;
          final stacked = narrow && progress > 0;
          final bodyWidth = stacked ? width : width - side;
          final room = bodyWidth - 16;
          final stub = Column(
            key: Key('profile-stub-${profile.id}'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!expanded && identity.providers.isNotEmpty)
                InkWell(
                  mouseCursor: clickableCursor,
                  onTap: details,
                  customBorder: AppShape.sm,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 6,
                      horizontal: 3,
                    ),
                    child: Column(
                      children: [
                        for (final service in identity.providers)
                          Text(
                            service,
                            style: meta,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                ),
              Center(
                child: SizedBox(width: side, child: qr),
              ),
              if (!expanded && (used != null || limit != null))
                InkWell(
                  mouseCursor: clickableCursor,
                  onTap: details,
                  customBorder: AppShape.sm,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    child: Column(
                      children: [
                        Divider(height: 12, color: colors.outlineVariant),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 3,
                          children: [
                            GlyphIcon(
                              AppGlyphs.devices,
                              size: 17,
                              color: colors.primary,
                            ),
                            Text(
                              [
                                if (used != null) '$used',
                                if (limit != null) '$limit',
                              ].join(' / '),
                              style: strong,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                        Text(
                          used == null
                              ? strings.ticketDeviceLimit
                              : strings.ticketDevices,
                          style: meta,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
          final compact = room < 216 * scale;
          final main = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (contact == null) header,
              if (compact && (ratio != null || info?.expireDate != null)) ...[
                traffic,
                const SizedBox(height: 4),
                expiry,
              ] else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 63, child: traffic),
                      const SizedBox(width: 5),
                      Expanded(flex: 37, child: expiry),
                    ],
                  ),
                ),
              const SizedBox(height: 3),
              modes,
              Row(
                children: [
                  Expanded(child: updated),
                  if (showAccount)
                    if (compact)
                      IconButton(
                        key: Key('profile-account-${profile.id}'),
                        onPressed: () => dialogs.openUrl(account.toString()),
                        tooltip: strings.account,
                        color: colors.primary,
                        icon: const GlyphIcon(AppGlyphs.openExternal, size: 16),
                      )
                    else
                      TextButton.icon(
                        key: Key('profile-account-${profile.id}'),
                        onPressed: () => dialogs.openUrl(account.toString()),
                        style: TextButton.styleFrom(
                          foregroundColor: colors.primary,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        ),
                        iconAlignment: IconAlignment.end,
                        icon: const GlyphIcon(AppGlyphs.openExternal, size: 16),
                        label: Text(
                          strings.account,
                          style: strong.copyWith(color: colors.primary),
                        ),
                      ),
                ],
              ),
            ],
          );
          return TapRegion(
            onTapOutside: _restoreMode || expanded
                ? (_) => _dismissTicket()
                : null,
            child: Material(
              color: SurfaceLevel.card.colorOf(colors),
              shape: AppShape.xl.copyWith(
                side: BorderSide(color: colors.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned(
                    right: _actionSize,
                    top: 12,
                    bottom: 12,
                    width: 1,
                    child: ColoredBox(color: colors.outlineVariant),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // An account gets the entire top line, not just
                            // the gap between the QR and the action rail.
                            if (contact != null)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: header,
                              ),
                            Stack(
                              children: [
                                if (!stacked)
                                  Positioned(
                                    left: 0,
                                    top: 0,
                                    bottom: 0,
                                    width: side,
                                    child: CustomPaint(
                                      painter: _StubPaint(
                                        colors.primary.withValues(alpha: .08),
                                        colors.outline,
                                        SurfaceLevel.page.colorOf(colors),
                                      ),
                                    ),
                                  ),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: stacked ? width : side,
                                      child: ClipRect(
                                        child: Align(
                                          heightFactor: stacked ? progress : 1,
                                          child: stub,
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: bodyWidth,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        child: main,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      _ticketActions(context, busy),
                    ],
                  ),
                ],
              ),
            ),
          );
        }

        final qr = _ticketQr(context, openSide, busy);
        final target = expanded ? 1.0 : 0.0;
        if (duration == Duration.zero) return layout(context, target, qr);
        return TweenAnimationBuilder<double>(
          duration: duration,
          curve: Curves.easeInOut,
          tween: Tween(end: target),
          builder: layout,
          child: qr,
        );
      },
    );
  }

  Widget _ticketAccount(BuildContext context, SubscriptionIdentity identity) {
    final l10n = context.appLocalizations;
    final headers = profile.headers;
    final info = profile.subscriptionInfo;
    final facts = SubscriptionFacts.of(profile);
    final dates = MaterialLocalizations.of(context);
    int? count(String name) {
      final value = int.tryParse(headers.text(name) ?? '');
      return value != null && value >= 0 ? value : null;
    }

    String? dateOf(String key) {
      final raw = headers.text(key);
      if (raw == null) return null;
      final number = int.tryParse(raw);
      final date = number == null
          ? DateTime.tryParse(raw)
          : SubscriptionInfo.fromJson({'expire': number}).expireDate;
      return date == null ? null : dates.formatMediumDate(date.toLocal());
    }

    final devices = count('subscription-devices');
    final limit =
        count('subscription-device-limit') ?? count('x-hwid-device-limit');
    final account = [
      if (identity.alias case final alias?) '${l10n.name}: $alias',
      if (identity.providers.isNotEmpty)
        '${l10n.ticketProvider}: ${identity.providers.join(' · ')}',
      if (identity.email case final email?) '${l10n.ticketEmail}: $email',
      if (identity.username case final username?) '${l10n.account}: $username',
      if (headers.accountStatus case final status? when !status.contains('://'))
        '${l10n.status}: $status',
      if (devices != null)
        '${l10n.ticketDevices}: $devices${limit == null ? '' : ' / $limit'}'
      else if (limit != null)
        '${l10n.ticketDeviceLimit}: $limit',
      if (headers.deviceLimitReached) l10n.deviceLimitReached,
      if (headers.deviceIdUnsupported) l10n.deviceIdUnsupported,
    ];
    final unlimited = headers.text('subscription-unlimited-traffic') == 'true';
    final reset = [
      if (headers.text('subscription-reset') case final policy?
          when !policy.contains('://'))
        policy,
      ?dateOf('subscription-reset-at'),
    ];
    final usage = [
      if (profile.subscriptionTrafficText case final traffic?)
        l10n.trafficLine(
          unlimited ? '$traffic / ${l10n.profileTrafficUnlimited}' : traffic,
        )
      else if (unlimited)
        l10n.trafficLine(l10n.profileTrafficUnlimited),
      // A combined counter is not evidence of separate transfers.
      if (info != null &&
          (info.upload > 0 && info.download > 0 ||
              headers.text('subscription-directional-usage') == 'true')) ...[
        '${l10n.upload}: ${info.upload.traffic.show}',
        '${l10n.download}: ${info.download.traffic.show}',
      ],
      if (count('subscription-lifetime-used') case final used?)
        '${l10n.ticketLifetimeTraffic}: ${used.traffic.show}',
      if (reset.isNotEmpty) '${l10n.filterTrafficReset}: ${reset.join(' · ')}',
      if (dateOf('subscription-last-reset') case final date?)
        '${l10n.ticketLastReset}: $date',
    ];
    final updated = profile.lastUpdateDate?.toLocal();
    final schedule = [
      if (dateOf('subscription-created') case final date?)
        '${l10n.ticketCreated}: $date',
      if (info?.expireDate != null) l10n.expiresLine(facts.expiry),
      if (updated != null)
        '${l10n.lastUpdated}: ${dates.formatMediumDate(updated)} ${TimeOfDay.fromDateTime(updated).format(context)}',
      if (headers.updateInterval case final interval?)
        '${l10n.autoUpdateInterval}: ${l10n.profileHoursFigure(interval.inHours)}',
    ];

    // Prefer named actions. Strip URLs from the news instead of printing
    // the same host in the announcement and again on a link button.
    final links = <Widget>[];
    final seen = {Uri.tryParse(profile.url)};
    void addLink(String? url, {String? label}) {
      if (url == null) return;
      final uri = Uri.tryParse(url);
      if (uri == null ||
          !uri.isScheme('https') ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          !seen.add(uri)) {
        return;
      }
      links.add(
        TextButton(
          onPressed: () => dialogs.openUrl(url),
          child: Text(label ?? uri.host),
        ),
      );
    }

    addLink(headers.webPageUrl, label: l10n.website);
    addLink(headers.supportUrl, label: l10n.support);
    addLink(headers.buyPlan?.url, label: l10n.buyPlan);
    addLink(headers.buyTraffic?.url, label: l10n.buyTraffic);
    final announcement = headers.fullAnnouncement?.replaceAllMapped(
      RegExp(r'[a-zA-Z][a-zA-Z0-9+.-]*://\S+'),
      (match) {
        addLink(match[0]);
        return '';
      },
    ).trim();
    final style = AppTextStyle.footnote.of(context);
    final sections = [
      for (final fields in [account, usage, schedule])
        if (fields.isNotEmpty)
          [for (final field in fields) Text(field, style: style)],
      if (announcement != null &&
          announcement.isNotEmpty &&
          announcement.toLowerCase() != identity.title.toLowerCase())
        [Text(announcement, style: style.toLighter)],
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        for (final (index, section) in sections.indexed) ...[
          if (index > 0) const Divider(height: 16),
          ...section,
        ],
        if (links.isNotEmpty) Wrap(children: links),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ref = this.ref;
    final isUpdating = ref.watch(isUpdatingProvider(profile.updatingKey));
    if (_qrVisible) {
      ref.listen(isUpdatingProvider(profile.updatingKey), (_, updating) {
        if (updating) _dismissTicket();
      });
      if (isDesktopTargetPlatform) {
        ref.listen(portalWindowVisualProvider.select((s) => s.visible), (
          _,
          visible,
        ) {
          if (!visible) _dismissTicket();
        });
      }
    }
    final refreshFailed = ref.watch(
      subscriptionRefreshFailuresProvider.select(
        (ids) => ids.contains(profile.id),
      ),
    );
    return ContextMenuRegion(
      menuItems: isUpdating ? null : _menuItems(context, ref),
      child: CommonCard(
        enterActionsOnRight: true,
        radius: AppCorner.xl,
        // URL subscriptions are selected through the format controls only.
        // A whole-card tap must not bypass format validation.
        onPressed: profile.type == ProfileType.url
            ? null
            : () => onChanged(profile.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (profile.type == ProfileType.url) ...[
              _ticket(context, isUpdating, refreshFailed),
            ] else
              ListItem(
                key: Key(profile.id.toString()),
                minTileHeight: _profileItemHeight,
                minVerticalPadding: listRowVerticalPadding,
                trailing: profile.type == ProfileType.custom
                    ? _GroupsCountChip(profileId: profile.id)
                    : _buildTrailing(context, isUpdating: isUpdating),
                title: _ProfileCardTitle(
                  profile: profile,
                  statusMark: _statusMark(),
                  lines: _subtitle(context),
                  refreshFailed: refreshFailed,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StubPaint extends CustomPainter {
  const _StubPaint(this.tint, this.edge, this.cut);
  final Color tint, edge, cut;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = tint;
    canvas.drawRect(Offset.zero & size, p);
    p.color = edge;
    final x = size.width;
    for (double y = 10; y < size.height - 9; y += 8) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 4), p);
    }
    p.color = cut;
    canvas.drawCircle(Offset(x, 0), 6, p);
    canvas.drawCircle(Offset(x, size.height), 6, p);
  }

  @override
  bool shouldRepaint(_StubPaint old) =>
      old.tint != tint || old.edge != edge || old.cut != cut;
}

class _ProfileCardTitle extends StatelessWidget {
  const _ProfileCardTitle({
    required this.profile,
    required this.statusMark,
    required this.lines,
    this.refreshFailed = false,
  });

  final Profile profile;
  final String statusMark;
  final List<String> lines;

  /// The last background refresh of this subscription failed and has not been
  /// followed by a success yet. A warning on the name, not on the connection:
  /// the accepted file keeps serving the tunnel.
  final bool refreshFailed;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyle.footnote.of(context).toLighter;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                profile.headers.displayName ?? profile.realLabel,
                style: AppTextStyle.headline.of(context),
                maxLines: profile.type == ProfileType.url ? null : 1,
                overflow: profile.type == ProfileType.url
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
              ),
            ),
            // The state belongs to the name, not to a column of its own: one glance at the
            // first line answers "is this subscription alive".
            if (statusMark.isNotEmpty) ...[
              const SizedBox(width: 6),
              Text(statusMark, style: style),
            ],
            if (refreshFailed) ...[
              const SizedBox(width: 6),
              Tooltip(
                message: context.appLocalizations.subscriptionUpdateFailed,
                child: const GlyphIcon(
                  AppGlyphs.warning,
                  size: 16,
                  color: Color(0xFFE06464),
                ),
              ),
            ],
          ],
        ),
        for (final line in lines) ...[
          const SizedBox(height: _infoGap),
          Text(
            line,
            style: style,
            maxLines: profile.type == ProfileType.url ? null : 1,
            overflow: profile.type == ProfileType.url
                ? TextOverflow.visible
                : TextOverflow.ellipsis,
          ),
        ],
      ],
    );
  }
}

/// Square-cornered so a lone digit never reads as a second [SelectionBadge].
class _GroupsCountChip extends ConsumerWidget {
  const _GroupsCountChip({required this.profileId});

  final int profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(profileGroupsCountProvider(profileId)).value;
    if (count == null) {
      return const SizedBox.shrink();
    }
    final colorScheme = context.colorScheme;
    return Tooltip(
      message: context.appLocalizations.proxyGroupsCount(count, count.compact),
      child: TonalChip(
        label: count.compact,
        color: colorScheme.primary.opacity15,
        foregroundColor: colorScheme.primary,
      ),
    );
  }
}

class ReorderableProfilesSheet extends ConsumerStatefulWidget {
  final List<Profile> profiles;

  const ReorderableProfilesSheet({super.key, required this.profiles});

  @override
  ConsumerState<ReorderableProfilesSheet> createState() =>
      _ReorderableProfilesSheetState();
}

class _ReorderableProfilesSheetState
    extends ConsumerState<ReorderableProfilesSheet> {
  late List<Profile> profiles;

  @override
  void initState() {
    super.initState();
    profiles = List.from(widget.profiles);
  }

  Widget _buildItem(int index) {
    final position = ItemPosition.get(index, profiles.length);
    final profile = profiles[index];
    return ReorderableDelayedDragStartListener(
      key: Key(profile.id.toString()),
      index: index,
      child: ItemPositionProvider(
        position: position,
        child: DecorationListItem(
          contentPadding: const EdgeInsets.only(left: 16),
          trailing: SortHandle(index: index),
          title: Text(profile.realLabel),
        ),
      ),
    );
  }

  void _handleSave() {
    Navigator.of(context).pop();
    final latest = ref.read(profilesProvider);
    final ids = {for (final profile in profiles) profile.id};
    ref.read(profilesProvider.notifier).reorder([
      for (final profile in profiles) ?latest.getProfile(profile.id),
      for (final profile in latest)
        if (!ids.contains(profile.id)) profile,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return CommonScaffold(
      confirmationAction: IconButtonData(
        glyph: AppGlyphs.check,
        onPressed: _handleSave,
        tooltip: context.appLocalizations.save,
      ),
      body: ReorderableListView.builder(
        buildDefaultDragHandles: false,
        padding: const EdgeInsets.symmetric(horizontal: 16).copyWith(
          top: context.contentTopPadding,
          bottom: 32 + context.bottomInset,
        ),
        proxyDecorator: (child, index, animation) {
          return commonProxyDecorator(_buildItem(index), index, animation);
        },
        onReorderItem: (oldIndex, newIndex) {
          setState(() {
            profiles = profiles.copyAndReorder(oldIndex, newIndex);
          });
        },
        itemBuilder: (_, index) {
          return _buildItem(index);
        },
        itemCount: profiles.length,
      ),
      title: appLocalizations.profilesSort,
    );
  }
}
