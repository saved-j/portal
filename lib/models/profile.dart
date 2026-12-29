import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/subscription_availability.dart';
import 'package:fl_clash/core/panel_api.dart';
import 'package:fl_clash/core/proxy_endpoints.dart';
import 'package:fl_clash/core/refresh_content.dart';
import 'package:fl_clash/core/refresh_generation.dart';
import 'package:fl_clash/core/retained_artifacts.dart';
import 'package:fl_clash/core/profile_rollback.dart';
import 'package:fl_clash/core/profile_rollback_rotation.dart';
import 'package:fl_clash/core/profile_restore.dart';
import 'package:fl_clash/core/profile_rollback_working.dart';
import 'package:fl_clash/core/profile_private_path.dart';
import 'package:fl_clash/core/portal_feed.dart';
import 'package:fl_clash/core/subscription_formats.dart';
import 'package:fl_clash/core/subscription_health.dart'
    show wireGuardHealth, xrayHealth, mihomoHealth;
import 'package:fl_clash/core/wireguard_import.dart';
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:yaml/yaml.dart';

import 'clash_config.dart';
import 'provider_headers.dart';

part 'generated/profile.freezed.dart';
part 'generated/profile.g.dart';

/// Only missing account fields may be filled by another usable format of the
/// same subscription. Never inherit provider controls, cookies or node data.
class _SubscriptionMetadata {
  _SubscriptionMetadata(Headers headers, Uint8List body)
    : provider = providerHeadersOf(headers.map) {
    read(headers, body);
  }

  final Map<String, String> provider;
  final _numbers = <String, int>{};

  void _userInfo(String? value) {
    final fields = SubscriptionInfo._fields(value);
    if (fields.containsKey('upload') && fields.containsKey('download')) {
      provider['subscription-directional-usage'] = 'true';
    }
    for (final entry in fields.entries) {
      _numbers.putIfAbsent(entry.key, () => entry.value);
    }
    for (final field in value?.split(';') ?? const <String>[]) {
      final pair = field.split('=');
      if (pair.length != 2) continue;
      final key = switch (pair.first.trim().toLowerCase()) {
        'email' => 'profile-email',
        'username' => 'subscription-username',
        'name' => 'subscription-name',
        'devices' => 'subscription-devices',
        'device-limit' => 'subscription-device-limit',
        'reset' => 'subscription-reset-at',
        _ => null,
      };
      if (key != null && pair.last.trim().isNotEmpty) {
        provider.putIfAbsent(key, () => pair.last.trim());
      }
    }
  }

  // Record explicit refusal flags, but never read a device-gate placeholder
  // as a usable variant. Ordinary UA-specific errors can still fall through.
  bool readProbeLimit(Response<dynamic> response) {
    final flags = ProviderHeaders(providerHeadersOf(response.headers.map));
    if (flags.deviceLimitReached) {
      provider['x-hwid-max-devices-reached'] = 'true';
    }
    if (flags.deviceIdUnsupported) provider['x-hwid-not-supported'] = 'true';
    return flags.deviceLimitReached ||
        flags.deviceIdUnsupported ||
        response.statusCode == HttpStatus.tooManyRequests;
  }

  void read(Headers headers, Uint8List body) {
    _userInfo(headers['subscription-userinfo']?.join(';'));
    for (final name in _ticketHeaderNames) {
      final value = headers[name]?.firstOrNull?.trim();
      if (value != null && value.isNotEmpty) {
        provider.putIfAbsent(name, () => value);
      }
    }
    final prefix = utf8.decode(body.take(8192).toList(), allowMalformed: true);
    for (final match in RegExp(
      r'^[ \t]*#[ \t]*([\w-]+)[ \t]*:[ \t]*([^\r\n]+)',
      multiLine: true,
    ).allMatches(prefix)) {
      final key = match[1]!.toLowerCase();
      final value = match[2]!.trim();
      if (key == 'subscription-userinfo') {
        _userInfo(value);
      } else if (_ticketHeaderNames.contains(key)) {
        provider.putIfAbsent(key, () => value);
      }
    }
    // Never walk arbitrary Xray outbounds: their email identifies a node,
    // not the person who owns the subscription.
    if (prefix.trimLeft().startsWith('{') &&
        body.length <= 1024 * 1024 &&
        (prefix.contains('"subscriptionInfo"') ||
            prefix.contains('"subscription"'))) {
      try {
        final json = jsonDecode(utf8.decode(body));
        if (json is Map<String, dynamic>) {
          final account = json['subscriptionInfo'] ?? json['subscription'];
          if (account is Map<String, dynamic>) {
            panel(PanelSubscription.fromJson(account));
          }
        }
      } on FormatException {
        // Metadata is optional; the normal config validator owns acceptance.
      }
    }
  }

  void panel(PanelSubscription? panel) {
    if (panel == null) return;
    for (final entry in panel.details.entries) {
      provider.putIfAbsent(entry.key, () => entry.value);
    }
    if (panel.expiresAt case final date?) {
      _numbers.putIfAbsent('expire', () => date.millisecondsSinceEpoch ~/ 1000);
    }
    if (panel.trafficLimit case final limit? when limit >= 0) {
      _numbers.putIfAbsent('total', () => limit);
    }
    if (panel.upload case final upload? when upload >= 0) {
      _numbers.putIfAbsent('upload', () => upload);
    }
    if (panel.download case final download? when download >= 0) {
      _numbers.putIfAbsent('download', () => download);
    }
    if (_numbers.containsKey('upload') && _numbers.containsKey('download')) {
      provider['subscription-directional-usage'] = 'true';
    }
    if (panel.trafficUsed case final used? when used >= 0) {
      if (!_numbers.containsKey('download') &&
          !_numbers.containsKey('upload')) {
        _numbers['download'] = used;
      }
    }
  }

  SubscriptionInfo get info => SubscriptionInfo.fromJson(_numbers);
}

typedef ValidateConfig =
    Future<String> Function(String path, String ageSecretKey);

/// Past DateTime's last moment, 8.64e15 ms, an expiry would throw where shown.
const _maxExpireSeconds = 8640000000000;

int _validExpire(num value) {
  if (value <= 0 || value > _maxExpireSeconds) return 0;
  // Some panels use contemporary 13-digit Unix milliseconds instead of
  // seconds. Normalize at both boundaries, including existing SQLite rows.
  if (value >= 1000000000000 && value < _maxExpireSeconds) return value ~/ 1000;
  return value.toInt();
}

@freezed
abstract class SubscriptionInfo with _$SubscriptionInfo {
  const factory SubscriptionInfo({
    @Default(0) int upload,
    @Default(0) int download,
    @Default(0) int total,
    @JsonKey(fromJson: _validExpire) @Default(0) int expire,
  }) = _SubscriptionInfo;

  factory SubscriptionInfo.fromJson(Map<String, Object?> json) =>
      _$SubscriptionInfoFromJson(json);

  factory SubscriptionInfo.formHString(String? info) =>
      SubscriptionInfo.fromJson(_fields(info));

  static Map<String, int> _fields(String? info) {
    final map = <String, int>{};
    if (info == null) return map;
    for (final field in info.split(';')) {
      final separator = field.indexOf('=');
      if (separator == -1) continue;
      final key = field.substring(0, separator).trim().toLowerCase();
      if (!const {'upload', 'download', 'total', 'expire'}.contains(key)) {
        continue;
      }
      final value = _parseCount(field.substring(separator + 1).trim());
      if (value == null) continue;
      if (key == 'expire') {
        if (value == 0 || value == -1 || _validExpire(value) > 0) {
          map[key] = value;
        }
      } else if (value >= 0) {
        map[key] = value;
      }
    }
    return map;
  }

  static int? _parseCount(String value) {
    final count = int.tryParse(value);
    if (count != null) return count;
    final decimal = double.tryParse(value);
    return decimal != null && decimal.isFinite ? decimal.truncate() : null;
  }
}

extension SubscriptionInfoExt on SubscriptionInfo {
  double? get usage =>
      total > 0 ? ((upload + download) / total).clamp(0.0, 1.0) : null;

  DateTime? get expireDate =>
      expire > 0 ? DateTime.fromMillisecondsSinceEpoch(expire * 1000) : null;
}

/// One distinct Simple-mode config a subscription URL serves, pinned to the
/// exact user-agent that produced it.
///
/// A panel answers different clients with different documents; the discovery
/// pass records each usable answer as its own variant so a later refresh can
/// ask for that answer alone instead of sweeping every client name again. The
/// [userAgent] is the *exact* string that succeeded — it is never inferred for
/// a profile that predates discovery (a legacy profile has no variants at all).
class SubscriptionVariant {
  const SubscriptionVariant({
    required this.id,
    required this.format,
    required this.userAgent,
    required this.serverCount,
    this.hasPanelRouting = false,
  });

  /// Stable within one profile; the primary xray variant is
  /// [ProfileExtension.primaryXrayVariantId].
  final String id;

  /// Which Simple-mode engine this document feeds.
  final SimplePortalFormat format;

  /// The exact user-agent whose answer this variant stores.
  final String userAgent;

  /// How many runnable servers this variant carries, for default selection.
  final int serverCount;

  /// Measured from the answer, not guessed from its user agent. Old records
  /// acquire this bit the next time their pinned body refreshes successfully.
  final bool hasPanelRouting;

  int get _clientPreference =>
      switch (userAgent.split('/').first.toLowerCase()) {
        'happ' => 3,
        'incy' => 2,
        'renoar' => 1,
        _ => 0,
      };

  bool _preferredTo(SubscriptionVariant other) {
    if (format == SimplePortalFormat.xray &&
        serverCount > 0 &&
        other.serverCount > 0) {
      if (hasPanelRouting != other.hasPanelRouting) return hasPanelRouting;
      if (_clientPreference != other._clientPreference) {
        return _clientPreference > other._clientPreference;
      }
    }
    return serverCount > other.serverCount;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'format': format.name,
    'userAgent': userAgent,
    'serverCount': serverCount,
    if (hasPanelRouting) 'hasPanelRouting': true,
  };

  /// Json serialization entry point; throws on a record this build cannot read.
  factory SubscriptionVariant.fromJson(Map<String, dynamic> json) {
    final variant = tryFromJson(json);
    if (variant == null) {
      throw const FormatException('Invalid subscription variant');
    }
    return variant;
  }

  /// Null when the record is not a variant this build understands, so a
  /// corrupt or future row is skipped rather than crashing the read.
  static SubscriptionVariant? tryFromJson(Map<String, Object?> json) {
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    final format = SimplePortalFormat.values.asNameMap()[json['format']];
    if (format == null) return null;
    final userAgent = json['userAgent'];
    return SubscriptionVariant(
      id: id,
      format: format,
      userAgent: userAgent is String ? userAgent : '',
      serverCount: (json['serverCount'] as num?)?.toInt() ?? 0,
      hasPanelRouting: json['hasPanelRouting'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SubscriptionVariant &&
      other.id == id &&
      other.format == format &&
      other.userAgent == userAgent &&
      other.serverCount == serverCount &&
      other.hasPanelRouting == hasPanelRouting;

  /// The same variant with a freshly counted [count] of runnable servers.
  SubscriptionVariant copyWithServerCount(int count, {bool? hasPanelRouting}) =>
      SubscriptionVariant(
        id: id,
        format: format,
        userAgent: userAgent,
        serverCount: count,
        hasPanelRouting: hasPanelRouting ?? this.hasPanelRouting,
      );

  @override
  int get hashCode =>
      Object.hash(id, format, userAgent, serverCount, hasPanelRouting);

  @override
  String toString() =>
      'SubscriptionVariant(${format.name} via $userAgent, $serverCount servers)';
}

@freezed
abstract class Profile with _$Profile {
  const factory Profile({
    required int id,
    @Default(ProfileType.file) ProfileType type,
    @Default('') String label,
    String? currentGroupName,
    @Default('') String url,
    @Default('') String ageSecretKey,
    DateTime? lastUpdateDate,
    required Duration autoUpdateDuration,
    SubscriptionInfo? subscriptionInfo,
    @Default(true) bool autoUpdate,
    @Default({}) Map<String, String> selectedMap,
    @Default({}) Set<String> unfoldSet,
    @Default(ExtendType.standard) ExtendType extendType,
    int? scriptId,
    String? matchTarget,
    int? order,
    @Default(ProfileOverrides())
    @JsonKey(fromJson: ProfileOverrides.safeFromJson)
    ProfileOverrides overrides,

    /// The subscription's response headers, lower-cased, see [providerHeaderNames].
    @Default({}) Map<String, String> providerHeaders,

    /// Whether downloads carry the device id headers a panel binds by.
    @Default(true) bool sendDeviceHeaders,

    /// The distinct Simple-mode configs this URL serves, each pinned to the
    /// exact user-agent that produced it. A legacy pre-080 profile has none:
    /// its user-agent was never recorded and must not be invented.
    @Default([]) List<SubscriptionVariant> subscriptionVariants,

    /// Null imports every service rule. A list is the user's explicit subset;
    /// the provider document stays intact, and the subset applies at runtime.
    List<String>? importedServiceGroups,

    /// Explicit, node-only Xray → Mihomo conversion on every refresh.
    @Default(false) bool convertXrayToNetwork,
  }) = _Profile;

  factory Profile.fromJson(Map<String, Object?> json) =>
      _$ProfileFromJson(json);

  factory Profile.normal({
    String? label,
    String url = '',
    bool sendDeviceHeaders = true,
  }) {
    final id = snowflake.id;
    return Profile(
      type: url.isEmpty ? ProfileType.file : ProfileType.url,
      label: label ?? '',
      url: url,
      id: id,
      autoUpdateDuration: defaultUpdateDuration,
      sendDeviceHeaders: sendDeviceHeaders,
    );
  }

  factory Profile.custom({String? label}) {
    return Profile(
      id: snowflake.id,
      type: ProfileType.custom,
      label: label ?? '',
      lastUpdateDate: DateTime.now(),
      autoUpdate: false,
      autoUpdateDuration: defaultUpdateDuration,
    );
  }
}

/// A profile leaving out one of the global rules its extension would add.
@freezed
abstract class DisabledRule with _$DisabledRule {
  const factory DisabledRule({required int profileId, required int ruleId}) =
      _DisabledRule;
}

extension ProfilesExt on List<Profile> {
  Profile? getProfile(int? profileId) {
    final index = indexWhere((profile) => profile.id == profileId);
    return index == -1 ? null : this[index];
  }

  Profile optimizeLabel(Profile profile) {
    return profile.copyWith(
      label: uniqueLabelFor(
        profile.label,
        fallback: profile.defaultLabel,
        taken: (label) =>
            any((item) => item.label == label && item.id != profile.id),
      ),
    );
  }
}

extension ProfileExtension on Profile {
  /// A test seam for the optional metadata probe; subscription downloads and
  /// validation are still exercised without contacting a real panel.
  @visibleForTesting
  static Future<PanelSubscription?> Function(String, Map<String, String>)?
  panelProbeForTesting;

  /// The name a person reads: the panel's title without its status sentence.
  ///
  /// Panels pack `portal-connect Статус Active 163.76 GiB | 0` into the title header, and
  /// that becomes the profile's label; showing it whole made the header and the card look
  /// broken. One getter cleans it for every screen at once.
  String get realLabel =>
      headers.displayName.takeFirstValid([label, defaultLabel]);

  String get defaultLabel {
    final host = url.webUri?.host;
    if (host == 'raw.githubusercontent.com') {
      // A raw content host is not a provider name. Avoid exposing a token from
      // the URL path when neither #profile-title nor HTTP title was supplied.
      return id.toString();
    }
    return host ?? id.toString();
  }

  String get exportFileName {
    final label = realLabel;
    final lower = label.toLowerCase();
    if (lower.endsWith('.yaml') || lower.endsWith('.yml')) {
      return label;
    }
    return '$label.yaml';
  }

  String get updatingKey => 'profile_$id';

  // In milliseconds: an interval a panel sent may pass DateTime's last moment.
  bool? get isAutoUpdateDue => switch (lastUpdateDate) {
    null => null,
    final last =>
      last.millisecondsSinceEpoch + autoUpdateDuration.inMilliseconds <
          DateTime.now().millisecondsSinceEpoch,
  };

  /// The database keeps [lastUpdateDate] only to the second.
  ({
    String url,
    String ageSecretKey,
    bool sendDeviceHeaders,
    int? lastUpdateSeconds,
  })
  get fileRevision => (
    url: url,
    ageSecretKey: ageSecretKey,
    sendDeviceHeaders: sendDeviceHeaders,
    lastUpdateSeconds: switch (lastUpdateDate) {
      final date? => date.millisecondsSinceEpoch ~/ 1000,
      null => null,
    },
  );

  Future<bool> get isMissingFile async =>
      type == ProfileType.url && !await (await _getFile(false)).exists();

  Future<File> _getFile([bool autoCreate = true]) async {
    final path = await appPath.getProfilePath(id.toString());
    final file = File(path);
    final isExists = await file.exists();
    if (!isExists && autoCreate) {
      return file.create(recursive: true);
    }
    return file;
  }

  Future<File> get file async {
    return _getFile();
  }

  /// Downloads from [url], then from the panel's fallback hosts in order; a
  /// hard failure of [url] moves the profile onto the host that answered.
  Future<Profile> update({
    required ValidateConfig validate,
    SubscriptionFetch? fetch,

    /// The same link, asked without any conversion on the way: the second core's probe has
    /// to see the body the panel sent, not the body the engine was handed.
    SubscriptionFetch? probeFetch,
    // Request order only: never changes pin ownership or storage order.
    String? preferredVariantId,
    DeviceHeaders? deviceHeaders,
    bool? fetchPanelInfo,
    bool Function()? isCurrent,
  }) async {
    // An injected transport must not silently open a second, live HTTP path.
    final usePanel =
        panelProbeForTesting != null || (fetchPanelInfo ?? fetch == null);
    fetch ??= request.getFileResponseForUrl;
    final sent = sendDeviceHeaders
        ? await (deviceHeaders ?? deviceIdentity.headers)()
        : const <String, String>{};
    final selectedAgent = subscriptionVariants
        .where((variant) => variant.id == preferredVariantId)
        .firstOrNull
        ?.userAgent;
    final Object firstError;
    final StackTrace firstTrace;
    try {
      return await _updateFrom(
        url,
        validate,
        fetch,
        sent,
        downloadTimeoutDuration,
        isCurrent,
        probeFetch ?? fetch,
        usePanel,
        selectedAgent,
      );
    } on ProfileUpdateSupersededException {
      rethrow;
    } catch (error, trace) {
      firstError = error;
      firstTrace = trace;
    }
    // The panel may refuse a device it does not know: the same link is asked once more
    // without the device headers before any fallback host is tried. The owner wants the
    // device id by default; when the panel will not serve one, the link is asked without it.
    if (sent.isNotEmpty) {
      try {
        return await _updateFrom(
          url,
          validate,
          fetch,
          const <String, String>{},
          downloadTimeoutDuration,
          isCurrent,
          probeFetch ?? fetch,
          usePanel,
          selectedAgent,
        );
      } on ProfileUpdateSupersededException {
        rethrow;
      } catch (error) {
        commonPrint.log(
          'subscription without device headers also failed: ${compactError(error)}',
          logLevel: LogLevel.warning,
        );
      }
    }
    final fallbacks = headers.fallbackUrlsOf(Uri.tryParse(url) ?? Uri());
    if (fallbacks.isEmpty) {
      Error.throwWithStackTrace(firstError, firstTrace);
    }
    final failure = hostFailureOf(firstError);
    commonPrint.log(
      'subscription host failed (${failure.name}): ${compactError(firstError)}',
      logLevel: LogLevel.warning,
    );
    for (final fallback in fallbacks) {
      try {
        final updated = await _updateFrom(
          fallback.toString(),
          validate,
          fetch,
          sent,
          fallbackTimeoutDuration,
          isCurrent,
          probeFetch ?? fetch,
          usePanel,
          selectedAgent,
        );
        commonPrint.log(
          'subscription served by ${fallback.host}'
          '${failure == HostFailure.hard ? ', profile moved there' : ''}',
        );
        return failure == HostFailure.hard
            ? updated.copyWith(url: fallback.toString())
            : updated;
      } on ProfileUpdateSupersededException {
        rethrow;
      } catch (error) {
        commonPrint.log(
          'fallback ${fallback.host} failed: ${compactError(error)}',
          logLevel: LogLevel.warning,
        );
      }
    }
    Error.throwWithStackTrace(firstError, firstTrace);
  }

  Future<Profile> _updateFrom(
    String url,
    ValidateConfig validate,
    SubscriptionFetch fetch,
    Map<String, String> headers,
    Duration timeout,
    bool Function()? isCurrent,
    SubscriptionFetch probeFetch,
    bool usePanel,
    String? selectedAgent,
  ) async {
    final Response<Uint8List> response;
    try {
      response = await fetch(url, timeout: timeout, headers: headers);
    } catch (error) {
      // One attempt, one count: the engine's own document did not arrive at all. Counted here
      // rather than at the caller because this is the request the mode depends on.
      portalFeeds.note(
        PortalFeed.engine,
        ok: false,
        reason: _attemptReason(error),
      );
      rethrow;
    }
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      portalFeeds.note(PortalFeed.engine, ok: false, reason: 'http $status');
      throw FormatException('Subscription HTTP $status');
    }
    // The same link answers differently per client, so the Simple variants are asked for
    // separately. A failure here must not fail the profile: the panel may simply not
    // serve one, and that is a red light, not an error.
    // A profile imported before variant metadata existed keeps its original
    // update path. The saved body reveals its format, not the exact client UA
    // that produced it; neither invent an agent nor disable its Xray refresh.
    var mainBody = await decompressDownload(response.data ?? Uint8List(0));
    final metadata = _SubscriptionMetadata(response.headers, mainBody);
    void checkCurrent() {
      if (isCurrent?.call() == false) {
        throw const ProfileUpdateSupersededException();
      }
    }

    checkCurrent();
    // A limit stops further requests, not processing of existing pins.
    var stopped = metadata.readProbeLimit(response);
    final panel = usePanel && !stopped ? _accountInfo(url, headers) : null;
    final legacy = lastUpdateDate != null && subscriptionVariants.isEmpty;
    final key = url.toMd5();
    final working = _workingAgents[key];
    // Prefer the selected pin unless it failed the last successful pass.
    // On cold start the saved variants themselves are the success record.
    final preferred =
        selectedAgent != null && (working?.contains(selectedAgent) ?? true)
        ? selectedAgent
        : working?.first ?? bestSimpleVariant()?.userAgent;

    Future<Response<Uint8List>?> probe(String agent) async {
      checkCurrent();
      if (stopped) return null;
      Response<Uint8List>? answer;
      try {
        answer = await probeFetch(
          url,
          timeout: timeout,
          headers: {...headers, 'User-Agent': agent},
        );
      } on ProfileUpdateSupersededException {
        rethrow;
      } catch (error) {
        if (error is DioException) {
          if (CancelToken.isCancel(error)) {
            throw const ProfileUpdateSupersededException();
          }
          if (error.response case final refused?) {
            stopped = metadata.readProbeLimit(refused);
          }
        }
        commonPrint.log('simple probe [$agent]: ${compactError(error)}');
      }
      checkCurrent();
      if (answer == null) return null;
      stopped = metadata.readProbeLimit(answer);
      return stopped ? null : answer;
    }

    final variants = legacy
        ? const <_SimpleVariantBody>[]
        : await _fetchSimpleVariants(preferred, probe, metadata);
    final legacyXray = legacy
        ? await _fetchLegacyXrayBody(preferred, probe, metadata)
        : null;
    final disposition = response.headers.value('content-disposition');
    metadata.panel(await panel);
    final providerHeaders = metadata.provider;
    if (metadata._numbers['total'] == 0) {
      providerHeaders['subscription-unlimited-traffic'] = 'true';
    }
    final statusOk = status >= 200 && status < 300;
    final xrayOnly =
        xrayHealth(utf8.decode(mainBody, allowMalformed: true)).usable &&
        (legacyXray != null ||
            variants.any(
              (item) =>
                  item.variant.format == SimplePortalFormat.xray &&
                  item.body != null,
            ));
    // An Xray-only answer is a valid Simple subscription, not a malformed
    // Mihomo document. Preserve a previously usable Network body on refresh.
    var retainedMihomo = false;
    if (xrayOnly) {
      final existing = await _getFile(false);
      if (await existing.exists()) {
        final previous = await existing.readAsBytes();
        if (mihomoHealth(utf8.decode(previous, allowMalformed: true)).usable) {
          mainBody = previous;
          retainedMihomo = true;
        }
      }
    }
    try {
      final saved =
          await copyWith(
            label: label.takeFirstValid([
              ProviderHeaders(providerHeaders).title,
              getFileNameForDisposition(disposition),
              defaultLabel,
            ]),
            subscriptionInfo: metadata.info,
            providerHeaders: providerHeaders,
            autoUpdateDuration:
                ProviderHeaders(providerHeaders).updateInterval ??
                autoUpdateDuration,
          ).saveFile(
            mainBody,
            validate: xrayOnly && !retainedMihomo
                ? (_, _) async => ''
                : _guardEmptyBody(validate),
            isCurrent: isCurrent,
            xrayBody: legacyXray?.body ?? _primaryXrayBody(variants),
            variants: [for (final item in variants) (item.variant, item.body)],
            requireNodes: !xrayOnly || retainedMihomo,
          );
      // Failed pins keep their files, but cannot win the next probe.
      final answered = {
        ?legacyXray?.agent,
        for (final item in variants)
          if (item.body != null) item.variant.userAgent,
      };
      if (answered.isNotEmpty) {
        final best = saved.bestSimpleVariant()?.userAgent;
        _workingAgents[key] = {
          if (selectedAgent != null && answered.contains(selectedAgent))
            selectedAgent,
          if (best != null && answered.contains(best)) best,
          ...answered,
        };
        if (_workingAgents.length > 64) {
          _workingAgents.remove(_workingAgents.keys.first);
        }
      }
      // A Simple-only success is not a successful Network fetch.
      portalFeeds.note(
        PortalFeed.engine,
        ok: statusOk && (!xrayOnly || retainedMihomo),
        reason: xrayOnly && !retainedMihomo ? 'no Mihomo format' : '',
      );
      return saved;
    } on ProfileUpdateSupersededException {
      // A newer update owns this profile now. That is not a failed fetch, and counting it
      // would turn a fast double-tap into a strike against the mode.
      rethrow;
    } catch (error) {
      portalFeeds.note(
        PortalFeed.engine,
        ok: false,
        reason: 'http ${response.statusCode} · ${_attemptReason(error)}',
      );
      rethrow;
    }
  }

  /// A failure in the words the count keeps: short, one line, no credentials.
  static String _attemptReason(Object error) {
    final text = compactError(error).split('\n').first.trim();
    return text.length <= 120 ? text : '${text.substring(0, 120)}…';
  }

  /// The publishing rename is sync, so nothing runs between [isCurrent] and it.
  ///
  /// [xrayBody] is the primary Simple (xray) document, kept at the `.xray.txt`
  /// sibling the Simple portal reads. [variants] carry every discovered Simple
  /// variant — the primary included — each with its own saved file; a variant
  /// whose body is null was not answered on this refresh and keeps its saved
  /// file and its place in [Profile.subscriptionVariants].
  Future<Profile> saveFile(
    Uint8List bytes, {
    required ValidateConfig validate,
    bool Function()? isCurrent,
    Uint8List? xrayBody,
    List<(SubscriptionVariant, Uint8List?)> variants = const [],
    void Function()? onUnchanged,
    bool requireNodes = false,
  }) async {
    final target = await _getFile(false);
    final staging = File('${target.path}.$uniqueId.tmp');
    final stagedXray = File('${target.path}.xray.txt.$uniqueId.tmp');
    final stagedEndpoints = File('${target.path}.endpoints.json.$uniqueId.tmp');
    // Every changed non-primary variant is staged here and published in the
    // same journal transaction as the main file, `.xray.txt` and
    // `.endpoints.json`, so a crash or a failed install restores the whole
    // generation together instead of leaving a mixed one.
    final variantWrites = <_StagedVariant>[];
    final changedVariantMembers = <String>{};
    late final Profile savedProfile;
    try {
      await target.parent.create(recursive: true);
      // The Helper Core runs as LocalSystem and only reads these files.
      // New generations inherit owner full control plus SYSTEM read/execute.
      await secureProfilePrivatePath(target.parent.path, directory: true);
      await staging.safeWriteAsBytes(bytes);
      await secureProfilePrivatePath(staging.path, directory: false);
      final message = await validate(staging.path, ageSecretKey);
      if (message.isNotEmpty) {
        throw MessageException(message);
      }
      final accepted = await staging.readAsBytes();
      final source = requireNodes ? utf8.decode(accepted, allowMalformed: true) : null;
      final document = source == null ? null : parseRefreshDocument(source);
      if (requireNodes && !documentHasRefreshNodes(document)) {
        throw const FormatException('Subscription has no provable nodes');
      }
      final sibling = File('${target.path}.xray.txt');
      final newXray = _usableXrayBody(xrayBody) ? xrayBody : null;
      final xrayChanged =
          newXray != null &&
          (!await sibling.exists() ||
              !_sameBytes(await sibling.readAsBytes(), newXray));
      final mainChanged =
          !await target.exists() ||
          !_sameBytes(await target.readAsBytes(), accepted);
      for (final (variant, body) in variants) {
        if (body == null || variant.id == primaryXrayVariantId) continue;
        final live = File(_variantFilePath(target.path, variant));
        if (!await live.exists() ||
            !_sameBytes(await live.readAsBytes(), body)) {
          final staged = File('${live.path}.$uniqueId.tmp');
          await staged.create();
          await secureProfilePrivatePath(staged.path, directory: false);
          await staged.writeAsBytes(body, flush: true);
          variantWrites.add(_StagedVariant(body, live, staged));
          changedVariantMembers.add(rollbackVariantMemberName(variant.id));
        }
      }
      final changed = mainChanged || xrayChanged || variantWrites.isNotEmpty;
      final now = DateTime.now();
      // An unchanged body can still teach an older record which UA serves
      // the routing policy. This is metadata, not a new file generation.
      savedProfile = !changed && variants.isEmpty
          ? this
          : copyWith(
              lastUpdateDate: !changed
                  ? lastUpdateDate
                  : now == lastUpdateDate
                  ? now.add(const Duration(microseconds: 1))
                  : now,
              subscriptionVariants: [
                for (final (variant, _) in variants) variant,
              ],
            );
      Future<void> backupDownload() async {
        final savedVariants = await liveRollbackVariants(target.path);
        for (final (variant, body) in variants) {
          if (variant.id != primaryXrayVariantId && body != null) {
            savedVariants[variant.id] = body;
          }
        }
        final cache = File('${target.path}.endpoints.json');
        await backupProfileDownload(
          savedProfile,
          target.path,
          files: (
            main: accepted,
            xray:
                newXray ??
                (await sibling.exists() ? await sibling.readAsBytes() : null),
            endpoints:
                (mainChanged || xrayChanged) && await stagedEndpoints.exists()
                ? await stagedEndpoints.readAsBytes()
                : await cache.exists()
                ? await cache.readAsBytes()
                : null,
          ),
          variants: savedVariants,
        );
      }

      if (isCurrent != null && !isCurrent()) {
        throw const ProfileUpdateSupersededException();
      }
      if (!changed) {
        await backupDownload();
        await _quarantine(staging);
        onUnchanged?.call();
        return savedProfile;
      }
      // Preserve the original trimmed endpoint parser for leading whitespace.
      final endpoints = source != null && source.trimLeft() == source
          ? endpointsFromDocument(document)
          : parseProxyEndpoints(source ?? utf8.decode(accepted, allowMalformed: true));
      final cache = File('${target.path}.endpoints.json');
      await stagedEndpoints.safeWriteAsString(
        jsonEncode({
          for (final entry in endpoints.entries)
            entry.key: entry.value.toJson(),
        }),
      );
      await secureProfilePrivatePath(stagedEndpoints.path, directory: false);
      if (xrayChanged) {
        await stagedXray.safeWriteAsBytes(newXray);
        await secureProfilePrivatePath(stagedXray.path, directory: false);
      }
      if (isCurrent != null && !isCurrent()) {
        throw const ProfileUpdateSupersededException();
      }
      if (await hasProfileRestoreIntent(target.path)) {
        throw StateError('pending restore must recover before refresh');
      }
      await backupDownload();
      // Retain the outgoing generation only if the core actually connected
      // with these exact bytes. A later unverified refresh must not replace the
      // last known-working rollback target.
      final connectedAt = await readLiveWorking(target.path, this);
      if (connectedAt != null ||
          await hasLiveConfigWorking(target.path, this)) {
        final nextMain = mainChanged ? accepted : await target.readAsBytes();
        final nextXray = xrayChanged
            ? newXray
            : await sibling.exists()
            ? await sibling.readAsBytes()
            : null;
        final nextVariants = await liveRollbackVariants(target.path);
        for (final (variant, body) in variants) {
          if (variant.id != primaryXrayVariantId && body != null) {
            nextVariants[variant.id] = body;
          }
        }
        final nextEndpoints = (mainChanged || xrayChanged)
            ? await stagedEndpoints.readAsBytes()
            : await cache.exists()
            ? await cache.readAsBytes()
            : null;
        final nextFiles = (
          main: nextMain,
          xray: nextXray,
          endpoints: nextEndpoints,
        );
        final changedMembers = <String>{
          if (mainChanged) 'main',
          if (xrayChanged) 'xray',
          ...changedVariantMembers,
        };
        final configMembers = <String, String>{
          'network:mihomo': 'main',
          'simple:xray:legacy': 'xray',
          'simple:wireguard:legacy': 'main',
          'simple:amneziawg:legacy': 'main',
          for (final variant in subscriptionVariants)
            'simple:${variant.format.name}:${variant.id}':
                variant.id == primaryXrayVariantId
                ? 'xray'
                : rollbackVariantMemberName(variant.id),
        };
        for (final entry in configMembers.entries) {
          if (!changedMembers.contains(entry.value) ||
              !await readLiveConfigWorking(
                target.path,
                entry.key,
                entry.value,
              )) {
            continue;
          }
          await snapshotProfileRollback(
            this,
            target.path,
            nextFiles: nextFiles,
            nextVariants: nextVariants,
            configKey: entry.key,
            configMember: entry.value,
          );
        }
        // Keep the sealed, core-confirmed previous revision while newer
        // revisions are tested. A subsequent refresh must not block the owner
        // or rotate away an unconsumed Restore target.
        if (!await hasPendingConfigRestore(target.path)) {
          await snapshotProfileRollback(
            this,
            target.path,
            connectedAt: connectedAt,
            nextFiles: nextFiles,
            nextVariants: nextVariants,
          );
        }
      }
      await RefreshGeneration.publish(target.path, [
        if (mainChanged) (live: target.path, staged: staging.path),
        if (xrayChanged) (live: sibling.path, staged: stagedXray.path),
        if (mainChanged || xrayChanged)
          (live: cache.path, staged: stagedEndpoints.path),
        for (final write in variantWrites)
          (live: write.live.path, staged: write.staged.path),
      ]);
    } catch (_) {
      for (final file in [
        staging,
        stagedXray,
        stagedEndpoints,
        for (final write in variantWrites) write.staged,
      ]) {
        await _quarantine(file);
      }
      rethrow;
    }
    for (final file in [
      staging,
      stagedXray,
      stagedEndpoints,
      for (final write in variantWrites) write.staged,
    ]) {
      await _quarantine(file);
    }
    return savedProfile;
  }

  /// The saved file a variant's body lives in: the primary xray variant keeps
  /// the `.xray.txt` name the Simple portal already reads, every other variant
  /// gets its own `.simple.<id>.txt` sibling.
  static String _variantFilePath(String base, SubscriptionVariant variant) =>
      variant.id == primaryXrayVariantId
      ? '$base.xray.txt'
      : '$base.simple.${variant.id}.txt';

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static Future<void> _quarantine(File file) async {
    try {
      if (await file.exists()) {
        final retained = Directory(
          '${file.parent.parent.path}/refresh_quarantine',
        );
        await retained.create(recursive: true);
        await file.rename(
          '${retained.path}/${file.uri.pathSegments.last}.${DateTime.now().microsecondsSinceEpoch}',
        );
        await pruneRefreshQuarantineBestEffort(retained.path);
      }
    } on FileSystemException {
      // The staging file remains available for inspection; it is never removed.
    }
  }

  /// Whether [body] is something the second core could actually run.
  ///
  /// Two shapes count: a list of share links, and a ready config the panel wrote itself
  /// (Happ and Incy are served the latter). Anything else — an error page, a broken list —
  /// must not replace what is already on disk.
  static bool _usableXrayBody(Uint8List? body) {
    if (body == null || body.isEmpty) return false;
    final text = utf8.decode(body, allowMalformed: true);
    return parseShareLinks(text).isNotEmpty ||
        parseXraySubscription(
          text,
        ).any((server) => server.address.isNotEmpty && server.port > 0);
  }

  static Future<PanelSubscription?> _accountInfo(
    String url,
    Map<String, String> headers,
  ) async {
    try {
      if (panelProbeForTesting case final probe?) {
        return await probe(url, headers);
      }
      return await PanelApi(
        subscriptionUrl: url,
        get: request.subscriptionInfo,
      ).fetch(headers: headers);
    } catch (_) {
      // Optional, subscriber-scoped metadata: no URL, headers or body in logs.
      return null;
    }
  }

  /// True when this profile has a body for the second core, without reading it whole.
  Future<bool> hasXrayFormat() async {
    final file = File(await _xraySiblingPath);
    return await file.exists() && await file.length() > 20;
  }

  /// The second core's body as text, or null when the panel never served one.
  Future<String?> readXrayFormat() async {
    final file = File(await _xraySiblingPath);
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  Future<String> get _xraySiblingPath async =>
      '${await appPath.getProfilePath(id.toString())}.xray.txt';

  /// Refuses to hand an empty download to the validator, which would otherwise accept a
  /// file that has nothing in it and replace a working config with a blank one.
  static ValidateConfig _guardEmptyBody(ValidateConfig validate) {
    return (path, key) async {
      final file = File(path);
      if (!await file.exists() || await file.length() < 16) {
        return 'empty response';
      }
      return validate(path, key);
    };
  }

  /// The id of the primary Simple variant: its body is the `.xray.txt` the
  /// Simple portal already reads.
  static const primaryXrayVariantId = 'xray-0';

  /// The saved body of one discovered Simple variant, or null when absent.
  Future<String?> readVariantFormat(SubscriptionVariant variant) async {
    final file = File(
      _variantFilePath(await appPath.getProfilePath(id.toString()), variant),
    );
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  /// The chosen variant, or prefer routing policy, then the reference client,
  /// then node count for Xray when there is no explicit choice.
  ///
  /// A manually chosen id that no longer exists resolves to null — the choice
  /// is never silently replaced by another variant. Resolving always stays
  /// within this one profile; another profile's variants are never borrowed.
  SubscriptionVariant? simpleVariantFor(
    String? variantId, {
    SimplePortalFormat format = SimplePortalFormat.xray,
  }) {
    final candidates = subscriptionVariants
        .where((variant) => variant.format == format)
        .toList();
    if (candidates.isEmpty) return null;
    if (variantId != null) {
      for (final variant in candidates) {
        if (variant.id == variantId) return variant;
      }
      return null;
    }
    var best = candidates.first;
    for (final variant in candidates.skip(1)) {
      if (variant._preferredTo(best)) best = variant;
    }
    return best;
  }

  /// The first-import default across every runnable Simple protocol. A later
  /// manual choice is stored in the slot and is never replaced by this ranking.
  SubscriptionVariant? bestSimpleVariant() {
    final candidates = subscriptionVariants.where(
      (variant) => variant.serverCount > 0,
    );
    SubscriptionVariant? best;
    for (final variant in candidates) {
      if (best == null || variant.serverCount > best.serverCount) {
        best = variant;
      }
    }
    // Retain the existing cross-protocol choice. Within Xray a larger list
    // of bare links must not displace the panel's split-routing document.
    return best?.format == SimplePortalFormat.xray
        ? simpleVariantFor(null)
        : best;
  }

  /// Asks the same link for every Simple-mode variant it serves.
  ///
  /// On the first import (a fresh profile with no saved variants) every
  /// supported client name is asked once and each distinct usable answer
  /// becomes a variant, pinned to the exact name that produced it. On every
  /// later refresh only the saved names are asked — one request each, no
  /// sweep. A failed, empty or malformed answer preserves the variant and its
  /// live body.
  Future<List<_SimpleVariantBody>> _fetchSimpleVariants(
    String? preferred,
    _ProbeAgent probe,
    _SubscriptionMetadata metadata,
  ) async {
    final agents = subscriptionVariants.isEmpty
        ? xrayUserAgentCandidates
        : subscriptionVariants.map((v) => v.userAgent);
    // Fetch the preferred UA early, but consume its answer in the original
    // order: that order owns metadata precedence, deduplication and file IDs.
    final first = agents.contains(preferred) ? preferred : null;
    final early = first != null ? await probe(first) : null;
    Future<_ParsedSimpleBody?> answerFor(String agent) async {
      final response = agent == first ? early : await probe(agent);
      if (response == null) return null;
      return _parseSimpleAnswer(response, metadata, agent);
    }

    final results = subscriptionVariants.isEmpty
        ? await _discoverVariants(answerFor)
        : await _refreshSavedVariants(answerFor);
    _noteXray(results);
    return results;
  }

  // Session-only hints per link. Do not retain credential-bearing URLs.
  static final _workingAgents = <String, Set<String>>{};

  // Only pre-080 subscriptions use this historical flow. Their chosen UA was
  // never persisted, so preserve the old retry/notes behavior on refresh and
  // leave subscriptionVariants empty; new imports use pinned variants above.
  Future<({String agent, Uint8List body})?> _fetchLegacyXrayBody(
    String? preferred,
    _ProbeAgent probe,
    _SubscriptionMetadata metadata,
  ) async {
    var note = 'no client name was answered';
    ({String agent, Uint8List body})? fallback;
    var hasNotes = false;
    final remembered = xrayUserAgentCandidates.contains(preferred)
        ? preferred
        : null;
    final agents = [
      ?remembered,
      ...xrayUserAgentCandidates.where((agent) => agent != remembered),
    ];
    for (final agent in agents) {
      final response = await probe(agent);
      if (response == null) continue;
      try {
        final status = response.statusCode ?? 0;
        if (status < 200 || status >= 300) {
          note = 'http $status';
          continue;
        }
        final raw = response.data;
        final body = raw == null
            ? null
            : _decodedBody(raw, response.headers.value('content-encoding'));
        final text = body == null
            ? ''
            : utf8.decode(body, allowMalformed: true);
        final format = detectFormat(text);
        final servers = body != null && format == SubscriptionFormat.xray
            ? _xrayServerCount(body)
            : 0;
        note =
            'http $status ${format?.name ?? 'no format'} '
            '${servers == 0 ? 'no servers' : '$servers servers'}';
        commonPrint.log(
          'xray probe [$agent]: http=$status bytes=${body?.length ?? 0} '
          'format=${format?.name ?? 'none'} servers=$servers '
          'ct=${response.headers.value('content-type')} '
          'ce=${response.headers.value('content-encoding')}',
        );
        if (body != null && format == SubscriptionFormat.xray && servers > 0) {
          metadata.read(response.headers, body);
          final configs = parseXraySubscription(text);
          if (configs.any(_hasPanelRouting)) {
            portalFeeds.note(PortalFeed.xray, ok: true);
            return (agent: agent, body: body);
          }
          // Descriptions are useful, but never at the cost of a panel route.
          if (!hasNotes && configs.any((server) => server.described)) {
            hasNotes = true;
            fallback = (agent: agent, body: body);
          }
          fallback ??= (agent: agent, body: body);
        }
      } catch (error) {
        note = _attemptReason(error);
        commonPrint.log('xray probe [$agent]: ${compactError(error)}');
      }
    }
    if (fallback != null) {
      portalFeeds.note(PortalFeed.xray, ok: true);
      return fallback;
    }
    portalFeeds.note(PortalFeed.xray, ok: false, reason: note);
    return null;
  }

  /// Records one xray-feed attempt from the discovery or refresh results.
  static void _noteXray(List<_SimpleVariantBody> results) {
    final answered = results.any(
      (item) =>
          item.variant.format == SimplePortalFormat.xray && item.body != null,
    );
    portalFeeds.note(
      PortalFeed.xray,
      ok: answered,
      reason: answered ? '' : 'no client name was answered',
    );
  }

  /// Sweeps the supported client names once and keeps one variant per distinct
  /// answer. Two names that answer with the same runnable document collapse into
  /// one variant — a difference only in the display-only `meta` block does not
  /// count — while any difference in credentials, transport or options keeps the
  /// answers apart, so nothing runnable is ever folded into another config.
  Future<List<_SimpleVariantBody>> _discoverVariants(
    Future<_ParsedSimpleBody?> Function(String) answerFor,
  ) async {
    final byBody = <String, _SimpleVariantBody>{};
    for (final agent in xrayUserAgentCandidates) {
      final answer = await answerFor(agent);
      if (answer == null) continue;
      final key = _variantKey(answer.format, answer.body);
      final found = _SimpleVariantBody(
        variant: SubscriptionVariant(
          id: '',
          format: answer.format,
          userAgent: agent,
          serverCount: answer.serverCount,
          hasPanelRouting: answer.hasPanelRouting,
        ),
        body: answer.body,
      );
      final existing = byBody[key];
      byBody[key] = existing == null
          ? found
          : _mergeCosmeticDuplicate(existing, found);
    }
    final ordinals = <SimplePortalFormat, int>{};
    return [
      for (final item in byBody.values)
        _SimpleVariantBody(
          variant: SubscriptionVariant(
            id:
                '${item.variant.format.name}-'
                '${ordinals.update(item.variant.format, (value) => value + 1, ifAbsent: () => 0)}',
            format: item.variant.format,
            userAgent: item.variant.userAgent,
            serverCount: item.variant.serverCount,
            hasPanelRouting: item.variant.hasPanelRouting,
          ),
          body: item.body,
        ),
    ];
  }

  /// Refreshes each saved variant with only its pinned agent. A variant the
  /// panel no longer answers is kept, with its saved body untouched.
  Future<List<_SimpleVariantBody>> _refreshSavedVariants(
    Future<_ParsedSimpleBody?> Function(String) answerFor,
  ) async {
    final refreshed = <_SimpleVariantBody>[];
    for (final variant in subscriptionVariants) {
      final answer = await answerFor(variant.userAgent);
      refreshed.add(
        answer == null || answer.format != variant.format
            ? _SimpleVariantBody(variant: variant)
            : _SimpleVariantBody(
                variant: variant.copyWithServerCount(
                  answer.serverCount,
                  hasPanelRouting: answer.hasPanelRouting,
                ),
                body: answer.body,
              ),
      );
    }
    return refreshed;
  }

  /// One download for [agent], accepted only as a runnable Simple document.
  /// WireGuard INI is converted to the core's existing YAML representation.
  static _ParsedSimpleBody? _parseSimpleAnswer(
    Response<Uint8List> response,
    _SubscriptionMetadata metadata,
    String agent,
  ) {
    try {
      final status = response.statusCode ?? 0;
      if (status < 200 || status >= 300) {
        commonPrint.log('simple probe [$agent]: http $status');
        return null;
      }
      final raw = response.data;
      final body = raw == null
          ? null
          : _decodedBody(raw, response.headers.value('content-encoding'));
      final text = body == null ? '' : utf8.decode(body, allowMalformed: true);
      final parsed = body == null ? null : _parseSimpleBody(body, text);
      commonPrint.log(
        'simple probe [$agent]: http=$status bytes=${body?.length ?? 0} '
        'format=${parsed?.format.name ?? 'none'} '
        'servers=${parsed?.serverCount ?? 0}',
      );
      if (parsed != null) metadata.read(response.headers, body!);
      return parsed;
    } catch (error) {
      commonPrint.log('simple probe [$agent]: ${compactError(error)}');
    }
    return null;
  }

  // An implicit first proxy is enough to run a complete JSON document, but
  // just having a listener does not give it priority over actual panel rules.
  static bool _hasPanelRouting(XrayServerConfig server) {
    final routing = server.config['routing'];
    final rules = routing is Map ? routing['rules'] : null;
    return rules is List && rules.isNotEmpty && xrayHasPanelRoute(server.config);
  }

  static _ParsedSimpleBody? _parseSimpleBody(Uint8List body, String text) {
    if (detectFormat(text) == SubscriptionFormat.xray) {
      final servers = parseXraySubscription(text);
      final count = servers.isEmpty
          ? parseShareLinks(text).length
          : servers.length;
      if (count > 0) {
        return _ParsedSimpleBody(
          SimplePortalFormat.xray,
          body,
          count,
          hasPanelRouting: servers.any(_hasPanelRouting),
        );
      }
    }
    try {
      final yaml = wireGuardSubscriptionYaml(text) ?? text;
      final health = wireGuardHealth(yaml);
      if (!health.usable) return null;
      final proxies = (loadYaml(yaml) as Map)['proxies'] as List;
      final amnezia = proxies.any(
        (node) => node is Map && node['amnezia-wg-option'] != null,
      );
      return _ParsedSimpleBody(
        amnezia ? SimplePortalFormat.amneziawg : SimplePortalFormat.wireguard,
        Uint8List.fromList(utf8.encode(yaml)),
        health.serverCount,
      );
    } on FormatException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// The body of the first xray variant, the one `.xray.txt` stores.
  static Uint8List? _primaryXrayBody(List<_SimpleVariantBody> variants) {
    for (final item in variants) {
      // A failed refresh must keep this UA's last good routing document.
      // Alternates have their own files and never own the primary sibling.
      if (item.variant.id == primaryXrayVariantId) return item.body;
    }
    return null;
  }

  /// How many runnable servers a Simple body actually holds. A link list and a
  /// ready client config are both read; either counts, never both.
  static int _xrayServerCount(Uint8List body) {
    final text = utf8.decode(body, allowMalformed: true);
    final servers = parseXraySubscription(text);
    if (servers.isNotEmpty) return servers.length;
    return parseShareLinks(text).length;
  }

  /// The identity of a variant body: what the core would actually run.
  ///
  /// An Xray client config is compared canonically — `meta` dropped, object
  /// keys sorted, list order kept — because `meta` only feeds the display line:
  /// the parser reads `serverDescription`/`serverFlag` there, and the document
  /// handed to the engine drops the key, so two bodies differing only in it run
  /// the same servers. Every other key, credentials and transport included,
  /// stays. A share-link list, or any body that is not a JSON config, keeps byte
  /// identity, and so does every WireGuard/AmneziaWG YAML body.
  static String _variantKey(SimplePortalFormat format, Uint8List body) {
    if (format == SimplePortalFormat.xray) {
      final canonical = _canonicalXrayBody(body);
      if (canonical != null) return '${format.name}:json:$canonical';
    }
    return '${format.name}:bytes:${base64Encode(body)}';
  }

  static String? _canonicalXrayBody(Uint8List body) {
    try {
      final decoded = jsonDecode(utf8.decode(body));
      final items = decoded is List ? decoded : [decoded];
      if (items.isEmpty || items.any((item) => item is! Map)) return null;
      return jsonEncode([
        for (final item in items) _canonicalXrayConfig(item as Map),
      ]);
    } catch (_) {
      return null;
    }
  }

  /// One config with the display-only `meta` removed. Nested objects keep their
  /// own `meta` (only the top-level block is cosmetic), list order is preserved,
  /// and object keys are sorted so key order alone never splits a document.
  static Map<String, Object?> _canonicalXrayConfig(Map item) {
    final entries = <MapEntry<String, Object?>>[
      for (final entry in item.entries)
        if (entry.key != 'meta')
          MapEntry<String, Object?>(
            '${entry.key}',
            _canonicalJson(entry.value),
          ),
    ]..sort((a, b) => a.key.compareTo(b.key));
    return Map<String, Object?>.fromEntries(entries);
  }

  static Object? _canonicalJson(Object? value) {
    if (value is Map) {
      final entries = <MapEntry<String, Object?>>[
        for (final entry in value.entries)
          MapEntry<String, Object?>(
            '${entry.key}',
            _canonicalJson(entry.value),
          ),
      ]..sort((a, b) => a.key.compareTo(b.key));
      return Map<String, Object?>.fromEntries(entries);
    }
    if (value is List) return [for (final item in value) _canonicalJson(item)];
    return value;
  }

  /// The one variant two runnable-identical answers become. The first answer's
  /// variant identity and place are kept; a body carrying the panel's
  /// description wins, because that is the line the owner reads, and the
  /// user-agent pinned to that body travels with it.
  static _SimpleVariantBody _mergeCosmeticDuplicate(
    _SimpleVariantBody a,
    _SimpleVariantBody b,
  ) {
    final preferOther =
        b.body != null &&
        (a.body == null ||
            (!_hasXrayNotes(a.body) && _hasXrayNotes(b.body)) ||
            (!_hasDisplayMeta(a.body) && _hasDisplayMeta(b.body)));
    final owner = preferOther ? b : a;
    return _SimpleVariantBody(
      variant: SubscriptionVariant(
        id: a.variant.id,
        format: a.variant.format,
        userAgent: owner.body != null
            ? owner.variant.userAgent
            : a.variant.userAgent,
        hasPanelRouting: owner.variant.hasPanelRouting,
        serverCount: owner.body != null
            ? owner.variant.serverCount
            : a.variant.serverCount,
      ),
      body: owner.body ?? a.body,
    );
  }

  /// True when the body carries the panel's own description for a server.
  static bool _hasXrayNotes(Uint8List? body) {
    if (body == null) return false;
    try {
      return parseXraySubscription(
        utf8.decode(body, allowMalformed: true),
      ).any((server) => server.described);
    } catch (_) {
      return false;
    }
  }

  /// True when the body carries a display-only `meta` block with content (the
  /// flag/description line). When two answers describe the same servers, the one
  /// still carrying those fields is the richer body to keep.
  static bool _hasDisplayMeta(Uint8List? body) {
    if (body == null) return false;
    try {
      final decoded = jsonDecode(utf8.decode(body));
      final items = decoded is List ? decoded : [decoded];
      return items.any((item) {
        if (item is! Map) return false;
        final meta = item['meta'];
        if (meta is! Map) return false;
        return '${meta['serverDescription'] ?? ''}'.trim().isNotEmpty ||
            '${meta['serverFlag'] ?? ''}'.trim().isNotEmpty;
      });
    } catch (_) {
      return false;
    }
  }

  /// The body with the compression the panel declared applied to it.
  ///
  /// Byte responses are handed over as they arrived: gzip is not decoded for us, and the
  /// parser then sees a stream it cannot read. A body that cannot be decoded is returned as
  /// it came, so a wrong header costs nothing more than the attempt.
  static Uint8List _decodedBody(Uint8List body, String? encoding) {
    final declared = (encoding ?? '').toLowerCase();
    try {
      if (declared.contains('gzip')) {
        return Uint8List.fromList(GZipCodec().decode(body));
      }
      if (declared.contains('deflate')) {
        return Uint8List.fromList(ZLibCodec().decode(body));
      }
    } catch (error) {
      commonPrint.log('body decompression failed: ${compactError(error)}');
    }
    return body;
  }
}

/// A discovered or refreshed Simple variant and, when the panel answered, its
/// decoded body. A null body means the variant was not answered this pass and
/// its saved file is preserved.
class _SimpleVariantBody {
  const _SimpleVariantBody({required this.variant, this.body});

  final SubscriptionVariant variant;
  final Uint8List? body;
}

class _ParsedSimpleBody {
  const _ParsedSimpleBody(
    this.format,
    this.body,
    this.serverCount, {
    this.hasPanelRouting = false,
  });

  final bool hasPanelRouting;

  final SimplePortalFormat format;
  final Uint8List body;
  final int serverCount;
}

/// A variant body being moved into place next to the main file.
class _StagedVariant {
  _StagedVariant(this.body, this.live, this.staged);

  final Uint8List body;
  final File live;
  final File staged;
}

typedef _ProbeAgent = Future<Response<Uint8List>?> Function(String agent);

typedef SubscriptionFetch =
    Future<Response<Uint8List>> Function(
      String url, {
      Duration timeout,
      Map<String, String> headers,
    });

typedef DeviceHeaders = Future<Map<String, String>> Function();

const fallbackTimeoutDuration = Duration(seconds: 10);

// Only user-facing subscription facts may be inherited from a Simple
// response. Never inherit provider controls or the caller's device identity.
const _ticketHeaderNames = {
  'profile-email',
  'subscription-email',
  'x-user-email',
  'x-subscription-email',
  'subscription-name',
  'profile-name',
  'x-subscription-name',
  'subscription-username',
  'profile-username',
  'x-user-name',
  'subscription-devices',
  'subscription-device-limit',
  'x-hwid-device-limit',
  'subscription-status',
  'subscription-reset',
  'subscription-reset-at',
  'subscription-last-reset',
  'subscription-created',
  'subscription-lifetime-used',
  'announce',
  'support-url',
  'profile-title',
  'profile-web-page-url',
  'x-hwid-max-devices-reached',
  'x-hwid-not-supported',
};

const providerHeaderNames = {
  ..._ticketHeaderNames,
  'profile-update-interval',
};

const providerHeaderPrefix = 'flclashx-';

/// The subscription's own headers, keys lower-cased, first value kept.
Map<String, String> providerHeadersOf(Map<String, List<String>> headers) {
  return {
    for (final MapEntry(:key, :value) in headers.entries)
      if (value.isNotEmpty)
        if (providerHeaderNames.contains(key.toLowerCase()) ||
            key.toLowerCase().startsWith(providerHeaderPrefix))
          key.toLowerCase(): value.first,
  };
}
