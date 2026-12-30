import 'dart:async';
import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/core/spill.dart';
import 'package:fl_clash/core/wireguard_import.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:path/path.dart';

class CoreController {
  static CoreController? _instance;
  late CoreHandlerInterface _interface;

  CoreController._internal() {
    if (system.isAndroid) {
      _interface = coreLib!;
    } else {
      _interface = coreService!;
    }
  }

  @visibleForTesting
  CoreController.test(this._interface) {
    _instance = this;
  }

  @visibleForTesting
  CoreController.scoped(this._interface);

  @visibleForTesting
  static void resetInstance() {
    _instance = null;
  }

  factory CoreController() {
    _instance ??= CoreController._internal();
    return _instance!;
  }

  Future<CoreLifecycleResult> start() => _interface.start();

  Future<CoreLifecycleResult> restart() => _interface.restart();

  Future<CoreLifecycleResult> close() => _interface.close();

  static Future<void> ensureHomeDir() async {
    final homePath = await appPath.homeDirPath;
    final homeDir = Directory(homePath);
    final isExists = await homeDir.exists();
    if (!isExists) {
      await homeDir.create(recursive: true);
    }
    await system.grantHomeDirAccess(homePath);
  }

  static Future<void> initGeo() async {
    final homePath = await appPath.homeDirPath;
    const geoFileNameList = [MMDB, GEOIP, GEOSITE, ASN];
    try {
      for (final geoFileName in geoFileNameList) {
        final geoFile = File(join(homePath, geoFileName));
        final isExists = await geoFile.exists();
        if (isExists) {
          continue;
        }
        final asset = 'assets/data/$geoFileName';
        // rootBundle inflates the asset on the platform thread, which Android
        // shares with the UI: the four files stall frames for over 100 ms.
        if (app case final app?) {
          await app.extractAsset(asset, geoFile.path);
          continue;
        }
        final data = await rootBundle.load(asset);
        final List<int> bytes = data.buffer.asUint8List();
        await geoFile.writeAsBytes(bytes, flush: true);
      }
    } catch (e) {
      commonPrint.log(
        'Failed to initialize geo data: $e',
        logLevel: LogLevel.error,
      );
      rethrow;
    }
  }

  Future<bool> init(int version) async {
    await ensureHomeDir();
    await initGeo();
    final homeDirPath = await appPath.homeDirPath;
    return _interface.init(InitParams(homeDir: homeDirPath, version: version));
  }

  FutureOr<bool> get isInit => _interface.isInit;

  Future<String> validateConfig(String path) async {
    final res = await _interface.validateConfig(path);
    return res;
  }

  /// An age-encrypted config is rewritten in place into its plaintext, and a
  /// share-link list into a config of its proxies.
  Future<String> validateProfile(
    String path, [
    String ageSecretKey = '',
  ]) async {
    final file = File(path);
    if (await file.isAgeEncrypted) {
      if (ageSecretKey.isEmpty) {
        throw const AgeSecretKeyRequiredException();
      }
      await file.safeWriteAsString(
        await _interface.decryptConfig(path, ageSecretKey),
      );
    }
    // A WireGuard/AmneziaWG INI that reached the validator — raw or just
    // decrypted from AGE armor — is converted here too, so the download path's
    // conversion is not the only way it can be accepted. The YAML-only core
    // validator would otherwise reject the INI it can run once converted.
    final wireGuard = wireGuardSubscriptionYaml(await file.readAsString());
    if (wireGuard != null) {
      await file.safeWriteAsString(wireGuard);
    }
    final message = await validateConfig(path);
    if (message.isEmpty) {
      return message;
    }
    final List<Map<String, dynamic>> proxies;
    try {
      proxies = await _interface.convertProxies(path);
    } on Exception {
      return message;
    }
    if (proxies.isEmpty) {
      return message;
    }
    await file.safeWriteAsString(await encodeYamlTask({'proxies': proxies}));
    return validateConfig(path);
  }

  Future<List<String>> validateProxies(List<Map<String, dynamic>> proxies) {
    if (proxies.isEmpty) {
      return Future.value(const []);
    }
    return _interface.validateProxies(proxies);
  }

  Future<List<String>> validateFilters(List<String> filters) {
    if (filters.isEmpty) {
      return Future.value(const []);
    }
    return _interface.validateFilters(filters);
  }

  Future<List<String>> encodeShareLinks(List<Map<String, dynamic>> proxies) {
    if (proxies.isEmpty) {
      return Future.value(const []);
    }
    return _interface.encodeShareLinks(proxies);
  }

  Future<Uint8List?> fetchSubscription(
    String url, {
    String userAgent = '',
    Map<String, String> headers = const {},
    void Function(Map<String, List<String>> headers)? onHeaders,
  }) {
    return _interface.fetchSubscription(
      url,
      userAgent: userAgent,
      headers: headers,
      onHeaders: onHeaders,
    );
  }

  Future<List<List<Map<String, dynamic>>>> decodeShareLinks(
    List<String> lines,
  ) {
    if (lines.isEmpty) {
      return Future.value(const []);
    }
    return _interface.decodeShareLinks(lines);
  }

  Future<String> validateConfigWithData(List<int> data) async {
    final path = await appPath.tempFilePath;
    final file = File(path);
    await file.safeWriteAsBytes(data);
    final res = await _interface.validateConfig(path);
    await File(path).safeDelete();
    return res;
  }

  Future<String> updateConfig(UpdateParams updateParams) async {
    return _interface.updateConfig(updateParams);
  }

  Future<String> setupConfig({
    required SetupParams params,
    Future<void> Function()? preloadInvoke,
  }) async {
    if (preloadInvoke == null) {
      return _interface.setupConfig(params);
    }
    final (result, _) = await (
      _interface.setupConfig(params),
      preloadInvoke(),
    ).wait;
    return result;
  }

  /// One core answer, split into the UI-sorted groups and the raw proxy data it came from.
  ///
  /// The raw map preserves the ORIGINAL member order the subscription declared, which the
  /// name/latency sort of [getProxiesGroups] reorders. Callers that need both — sorted groups
  /// for the list and original order for the fallback — must read them from the SAME snapshot,
  /// never a second fetch, or a config change between two RPCs would mix generations.
  Future<({List<Group> groups, ProxiesData raw})> getProxiesGroupsWithRaw({
    required ProxiesSortType sortType,
    required DelayMap delayMap,
    required Map<String, String> selectedMap,
    required String defaultTestUrl,
  }) async {
    final raw = await _interface.getProxies();
    final groups = await toGroupsTask(
      ComputeGroupsState(
        proxiesData: raw,
        sortType: sortType,
        delayMap: delayMap,
        selectedMap: selectedMap,
        defaultTestUrl: defaultTestUrl,
      ),
    );
    return (groups: groups, raw: raw);
  }

  Future<List<Group>> getProxiesGroups({
    required ProxiesSortType sortType,
    required DelayMap delayMap,
    required Map<String, String> selectedMap,
    required String defaultTestUrl,
  }) async {
    return (await getProxiesGroupsWithRaw(
      sortType: sortType,
      delayMap: delayMap,
      selectedMap: selectedMap,
      defaultTestUrl: defaultTestUrl,
    )).groups;
  }

  Future<ChangeProxyResult> changeProxy(ChangeProxyParams changeProxyParams) {
    return _interface.changeProxy(changeProxyParams);
  }

  /// What [groupName] was last set to, read from the Core without building
  /// groups: the pin of a group that picks by testing, empty when it has
  /// none, and the node any other group runs.
  Future<String?> groupPick(String groupName) async {
    final group = (await _interface.getProxies()).proxies[groupName];
    if (group is! Map) return null;
    return (group.containsKey('fixed') ? group['fixed'] : group['now'])
        as String?;
  }

  Future<RouteSnapshot?> watchRoute(bool watch) {
    return _interface.watchRoute(watch);
  }

  Future<RouteCheck?> checkRoutes(CheckRoutesParams params) {
    return _interface.checkRoutes(params);
  }

  Future<List<TrackerInfo>> getConnections() async {
    return _interface.getConnections();
  }

  Future<int> getConnectionCount() async {
    return _interface.getConnectionCount();
  }

  Future<void> closeConnection(String id) async {
    await _interface.closeConnection(id);
  }

  Future<void> closeConnections() async {
    await _interface.closeConnections();
  }

  Future<void> resetConnections() async {
    await _interface.resetConnections();
  }

  Future<bool> clearDnsCache() async {
    return _interface.clearDnsCache();
  }

  Future<List<ExternalProvider>> getExternalProviders() async {
    return _interface.getExternalProviders();
  }

  Future<ExternalProvider?> getExternalProvider(
    String externalProviderName,
  ) async {
    return _interface.getExternalProvider(externalProviderName);
  }

  Future<String> updateGeoData(String type) {
    return _interface.updateGeoData(type);
  }

  Future<String> sideLoadExternalProvider({
    required String providerName,
    required String path,
    required String type,
    required String data,
  }) {
    return _interface.sideLoadExternalProvider(
      providerName: providerName,
      path: path,
      type: type,
      data: data,
    );
  }

  Future<String> dumpRuleSet(String path) {
    return _interface.dumpRuleSet(path);
  }

  Future<RuleSetInfo> compileRuleSet(
    String name, {
    String url = '',
    bool skipCertVerify = false,
  }) {
    return _interface.compileRuleSet(
      name,
      url: url,
      skipCertVerify: skipCertVerify,
    );
  }

  Future<String> updateExternalProvider({required String providerName}) async {
    return _interface.updateExternalProvider(providerName);
  }

  Future<bool> startListener() async {
    return _interface.startListener();
  }

  Future<bool> stopListener() async {
    return _interface.stopListener();
  }

  Future<bool> restartListener() async {
    return _interface.restartListener();
  }

  /// The Android service alone, with no engine listener: the simple portal's path.
  Future<bool> startPortalService() async {
    return _interface.startPortalService();
  }

  Future<bool> stopPortalService() async {
    return _interface.stopPortalService();
  }

  Future<bool> restartPortalService() async {
    return _interface.restartPortalService();
  }

  Future<bool> getTunFailed() => _interface.getTunFailed();

  // Do not log the one-use decision nonce with regular method arguments.
  Future<Map<String, dynamic>> prepareTun(String choice, String nonce) async {
    final result = await _interface.invokeMethod<Map<String, dynamic>>(
      method: CoreMethod.prepareTun,
      arguments: {'choice': choice, if (nonce.isNotEmpty) 'nonce': nonce},
      timeout: const Duration(seconds: 25),
    );
    if (result == null) {
      throw const CoreMethodException(
        code: 'no_response',
        message: 'Core did not answer prepareTun',
      );
    }
    return result;
  }

  Future<Delay?> getDelay(
    String url,
    String proxyName,
    Duration timeout,
  ) async {
    return _interface.asyncTestDelay(url, proxyName, timeout);
  }

  Future<bool> forceNativeUrlTest({void Function()? onSent}) =>
      _interface.forceNativeUrlTest(onSent: onSent);

  Future<ForceNativeUrlTestGroupResult> forceNativeUrlTestGroup(
    String groupName,
  ) => _interface.forceNativeUrlTestGroup(groupName);

  Future<OutboundIpResult?> outboundIp(OutboundIpParams params) =>
      _interface.outboundIp(params);

  Future<List<ServiceCheckItem>> serviceCheck(ServiceCheckParams params) =>
      _interface.serviceCheck(params);

  Future<Map<String, dynamic>> getConfig(int id) async {
    return _readConfig(await appPath.getProfilePath(id.toString()));
  }

  Future<Map<String, dynamic>> _readConfig(String path) async {
    final data = Map<String, dynamic>.from(await _interface.getConfig(path));
    data['rules'] = data['rule'];
    data.remove('rule');
    return data;
  }

  Future<Map<String, dynamic>> getProfileOutbounds(int id) async {
    return _interface.getProfileOutbounds(
      await appPath.getProfilePath(id.toString()),
    );
  }

  Future<Map<String, dynamic>?> getProxyDefinition(String name) {
    return _interface.getProxyDefinition(name);
  }

  Future<String> buildProfile(SetupBase base, {int? autoPingInterval}) async {
    return readSpilledText(
      await _interface.buildProfile(base, autoPingInterval: autoPingInterval),
    );
  }

  Future<({ProfileBase base, String path})> getProfileBase(int id) async {
    final path = await appPath.getProfilePath(id.toString());
    final base = await _interface.getProfileBase(path);
    final config = Map<String, dynamic>.from(base.config)..remove('rule');
    return (base: base.copyWith(config: config), path: path);
  }

  Future<Traffic> getTraffic(bool onlyStatisticsProxy) async {
    return _interface.getTraffic(onlyStatisticsProxy);
  }

  Future<Traffic> getTotalTraffic(bool onlyStatisticsProxy) async {
    return _interface.getTotalTraffic(onlyStatisticsProxy);
  }

  Future<CoreMemoryStats?> getMemoryStats() async {
    return _interface.getMemoryStats();
  }

  Future<String> getCoreVersion() async {
    return _interface.getCoreVersion();
  }

  Future<bool> shutdown() => _interface.shutdown();

  void resetTraffic() {
    _interface.resetTraffic();
  }

  void startLog() {
    _interface.startLog();
  }

  void setHostActive(bool active) {
    _interface.setHostActive(active);
  }

  void stopLog() {
    _interface.stopLog();
  }

  Future<void> requestGc() async {
    await _interface.forceGc();
  }

  Future<void> crash() async {
    await _interface.crash();
  }

  Future<String> clearEffect(int profileId) async {
    return _interface.clearEffect(profileId);
  }
}

final coreController = CoreController();
