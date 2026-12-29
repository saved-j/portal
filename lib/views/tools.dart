import 'dart:async';

import 'package:fl_clash/agent/access.dart';
import 'package:fl_clash/agent/gateway.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/about.dart';
import 'package:fl_clash/views/access.dart';
import 'package:fl_clash/views/backup_and_restore.dart';
import 'package:fl_clash/views/config/general.dart';
import 'package:fl_clash/views/hotkey.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'config/advanced.dart';
import 'config/custom_resources.dart';
import 'dashboard/portal_controls.dart'
    show portalAvailabilityProvider, simpleIntroRequests;
import 'developer.dart';
import 'disclaimer.dart';
import 'theme.dart';
import 'dashboard/portal_stage.dart';
import 'tutorial/portal_tutorial.dart';

class ToolsView extends ConsumerStatefulWidget {
  const ToolsView({super.key});

  @override
  ConsumerState<ToolsView> createState() => _ToolViewState();
}

class _ToolViewState extends ConsumerState<ToolsView> {
  Widget _buildNavigationMenuItem(
    NavigationItem navigationItem,
    WidgetRef ref,
    {required bool isRootDestination}
  ) {
    // A destination which is currently a root tab must be selected through
    // the shared navigation state.  Otherwise the page view and sidebar keep
    // showing their previous tab.  Hidden destinations remain Tools children:
    // Tools is their corresponding sidebar tab on this layout.
    if (!isRootDestination) {
      return ListItem.open(
        leading: GlyphIcon(navigationItem.glyph),
        title: Text(navigationItem.label.label),
        widget: navigationItem.builder(context),
        forceFull: navigationItem.modes.contains(NavigationItemMode.moreFull),
      );
    }
    return ListItem(
      leading: GlyphIcon(navigationItem.glyph),
      title: Text(navigationItem.label.label),
      trailing: const GlyphIcon(AppGlyphs.chevronForward),
      onTap: () => ref
          .read(currentPageLabelProvider.notifier)
          .toPage(navigationItem.label),
    );
  }

  Widget _getOtherList(bool enableDeveloperMode) {
    return generateSection(
      title: context.appLocalizations.other,
      items: [
        if (!system.isTV) const _TutorialItem(),
        const _DisclaimerItem(),
        if (enableDeveloperMode) const _DeveloperItem(),
        if (system.supportsAgentAccess) const _AgentAccessItem(),
        const _InfoItem(),
      ],
    );
  }

  Widget _getSettingList() {
    final appLocalizations = context.appLocalizations;
    return generateSection(
      title: appLocalizations.settings,
      items: [
        const _LocaleItem(),
        const _ThemeItem(),
        const _BackupItem(),
        if (system.isDesktop) const _HotkeyItem(),
        if (system.isAndroid) const _AccessItem(),
        const _AdvancedConfigItem(),
        const _CustomResourcesItem(),
        const _GeneralItem(),
      ],
      footer: [
        if (system.isAndroid) appLocalizations.accessControlDesc,
        appLocalizations.advancedConfigDesc,
        appLocalizations.customProfileResourcesDesc,
      ].join('\n'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final developerMode = ref.watch(
      appSettingProvider.select((state) => state.developerMode),
    );
    final items = [
      Consumer(
        builder: (_, ref, _) {
          final state = ref.watch(moreToolsSelectorStateProvider);
          final rootDestinations = ref.watch(
            currentNavigationItemsStateProvider.select(
              (state) => state.value.map((item) => item.label).toSet(),
            ),
          );
          final controller = ref.watch(
            patchClashConfigProvider.select(
              (state) => state.externalController,
            ),
          );
          if (state.navigationItems.isEmpty) {
            return Container();
          }
          return generateSection(
            items: [
              for (final item in state.navigationItems) ...[
                _buildNavigationMenuItem(
                  item,
                  ref,
                  isRootDestination: rootDestinations.contains(item.label),
                ),
                if (item.label == PageLabel.resources && controller.isNotEmpty)
                  const _DashboardItem(),
              ],
            ],
          );
        },
      ),
      _getSettingList(),
      _getOtherList(developerMode),
    ];
    return CommonScaffold(
      title: context.appLocalizations.tools,
      body: Builder(
        builder: (context) => ListView.builder(
          key: toolsStoreKey,
          itemCount: items.length,
          itemBuilder: (_, index) => items[index],
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: context.sectionsTopPadding,
            bottom: 20 + context.bottomInset,
          ),
        ),
      ),
    );
  }
}

class _AgentAccessItem extends ConsumerWidget {
  const _AgentAccessItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final enabled = ref.watch(
      appSettingProvider.select((s) => s.agentAccessEnabled),
    );
    void open() => unawaited(
      showDialog<void>(context: context, builder: (_) => const AgentAccess()),
    );
    void toggle(bool? value) {
      if (value == null || value == enabled) return;
      ref
          .read(appSettingProvider.notifier)
          .update((s) => s.copyWith(agentAccessEnabled: value));
      if (value) open();
    }

    final gateway = ref.watch(agentGatewayProvider);
    return ListItem(
      leading: const GlyphIcon(AppGlyphs.cpu),
      title: Text(l.agentAccess),
      subtitle: ListenableBuilder(
        listenable: gateway,
        builder: (_, _) => Text(switch (gateway.phase) {
          AgentPhase.off => l.agentSummary,
          AgentPhase.starting => l.agentStarting,
          AgentPhase.waiting => l.agentWaiting,
          AgentPhase.pending => l.agentPermissions,
          AgentPhase.approved => l.agentGranted,
          AgentPhase.stopped => l.agentStopped,
        }),
      ),
      trailing: Checkbox(
        key: const Key('agent-access-checkbox'),
        semanticLabel: l.agentAccess,
        value: enabled,
        onChanged: toggle,
      ),
      onTap: open,
    );
  }
}

class _DashboardItem extends ConsumerWidget {
  const _DashboardItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (controller, secret) = ref.watch(
      patchClashConfigProvider.select(
        (state) => (state.externalController, state.secret),
      ),
    );
    final url = zashboardUrl(controller, secret: secret);
    return ListItem(
      leading: const GlyphIcon(AppGlyphs.zashboard),
      title: const Text('Zashboard'),
      subtitle: Text(controller),
      trailing: const GlyphIcon(AppGlyphs.link),
      onTap: () => unawaited(launchUrl(Uri.parse(url))),
    );
  }
}

class _LocaleItem extends ConsumerWidget {
  const _LocaleItem();

  String _getLocaleString(BuildContext context, Locale? locale) {
    if (locale == null) return context.appLocalizations.defaultText;
    return locale.label;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(
      appSettingProvider.select((state) => state.locale),
    );
    final currentLocale = getLocaleForString(locale);
    // The pick lands once the menu has flown back, when this row may be gone.
    final settings = ref.read(appSettingProvider.notifier);
    return ListItem<Locale?>.options(
      leading: const GlyphIcon(AppGlyphs.language),
      title: Text(context.appLocalizations.language),
      options: [null, ...AppLocalizations.delegate.supportedLocales],
      onChanged: (Locale? locale) {
        settings.update((state) => state.copyWith(locale: locale?.toString()));
      },
      textBuilder: (locale) => _getLocaleString(context, locale),
      value: currentLocale,
    );
  }
}

class _ThemeItem extends StatefulWidget {
  const _ThemeItem();

  @override
  State<_ThemeItem> createState() => _ThemeItemState();
}

class _ThemeItemState extends State<_ThemeItem> {
  int _taps = 0;
  DateTime? _lastTap;

  void _countTap(PointerDownEvent _) {
    final now = DateTime.now();
    final last = _lastTap;
    _lastTap = now;
    if (last == null || now.difference(last) > const Duration(milliseconds: 700)) {
      _taps = 1;
    } else {
      _taps += 1;
    }
    if (_taps >= 5) {
      _taps = 0;
      unawaited(revealPortalSpaceUnlock120());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _countTap,
      child: ListItem.open(
        leading: const GlyphIcon(AppGlyphs.paintbrush),
        title: Text(context.appLocalizations.theme),
        widget: const ThemeView(),
      ),
    );
  }
}

class _BackupItem extends StatelessWidget {
  const _BackupItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.cloudSync),
      title: Text(context.appLocalizations.backupAndRestore),
      widget: const BackupAndRestore(),
    );
  }
}

class _HotkeyItem extends StatelessWidget {
  const _HotkeyItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.keyboard),
      title: Text(context.appLocalizations.hotkeyManagement),
      widget: const HotKeyView(),
    );
  }
}

class _AccessItem extends ConsumerWidget {
  const _AccessItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Same root/sidebar destination as the dashboard's Access entry: Access
    // replaces the page instead of being pushed on top of Settings, so Back
    // follows the one destination route.
    return ListItem(
      leading: const GlyphIcon(AppGlyphs.appsList),
      title: Text(context.appLocalizations.accessControl),
      trailing: const GlyphIcon(AppGlyphs.chevronForward),
      onTap: () => unawaited(
        openRootDestination(
          context,
          ref,
          PageLabel.access,
          (_) => const AccessView(),
        ),
      ),
    );
  }
}

class _GeneralItem extends StatelessWidget {
  const _GeneralItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.settings),
      title: Text(context.appLocalizations.general),
      widget: const GeneralView(),
    );
  }
}

class _AdvancedConfigItem extends StatelessWidget {
  const _AdvancedConfigItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.wrench),
      title: Text(context.appLocalizations.advancedConfig),
      widget: const AdvancedConfigView(),
    );
  }
}

class _CustomResourcesItem extends StatelessWidget {
  const _CustomResourcesItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.customize),
      title: Text(context.appLocalizations.customProfileResources),
      widget: const CustomResourcesView(),
    );
  }
}

class _DisclaimerItem extends StatelessWidget {
  const _DisclaimerItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.gavel),
      title: Text(context.appLocalizations.disclaimer),
      widget: const DisclaimerView(),
    );
  }
}

class _InfoItem extends StatelessWidget {
  const _InfoItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.info),
      title: Text(context.appLocalizations.about),
      widget: const AboutView(),
    );
  }
}

class _DeveloperItem extends StatelessWidget {
  const _DeveloperItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.cpu),
      title: Text(context.appLocalizations.developerMode),
      widget: const DeveloperView(),
    );
  }
}

class _TutorialItem extends ConsumerWidget {
  const _TutorialItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Each mode owns its tutorial: the network walk for the network mode, the simple
    // portal's intro for the simple mode. The item is greyed when the enabled mode has
    // nothing to teach — a walk without a runnable engine, an intro without xray.
    final mode = ref.watch(patchClashConfigProvider.select((c) => c.mode));
    final availability = ref.watch(portalAvailabilityProvider);
    final slots = ref.watch(portalProfileSlotsProvider);
    final networkReady = mode == Mode.rule && availability.engine.available;
    final simpleReady = mode == Mode.global &&
        availability.xray.available &&
        slots.simpleProfileFormat == SimplePortalFormat.xray;
    final teachable = networkReady || simpleReady;
    final item = Opacity(
      opacity: teachable ? 1.0 : 0.5,
      child: ListItem(
        leading: const GlyphIcon(AppGlyphs.sparkle),
        title: Text(context.appLocalizations.tutorialStart),
        onTap: teachable
            ? () {
                // The tutorial runs over the working screen, framing its switch and tiles — not
                // over this settings page. Leave it first so the controls it points at are the
                // visible ones.
                ref.read(currentPageLabelProvider.notifier).toPage(
                  PageLabel.dashboard,
                );
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  // The Tools page stays mounted after switching tabs.  Start
                  // the overlay from Dashboard instead, so its targets and
                  // the selected sidebar destination always describe the same
                  // screen.
                  final dashboardContext =
                      const GlobalObjectKey(PageLabel.dashboard).currentContext;
                  if (dashboardContext != null && dashboardContext.mounted) {
                    _startTutorialForActiveMode(dashboardContext, ref);
                  }
                });
              }
            : null,
      ),
    );
    if (teachable) return item;
    return Tooltip(
      message: context.appLocalizations.tutorialUnavailableSplitTunnel,
      child: item,
    );
  }

  /// Opens the tutorial of the enabled mode: the network walk in the network
  /// mode, the simple portal's intro in the simple mode.
  void _startTutorialForActiveMode(BuildContext context, WidgetRef ref) {
    final mode = ref.read(patchClashConfigProvider).mode;
    if (mode == Mode.rule) {
      unawaited(showPortalTutorial(context));
    } else if (mode == Mode.global) {
      simpleIntroRequests.value++;
    }
  }
}
