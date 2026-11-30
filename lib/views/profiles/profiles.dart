import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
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
import 'edit.dart';
import 'subscription_facts.dart';
import 'subscription_lights.dart';
import 'preview.dart';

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
  });

  /// Clears the bar and opens at the top, for switching profiles from a sheet.
  final bool picker;

  /// The format lights' reader, injectable so a test can show them without files.
  final SubscriptionHealthReader readHealth;

  @override
  ConsumerState<ProfilesView> createState() => _ProfilesViewState();
}

class _ProfilesViewState extends ConsumerState<ProfilesView> {
  bool _isUpdating = false;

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
        return CommonScaffold(
          isLoading: isLoading,
          title: appLocalizations.profiles,
          iconActions: picker ? const [] : _buildActions(state.profiles),
          actions: state.profiles.isEmpty || picker
              ? null
              : [
                  AddProfileMenu(
                    builder: (open) => IconButton(
                      tooltip: appLocalizations.addProfile,
                      onPressed: open,
                      icon: const GlyphIcon(AppGlyphs.addCircle),
                    ),
                  ),
                ],
          body: NullStatusSwitcher(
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
              readHealth: widget.readHealth,
            ),
          ),
        );
      },
    );
  }
}

class _ProfilesGrid extends ConsumerStatefulWidget {
  const _ProfilesGrid({
    required this.profiles,
    required this.currentProfileId,
    required this.spacing,
    required this.revealsSelected,
    required this.readHealth,
  });

  final List<Profile> profiles;
  final int? currentProfileId;
  final double spacing;
  final bool revealsSelected;
  final SubscriptionHealthReader readHealth;

  @override
  ConsumerState<_ProfilesGrid> createState() => _ProfilesGridState();
}

class _ProfilesGridState extends ConsumerState<_ProfilesGrid> {
  static const _horizontalPadding = 16.0;

  late final ScrollController _controller;
  final _selectedKey = GlobalKey();
  var _revealed = false;

  @override
  void initState() {
    super.initState();
    _controller = sheetScrollController(context);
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
    top: context.contentTopPadding,
    bottom: 16 + context.bottomInset,
  );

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
    final itemContext = _selectedKey.currentContext;
    if (itemContext != null && itemContext.mounted) {
      _alignSelected(itemContext);
      return;
    }
    // Not laid out yet: jump toward the card's estimated slot and retry after
    // the next frame. Advancing a full viewport at a time guarantees progress
    // until the card builds, whatever its real height.
    final position = _controller.position;
    final estimate = _profileItemHeight + widget.spacing;
    final target = math.max(
      index * estimate,
      position.pixels + position.viewportDimension,
    ).clamp(position.minScrollExtent, position.maxScrollExtent);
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
  Widget build(BuildContext context) {
    final profiles = widget.profiles;
    // One full-width column at every size: a subscription row carries three
    // lines and its format lights, which a narrow grid cell clipped.
    return ListView.separated(
      key: profilesStoreKey,
      controller: _controller,
      padding: _padding,
      itemCount: profiles.length,
      separatorBuilder: (_, _) => SizedBox(height: widget.spacing),
      itemBuilder: (context, index) {
        final profile = profiles[index];
        return ProfileItem(
          key: profile.id == widget.currentProfileId
              ? _selectedKey
              : ValueKey(profile.id),
          profile: profile,
          groupValue: widget.currentProfileId,
          readHealth: widget.readHealth,
          onChanged: (profileId) {
            ref.read(currentProfileIdProvider.notifier).value = profileId;
          },
        );
      },
    );
  }
}

class ProfileItem extends ConsumerWidget {
  final Profile profile;
  final int? groupValue;
  final void Function(int? value) onChanged;
  final SubscriptionHealthReader readHealth;

  const ProfileItem({
    super.key,
    required this.profile,
    required this.groupValue,
    required this.onChanged,
    this.readHealth = readSubscriptionHealth,
  });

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
      if (profile.id == groupValue)
        CommonPopupMenuItem(
          glyph: AppGlyphs.info,
          label: appLocalizations.profileDetails,
          onPressed: () => showProfileDetailSheet(context),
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
            // The QR is how a subscription moves to another device without the link ever
            // being readable on screen: it stays for subscriptions. Copying the link as
            // text and exporting the file are gone — those hand out a credential in the
            // clear. A hand-built profile keeps both, since its content is the owner's own.
            if (isUrl)
              CommonPopupMenuItem(
                glyph: AppGlyphs.qrCode,
                label: appLocalizations.qrcode,
                onPressed: () {
                  dialogs.showQrCode(
                    title: profile.realLabel,
                    data: profile.url,
                    message: appLocalizations.shareQrcodeTip,
                  );
                },
              )
            else ...[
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isUpdating = ref.watch(isUpdatingProvider(profile.updatingKey));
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
        // URL subscriptions choose a future mode through their format indicators. A tap on
        // the card must not reassign the active core or bypass format validation.
        onPressed: profile.type == ProfileType.url
            ? null
            : () => onChanged(profile.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (profile.type == ProfileType.url) ...[
              Padding(
                key: Key(profile.id.toString()),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final facts = _ProfileCardTitle(
                      profile: profile,
                      statusMark: _statusMark(),
                      lines: _subtitle(context),
                      refreshFailed: refreshFailed,
                    );
                    final assignment = Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          context.appLocalizations.subscriptionUsageModes,
                          style: AppTextStyle.footnote.of(context),
                        ),
                        const SizedBox(height: 8),
                        SubscriptionFormatsLights(
                          profile: profile,
                          readHealth: readHealth,
                        ),
                      ],
                    );
                    if (constraints.maxWidth >= 600) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: facts),
                          const SizedBox(width: 24),
                          Expanded(child: assignment),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [facts, const SizedBox(height: 12), assignment],
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton.icon(
                      key: Key('profile-refresh-${profile.id}'),
                      onPressed: isUpdating ? null : () => updateProfile(ref),
                      icon: const GlyphIcon(AppGlyphs.sync, size: 18),
                      label: Text(context.appLocalizations.sync),
                    ),
                    _buildTrailing(
                      context,
                      isUpdating: isUpdating,
                      compact: false,
                    ),
                  ],
                ),
              ),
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
