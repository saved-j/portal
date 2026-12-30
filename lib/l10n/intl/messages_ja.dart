// DO NOT EDIT. This is code generated via package:intl/generate_localized.dart
// This is a library that provides messages for a ja locale. All the
// messages from the main program should be duplicated here with the same
// function name.

// Ignore issues from commonly used lints in this file.
// ignore_for_file:unnecessary_brace_in_string_interps, unnecessary_new
// ignore_for_file:prefer_single_quotes,comment_references, directives_ordering
// ignore_for_file:annotate_overrides,prefer_generic_function_type_aliases
// ignore_for_file:unused_import, file_names, avoid_escaping_inner_quotes
// ignore_for_file:unnecessary_string_interpolations, unnecessary_string_escapes

import 'package:intl/intl.dart';
import 'package:intl/message_lookup_by_library.dart';

final messages = new MessageLookup();

typedef String MessageIfAbsent(String messageStr, List<dynamic> args);

class MessageLookup extends MessageLookupByLibrary {
  String get localeName => 'ja';

  static String m0(count) => "${count} 件選択済み";

  static String m1(name) => "${name} をローカルプロキシに追加しました";

  static String m2(name) => "${name} はすでにローカルプロキシにあります";

  static String m3(count, skipped) => "${count}件を追加、${skipped}件は既存のためスキップ";

  static String m4(detail) => "データを消去できませんでした：${detail}";

  static String m5(code) =>
      "Windows が FlClashCore.exe の実行を拒否しました（エラー ${code}）。スマート アプリ コントロールや AppLocker などのアプリ制御ポリシーは未署名のプログラムをブロックします。ポリシーで Portal を許可するか、ポリシーを無効にしてから再試行してください。";

  static String m6(name) =>
      "アプリの起動が2回連続で完了しませんでした。クラッシュループを断ち切るため、プロファイル ${name} の選択を解除し、今回の自動セットアップをスキップしました。いつでも選択し直せます。";

  static String m7(count, label) =>
      "${Intl.plural(count, other: 'カスタム設定はサブルールに対応していないため、SUB-RULE ルール ${label} 件を破棄しました')}";

  static String m8(message) => "コアがこのプロキシを解析できません：${message}";

  static String m9(proxy, target) =>
      "${proxy} は ${target} 経由で接続しますが、${target} から再び ${proxy} に戻るため、ループになります";

  static String m10(name) => "名前 ${name} は他のプロキシまたはプロキシグループで使用されています";

  static String m11(path) => "プロキシグループが循環参照しています：${path}";

  static String m12(name) =>
      "空グループのフォールバックはプロキシである必要がありますが、${name} は存在しないかプロキシグループです";

  static String m13(name, message) => "${name}は有効な正規表現ではありません：${message}";

  static String m14(name) => "ダイヤラープロキシ ${name} が存在しません";

  static String m15(names) => "次のプロキシプロバイダーは存在しません：${names}";

  static String m16(names) => "次のプロキシまたはポリシーは存在しません：${names}";

  static String m17(name) => "${name} は組み込みポリシー名のため使用できません";

  static String m18(count) => "${count} 件に問題があり、プロファイルの適用に失敗する可能性があります";

  static String m19(count) => "${count} 日前";

  static String m20(count) => "${count} 日前";

  static String m21(label) => "選択した${label}を削除してもよろしいですか？";

  static String m22(label) => "この${label}を削除してもよろしいですか？";

  static String m23(label) => "${label}の詳細";

  static String m24(name) => "${name} 経由の接続が使用元のプロキシに戻るため、接続を中止しました";

  static String m25(label) => "${label}は空にできません";

  static String m26(reason) => "サブスクリプションをダウンロードできませんでした: ${reason}";

  static String m27(label) => "${label}はすでに存在します";

  static String m28(value) => "有効期限: ${value}";

  static String m29(value) => "${value} まで";

  static String m30(address) => "外部コントローラーを有効にすると、${address} でコアを制御できます。";

  static String m31(count) => "${count} 件が失敗しました";

  static String m32(label, message) => "${label}：${message}";

  static String m33(name) => "${name} はすでに最新です";

  static String m34(name) => "${name} を更新しました";

  static String m35(count) => "${count} 個";

  static String m36(count) => "${count} 件タイムアウト";

  static String m37(action) => "「${action}」で使用中です。保存するとこちらに移動します。";

  static String m38(modifiers) => "${modifiers} のいずれかを含めてください";

  static String m39(count) => "${count} 時間前";

  static String m40(count) => "${count} 時間前";

  static String m41(target) => "${target} は無効なポリシーです";

  static String m42(proxyName) => "${proxyName} は無効なプロキシです";

  static String m43(providerName) => "${providerName} は無効なプロキシプロバイダーです";

  static String m44(ruleSet) => "${ruleSet} は無効なルールセットです";

  static String m45(subRule) => "${subRule} は無効な SUB_RULE です";

  static String m46(count) => "${count} 件";

  static String m47(line, message) => "${line}行目：${message}";

  static String m48(appName) =>
      "1. システム設定 > プライバシーとセキュリティ を開く\n2. 位置情報サービス を選択\n3. リストで ${appName} を見つけてチェックを入れる\n\n設定が完了したらアプリに戻ると、通常どおり使用できます。ご協力ありがとうございます。";

  static String m49(label, max) => "${label}は最大${max}文字です";

  static String m50(size) => "${size} を解放しました";

  static String m51(count) => "${count} 分前";

  static String m52(count) => "${count} 分前";

  static String m53(count) => "${count} か月前";

  static String m54(count) => "${count} か月前";

  static String m55(code) =>
      "サーバーがアクセスを拒否しました（HTTP ${code}）。リンクの期限切れか、認証情報が誤っている可能性があります";

  static String m56(code) => "サーバーがリクエストを拒否しました（HTTP ${code}）";

  static String m57(code) =>
      "このアドレスには何も見つかりませんでした（HTTP ${code}）。URL が正しいか確認してください";

  static String m58(detail) => "ネットワークリクエストに失敗しました：${detail}";

  static String m59(code) => "サーバーで問題が発生しました（HTTP ${code}）。しばらくしてから再試行してください";

  static String m60(label) => "${label}はまだありません";

  static String m61(label, min, max) => "${label}は${min}から${max}の範囲で指定してください";

  static String m62(label) => "${label}は数値である必要があります";

  static String m63(host) =>
      "${host} に送信しますか？送信するサブスクリプションにチェックを入れるか、リンクを入力してそのリンクだけを送信してください。転送は暗号化されないため、信頼できるローカルネットワークのみを使用してください。";

  static String m64(label) => "${label} は 1024〜49151 の範囲で指定してください";

  static String m65(port) => "ポート ${port}";

  static String m66(count) => "ほか ${count} 件";

  static String m67(reason) => "このモードは利用できません: ${reason}";

  static String m68(reason) => "どちらのモードも利用できません: ${reason}";

  static String m69(reason) => "ポータルを開けませんでした: ${reason}";

  static String m70(count) => "連続失敗回数: ${count}";

  static String m71(reason) => "ポータルを切り替えられませんでした: ${reason}";

  static String m72(name) => "プロファイル ${name} を追加しました";

  static String m73(days) => "${days} 日";

  static String m74(hours) => "${hours} 時間";

  static String m75(total) => "残り / ${total}";

  static String m76(minutes) => "${minutes} 分";

  static String m77(date) => "${date} まで";

  static String m78(label, profiles) =>
      "${label} は ${profiles} でまだ使用されており、削除するとそれらが正常に動作しなくなります。削除してもよろしいですか？";

  static String m79(count, label) =>
      "${Intl.plural(count, other: 'プロキシ ${label} 件')}";

  static String m80(name, count) => "${name} など${count}件のプロキシ";

  static String m81(removed) =>
      "次のプロキシが削除されます：${removed}。名前を変えた行は新しいプロキシとして扱われ、削除されたプロキシを参照するカスタムプロファイルでは見つからないと表示されます。適用しますか？";

  static String m82(removed, added) =>
      "次のプロキシが削除されます：${removed}。次のプロキシが追加されます：${added}。名前を変えた行は新しいプロキシとして扱われ、削除されたプロキシを参照するカスタムプロファイルでは見つからないと表示されます。適用しますか？";

  static String m83(name) => "${name} は MATCH の宛先です。オフや削除の前に別の宛先を選んでください";

  static String m84(name) => "${name} は追加したルールの宛先です。オフや削除の前にルールの宛先を変えてください";

  static String m85(name) => "このプロファイルに ${name} がありません";

  static String m86(name) => "${name} はこのプロファイルで既に使われている名前です";

  static String m87(name) => "${name} はプロバイダーからノードを取得しており、チェーンはまだ対応していません";

  static String m88(name) => "${name} には direct など、他のホップ経由で接続できないプロキシがあります";

  static String m89(name) => "${name} のフィルターには、このアプリがまだ読めない構文が使われています";

  static String m90(label) =>
      "${label} はこのプロファイルのルール、プロキシグループ、ダイヤラープロキシ、DNS または NTP からまだ参照されており、削除するとそれらの参照は無効になります。削除してもよろしいですか？";

  static String m91(count, label) =>
      "${Intl.plural(count, other: 'プロキシグループ ${label} 件')}";

  static String m92(count, label) =>
      "${Intl.plural(count, other: 'ルール ${label} 件')}";

  static String m93(appName) => "${appName}（セーフモード）";

  static String m94(count) => "${count} 秒";

  static String m95(count) => "${count} 件が有効";

  static String m96(count) => "${count} 件に問題";

  static String m97(count) => "設定 ${count} 件";

  static String m98(link) => "${link} からプロキシを読み取れませんでした";

  static String m99(adapter) => "${adapter} でインターネット共有が有効です。どの方法でトンネルを開始しますか？";

  static String m100(label) => "${label}は1項目のみ指定できます";

  static String m101(value) => "並べ替え: ${value}";

  static String m102(value) => "${value} KB/s";

  static String m103(days) => "サブスクリプションはあと ${days} 日で終了します";

  static String m104(hours) => "サブスクリプションはあと ${hours} 時間で終了します";

  static String m105(minutes) => "サブスクリプションはあと ${minutes} 分で終了します";

  static String m106(count) => "保存ファイル内のサーバー: ${count}";

  static String m107(format) => "このサブスクリプションには ${format} プロファイルがありません。";

  static String m108(count) => "${count} ノード";

  static String m109(value) => "トラフィック: ${value}";

  static String m110(value) => "ピーク ${value}";

  static String m111(value) => "累計 ${value}";

  static String m112(transport) => "${transport} リクエストヘッダー";

  static String m113(index, total) => "${index} / ${total}";

  static String m114(time) =>
      "更新に失敗しました。サブスクリプションはオフラインで動作を続けます。次回の試行は ${time} です。";

  static String m115(label) => "${label}はURLである必要があります";

  static String m116(appName) => "${appName} の VPN 接続が許可されませんでした";

  static String m117(count) => "${count} 年前";

  static String m118(count) => "${count} 年前";

  final messages = _notInlinedMessages(_notInlinedMessages);
  static Map<String, Function> _notInlinedMessages(_) => <String, Function>{
    "about": MessageLookupByLibrary.simpleMessage("アプリについて"),
    "aboutBuiltOn": MessageLookupByLibrary.simpleMessage("ベース"),
    "aboutChat": MessageLookupByLibrary.simpleMessage("💬 チャット"),
    "aboutContributors": MessageLookupByLibrary.simpleMessage("コントリビューター"),
    "aboutCores": MessageLookupByLibrary.simpleMessage("コア"),
    "aboutPortal": MessageLookupByLibrary.simpleMessage("ポータル"),
    "aboutPortalNetworkCore": MessageLookupByLibrary.simpleMessage(
      "ポータルネットワークコア",
    ),
    "aboutSite": MessageLookupByLibrary.simpleMessage("🌐 ウェブサイト"),
    "aboutSubscribe": MessageLookupByLibrary.simpleMessage("💳 購読する"),
    "aboutTelegramSupport": MessageLookupByLibrary.simpleMessage(
      "📱 Telegram サポート",
    ),
    "aboutVkSupport": MessageLookupByLibrary.simpleMessage("📱 VK サポート"),
    "accessControl": MessageLookupByLibrary.simpleMessage("アクセス制御"),
    "accessControlAllow": MessageLookupByLibrary.simpleMessage("Allow"),
    "accessControlAllowDesc": MessageLookupByLibrary.simpleMessage(
      "選択したアプリのみVPNを経由します",
    ),
    "accessControlDeny": MessageLookupByLibrary.simpleMessage("Deny"),
    "accessControlDesc": MessageLookupByLibrary.simpleMessage(
      "アクセス制御では、プロキシを利用するアプリを選びます。",
    ),
    "accessControlDisabledDesc": MessageLookupByLibrary.simpleMessage(
      "アプリアクセス制御は無効です",
    ),
    "accessControlNetworkOnly": MessageLookupByLibrary.simpleMessage(
      "アプリごとのアクセス制御はネットワークポータルに適用されます。シンプルポータルはシステムプロキシを使用するため、アプリごとに通信を分けることはできません。",
    ),
    "accessControlNotAllowDesc": MessageLookupByLibrary.simpleMessage(
      "選択したアプリはVPNから除外されます",
    ),
    "accessControlProxyOnly": MessageLookupByLibrary.simpleMessage(
      "TUN を使用しない場合、アプリ一覧の設定はシステムプロキシを使用する接続にのみ適用されます。",
    ),
    "accessControlSelectedCount": m0,
    "accessControlSettings": MessageLookupByLibrary.simpleMessage("アクセス制御の設定"),
    "accessPresetOfferMessage": MessageLookupByLibrary.simpleMessage(
      "ロシアのアプリを例外に追加しますか？銀行、行政サービス、通販サイトは VPN 経由の接続を拒否することがあるため、これらのアプリは直接接続します。",
    ),
    "account": MessageLookupByLibrary.simpleMessage("アカウント"),
    "action": MessageLookupByLibrary.simpleMessage("アクション"),
    "actionDelayTest": MessageLookupByLibrary.simpleMessage("すべての遅延をテスト"),
    "actionDirectMode": MessageLookupByLibrary.simpleMessage("ダイレクトモード"),
    "actionGlobalMode": MessageLookupByLibrary.simpleMessage("グローバルモード"),
    "actionMode": MessageLookupByLibrary.simpleMessage("モード切替"),
    "actionProxy": MessageLookupByLibrary.simpleMessage("システムプロキシ"),
    "actionRuleMode": MessageLookupByLibrary.simpleMessage("ルールモード"),
    "actionStart": MessageLookupByLibrary.simpleMessage("開始/停止"),
    "actionTun": MessageLookupByLibrary.simpleMessage("TUN"),
    "actionUpdateProfiles": MessageLookupByLibrary.simpleMessage("プロファイルを更新"),
    "actionView": MessageLookupByLibrary.simpleMessage("表示/非表示"),
    "add": MessageLookupByLibrary.simpleMessage("追加"),
    "addCustomProxy": MessageLookupByLibrary.simpleMessage("プロキシを追加"),
    "addFilters": MessageLookupByLibrary.simpleMessage("フィルターを追加"),
    "addNodes": MessageLookupByLibrary.simpleMessage("ノードを追加"),
    "addOverrideEntry": MessageLookupByLibrary.simpleMessage("上書き項目を追加"),
    "addProfile": MessageLookupByLibrary.simpleMessage("プロファイルを追加"),
    "addProfileFromClipboard": MessageLookupByLibrary.simpleMessage(
      "クリップボードからプロファイルを追加",
    ),
    "addProxyChain": MessageLookupByLibrary.simpleMessage("チェーンを追加"),
    "addProxyChainHop": MessageLookupByLibrary.simpleMessage("中継を追加"),
    "addProxyGroup": MessageLookupByLibrary.simpleMessage("プロキシグループを追加"),
    "addRule": MessageLookupByLibrary.simpleMessage("ルールを追加"),
    "addSettingEntry": MessageLookupByLibrary.simpleMessage("設定項目を追加"),
    "addSsid": MessageLookupByLibrary.simpleMessage("SSIDを追加"),
    "addToLocalProxies": MessageLookupByLibrary.simpleMessage("ローカルプロキシに追加"),
    "addedRules": MessageLookupByLibrary.simpleMessage("追加ルール"),
    "addedToLocalProxies": m1,
    "additionalParameters": MessageLookupByLibrary.simpleMessage("追加パラメータ"),
    "additionalPrefix": MessageLookupByLibrary.simpleMessage("名前のプレフィックス"),
    "additionalSuffix": MessageLookupByLibrary.simpleMessage("名前のサフィックス"),
    "address": MessageLookupByLibrary.simpleMessage("アドレス"),
    "addressHelp": MessageLookupByLibrary.simpleMessage("WebDAVサーバーのアドレス"),
    "addressTip": MessageLookupByLibrary.simpleMessage(
      "有効なWebDAVアドレスを入力してください",
    ),
    "advancedConfig": MessageLookupByLibrary.simpleMessage("詳細設定"),
    "advancedConfigDesc": MessageLookupByLibrary.simpleMessage(
      "詳細設定には、ネットワーク、DNS、追加ルール、スクリプトがあります。",
    ),
    "ageEncryptedProfile": MessageLookupByLibrary.simpleMessage("暗号化されたプロファイル"),
    "ageSecretKey": MessageLookupByLibrary.simpleMessage("age 秘密鍵"),
    "ageSecretKeyRequiredTip": MessageLookupByLibrary.simpleMessage(
      "このプロファイルは age で暗号化されており、復号には age 秘密鍵が必要です",
    ),
    "agentAccess": MessageLookupByLibrary.simpleMessage("エージェントのアクセス"),
    "agentActive": MessageLookupByLibrary.simpleMessage(
      "この画面を閉じても、Portal の実行中はアクセスが有効です。使い終わったらここでオフにしてください。",
    ),
    "agentAll": MessageLookupByLibrary.simpleMessage("すべて"),
    "agentAllowed": MessageLookupByLibrary.simpleMessage("許可した操作"),
    "agentAndroidPairHint": MessageLookupByLibrary.simpleMessage(
      "信頼できるパソコンにスマートフォンを USB で接続します。パソコンでエージェントと Portal のツールを使い、このスマートフォンで承認します。",
    ),
    "agentAndroidPrompt": MessageLookupByLibrary.simpleMessage(
      "Android スマートフォンを USB で接続します。まず信頼できるパソコンで次のコマンドを実行する手順を教えてください：",
    ),
    "agentBasicOnly": MessageLookupByLibrary.simpleMessage("基本アクセスのみが要求されています"),
    "agentChanges": MessageLookupByLibrary.simpleMessage(
      "VPN の変更前に毎回 Portal が確認します。",
    ),
    "agentConsent": MessageLookupByLibrary.simpleMessage(
      "このコードがターミナルのコードと一致することを確認し、許可する操作を選んでください。",
    ),
    "agentCopyLine": MessageLookupByLibrary.simpleMessage("ペアリング行をコピー"),
    "agentCopyPin": MessageLookupByLibrary.simpleMessage("PIN をコピー"),
    "agentCopyScopes": MessageLookupByLibrary.simpleMessage("権限の一覧をコピー"),
    "agentDecline": MessageLookupByLibrary.simpleMessage("拒否してオフにする"),
    "agentDiagnostics": MessageLookupByLibrary.simpleMessage("接続の問題を診断"),
    "agentEnable": MessageLookupByLibrary.simpleMessage("アクセスを有効にする"),
    "agentGrant": MessageLookupByLibrary.simpleMessage("選択した権限を許可"),
    "agentGranted": MessageLookupByLibrary.simpleMessage("アクセスを許可しました"),
    "agentImpact": MessageLookupByLibrary.simpleMessage(
      "経路の変更や VPN の停止で接続が切れたり、通信が公開されたりする場合があります。今回だけ許可しますか？",
    ),
    "agentIntro": MessageLookupByLibrary.simpleMessage(
      "AI アシスタントが VPN の不具合の原因を調べ、解決策を提案します。何を許可するかは自分で選べます。",
    ),
    "agentLocal": MessageLookupByLibrary.simpleMessage(
      "このパソコンで Portal のツールとターミナルを使えるエージェントが必要です。ウェブチャットだけでは接続できません。",
    ),
    "agentLogs": MessageLookupByLibrary.simpleMessage("ログを読む"),
    "agentMode": MessageLookupByLibrary.simpleMessage("VPN モードを変更"),
    "agentObserve": MessageLookupByLibrary.simpleMessage(
      "VPN の状態、ポータル、通信量を表示（必須）",
    ),
    "agentPairHint": MessageLookupByLibrary.simpleMessage(
      "手順をコピーしてエージェントとのチャットに貼り付けてください。その後、ここに戻って権限を選びます。",
    ),
    "agentPermissions": MessageLookupByLibrary.simpleMessage("権限を選択"),
    "agentPinHint": MessageLookupByLibrary.simpleMessage(
      "PIN はチャットではなくターミナルにのみ入力してください。コピーした手順に PIN は含まれません。",
    ),
    "agentProbe": MessageLookupByLibrary.simpleMessage("ポータルの応答時間を測定"),
    "agentProfiles": MessageLookupByLibrary.simpleMessage("サブスクリプションの詳細を表示"),
    "agentPrompt": MessageLookupByLibrary.simpleMessage(
      "設定を変更せずに Portal で VPN の状態を確認したいです。portalctl mcp で portal_pair を引数なしで呼び出すか、設定方法を教えてください。下のペアリング行を使って Portal の「ターミナルでの接続」の手順を案内してください。PIN はチャットではなく私がターミナルに入力します。私の承認後に接続を確認してください。",
    ),
    "agentRefresh": MessageLookupByLibrary.simpleMessage("PIN と手順の有効期限："),
    "agentRoute": MessageLookupByLibrary.simpleMessage("ポータルを切り替える"),
    "agentShare": MessageLookupByLibrary.simpleMessage("手順をコピー"),
    "agentStartVpn": MessageLookupByLibrary.simpleMessage("VPN をオンにする"),
    "agentStarting": MessageLookupByLibrary.simpleMessage("接続を準備中…"),
    "agentStop": MessageLookupByLibrary.simpleMessage("アクセスをオフにする"),
    "agentStopVpn": MessageLookupByLibrary.simpleMessage("VPN をオフにする"),
    "agentStopped": MessageLookupByLibrary.simpleMessage(
      "アクセスを有効にできませんでした。ほかの Portal を閉じてもう一度お試しください。",
    ),
    "agentSummary": MessageLookupByLibrary.simpleMessage(
      "AI アシスタントに VPN の問題を相談",
    ),
    "agentTerminal": MessageLookupByLibrary.simpleMessage("ターミナルでの接続"),
    "agentTerminalHint": MessageLookupByLibrary.simpleMessage(
      "portalctl で求められたらペアリング行を貼り付けます。「Optional scopes」で基本アクセスなら Enter を押し、Portal で権限を選ぶなら一覧を貼り付けます。最後に PIN を入力します。",
    ),
    "agentWaiting": MessageLookupByLibrary.simpleMessage("エージェントの接続待ち"),
    "agree": MessageLookupByLibrary.simpleMessage("同意する"),
    "allReferencedProxies": MessageLookupByLibrary.simpleMessage(
      "参照されているすべてのプロキシ",
    ),
    "allReferencedProxyProviders": MessageLookupByLibrary.simpleMessage(
      "参照されているすべてのプロキシプロバイダー",
    ),
    "allowBypass": MessageLookupByLibrary.simpleMessage("アプリによるVPNバイパスを許可"),
    "allowLan": MessageLookupByLibrary.simpleMessage("LANプロキシ"),
    "allowedIps": MessageLookupByLibrary.simpleMessage("許可する IP"),
    "alreadyInLocalProxies": m2,
    "announcement": MessageLookupByLibrary.simpleMessage("お知らせ"),
    "answers": MessageLookupByLibrary.simpleMessage("応答"),
    "app": MessageLookupByLibrary.simpleMessage("アプリ"),
    "appAccessControl": MessageLookupByLibrary.simpleMessage("アプリアクセス制御"),
    "appProxiesEmpty": MessageLookupByLibrary.simpleMessage("ローカルプロキシがありません"),
    "appendSystemDns": MessageLookupByLibrary.simpleMessage("システムDNSを追加"),
    "applied": MessageLookupByLibrary.simpleMessage("適用しました"),
    "applyNow": MessageLookupByLibrary.simpleMessage("今すぐ適用"),
    "authentication": MessageLookupByLibrary.simpleMessage("認証"),
    "authenticationDesc": MessageLookupByLibrary.simpleMessage(
      "認証を有効にすると、ローカルプロキシポートの利用にユーザー名とパスワードが必要になります。",
    ),
    "authenticationSystemProxyDesc": MessageLookupByLibrary.simpleMessage(
      "認証が有効な間、システムプロキシは適用されません。",
    ),
    "authorize": MessageLookupByLibrary.simpleMessage("許可"),
    "authorized": MessageLookupByLibrary.simpleMessage("許可済み"),
    "auto": MessageLookupByLibrary.simpleMessage("自動"),
    "autoCheckUpdate": MessageLookupByLibrary.simpleMessage("更新の自動チェック"),
    "autoCloseConnections": MessageLookupByLibrary.simpleMessage("接続を自動的に閉じる"),
    "autoCloseConnectionsDesc": MessageLookupByLibrary.simpleMessage(
      "プロキシを切り替えると、既存の接続を自動的に閉じます。",
    ),
    "autoInclude": MessageLookupByLibrary.simpleMessage("自動で含める"),
    "autoLaunch": MessageLookupByLibrary.simpleMessage("自動起動"),
    "autoPingAsInSubscription": MessageLookupByLibrary.simpleMessage(
      "サブスクリプションに従う",
    ),
    "autoPingDefault": MessageLookupByLibrary.simpleMessage("デフォルト"),
    "autoPingExplainedBody": MessageLookupByLibrary.simpleMessage(
      "よくお読みください。\n\n他のアプリと違い、当アプリはトンネルを通した実際の遅延を測ります。見栄えの良い数字を作るのではありません。\n\nPing はサーバーの応答速度にすぎず、スループットを示すものではありません。応答が速くても回線が極端に細いサーバーはあります。Ping は良くても速度が出ません。\n\n遅延の数字が良くないサーバーも、ぜひ試してみてください。",
    ),
    "autoPingExplainedTitle": MessageLookupByLibrary.simpleMessage(
      "遅延の自動計測をオンにしました",
    ),
    "autoPingHoldHint": MessageLookupByLibrary.simpleMessage(
      "サーバーを長押しすると、そのサーバーだけをすぐにテストできます。",
    ),
    "autoPingOff": MessageLookupByLibrary.simpleMessage("オフ"),
    "autoPingPeriod": MessageLookupByLibrary.simpleMessage("自動ping間隔"),
    "autoPingPeriodNote": MessageLookupByLibrary.simpleMessage(
      "間隔が短いほどバッテリーを消費します。各周期で全サーバーに問い合わせます。",
    ),
    "autoPingThirtyAccept": MessageLookupByLibrary.simpleMessage("理解しました"),
    "autoPingThirtyCancel": MessageLookupByLibrary.simpleMessage("やめておく"),
    "autoPingThirtyConfirm": MessageLookupByLibrary.simpleMessage(
      "バッテリーの消費が大幅に増える可能性があります。30秒ごとにすべてのサーバーをテストしてもよろしいですか？",
    ),
    "autoRun": MessageLookupByLibrary.simpleMessage("自動実行"),
    "autoRunDesc": MessageLookupByLibrary.simpleMessage(
      "自動実行はアプリを開いたときにプロキシを開始します。",
    ),
    "autoSetSystemDns": MessageLookupByLibrary.simpleMessage("システムDNSを自動設定"),
    "autoUpdate": MessageLookupByLibrary.simpleMessage("自動更新"),
    "autoUpdateInterval": MessageLookupByLibrary.simpleMessage("自動更新間隔"),
    "back": MessageLookupByLibrary.simpleMessage("戻る"),
    "backgroundBlur": MessageLookupByLibrary.simpleMessage("背景のぼかし"),
    "backup": MessageLookupByLibrary.simpleMessage("バックアップ"),
    "backupAndRestore": MessageLookupByLibrary.simpleMessage("バックアップと復元"),
    "backupFromNewerVersion": MessageLookupByLibrary.simpleMessage(
      "このバックアップは新しいバージョンのアプリで作成されています。アプリを更新してから復元してください",
    ),
    "backupSuccess": MessageLookupByLibrary.simpleMessage("バックアップが完了しました"),
    "basicInfo": MessageLookupByLibrary.simpleMessage("基本情報"),
    "basicStrategy": MessageLookupByLibrary.simpleMessage("基本ポリシー"),
    "batchAdd": MessageLookupByLibrary.simpleMessage("一括追加"),
    "batchImport": MessageLookupByLibrary.simpleMessage("一括インポート"),
    "batchLinkInputTip": MessageLookupByLibrary.simpleMessage(
      "1行に1つのリンクを入力してください",
    ),
    "batchListInputTip": MessageLookupByLibrary.simpleMessage(
      "1行に1項目、またはカンマ区切りで入力してください",
    ),
    "batchMapInputTip": MessageLookupByLibrary.simpleMessage(
      "1行に1件、キーと値はスペースで区切ってください",
    ),
    "batchPreviewTip": m3,
    "batchUrlInputTip": MessageLookupByLibrary.simpleMessage(
      "1行に1つのURLを入力してください",
    ),
    "batteryOptimizationDesc": MessageLookupByLibrary.simpleMessage(
      "電池の最適化を無視すると、アプリがバックグラウンドで動作し続けます。",
    ),
    "beta": MessageLookupByLibrary.simpleMessage("ベータ"),
    "bind": MessageLookupByLibrary.simpleMessage("連携"),
    "blacklistMode": MessageLookupByLibrary.simpleMessage("ブラックリストモード"),
    "blockConnection": MessageLookupByLibrary.simpleMessage("接続をブロック"),
    "brightness": MessageLookupByLibrary.simpleMessage("明度"),
    "buyPlan": MessageLookupByLibrary.simpleMessage("サブスクリプションを更新"),
    "buyTraffic": MessageLookupByLibrary.simpleMessage("通信量を購入"),
    "bypassDomain": MessageLookupByLibrary.simpleMessage("除外ドメイン"),
    "bypassDomainDesc": MessageLookupByLibrary.simpleMessage(
      "除外ドメインはシステムプロキシが有効な場合のみ適用されます。",
    ),
    "bypassPrivateRoute": MessageLookupByLibrary.simpleMessage(
      "プライベートアドレスをバイパス",
    ),
    "bypassPrivateRouteDesc": MessageLookupByLibrary.simpleMessage(
      "プライベートアドレスをバイパスすると、LAN・ループバック・マルチキャストのアドレスは TUN を通りません。",
    ),
    "cache": MessageLookupByLibrary.simpleMessage("キャッシュ"),
    "cacheAlgorithm": MessageLookupByLibrary.simpleMessage("キャッシュアルゴリズム"),
    "cacheCorrupt": MessageLookupByLibrary.simpleMessage(
      "キャッシュが破損しています。クリアしますか？",
    ),
    "cacheMaxSize": MessageLookupByLibrary.simpleMessage("キャッシュサイズ"),
    "cameraPermissionDesc": MessageLookupByLibrary.simpleMessage(
      "QRコードをスキャンするには、システム設定でカメラへのアクセスを許可するか、アルバムからQRコード画像を選択してください。",
    ),
    "cameraPermissionRequired": MessageLookupByLibrary.simpleMessage(
      "カメラの権限が必要です",
    ),
    "cameraUnavailable": MessageLookupByLibrary.simpleMessage("カメラを使用できません"),
    "cancel": MessageLookupByLibrary.simpleMessage("キャンセル"),
    "cancelSelectAll": MessageLookupByLibrary.simpleMessage("すべて選択解除"),
    "cannotSave": MessageLookupByLibrary.simpleMessage("保存できません"),
    "changeProxyFailedTip": MessageLookupByLibrary.simpleMessage(
      "プロキシの切り替えに失敗したため、前回の選択に戻しました",
    ),
    "changeServer": MessageLookupByLibrary.simpleMessage("サーバーを変更"),
    "changelogBreaking": MessageLookupByLibrary.simpleMessage("破壊的変更"),
    "changelogFeatures": MessageLookupByLibrary.simpleMessage("新機能"),
    "changelogFixes": MessageLookupByLibrary.simpleMessage("不具合修正"),
    "changelogPerformance": MessageLookupByLibrary.simpleMessage("パフォーマンス"),
    "changelogReverts": MessageLookupByLibrary.simpleMessage("取り消し"),
    "checkUpdate": MessageLookupByLibrary.simpleMessage("更新を確認"),
    "checkUpdateError": MessageLookupByLibrary.simpleMessage("すでに最新バージョンです"),
    "cipher": MessageLookupByLibrary.simpleMessage("暗号方式"),
    "clearData": MessageLookupByLibrary.simpleMessage("データを消去"),
    "clearDataAndExitTip": MessageLookupByLibrary.simpleMessage(
      "すべてのプロファイル、設定、ローカルデータを削除してアプリを終了します。もう一度開くと最初から始められます。",
    ),
    "clearDataFailed": m4,
    "clearDnsCache": MessageLookupByLibrary.simpleMessage("DNSキャッシュをクリア"),
    "clearDnsCacheFailed": MessageLookupByLibrary.simpleMessage(
      "DNSキャッシュのクリアに失敗しました",
    ),
    "clearSearch": MessageLookupByLibrary.simpleMessage("検索をクリア"),
    "clientFingerprint": MessageLookupByLibrary.simpleMessage(
      "クライアントフィンガープリント",
    ),
    "clipboardExport": MessageLookupByLibrary.simpleMessage("クリップボードへエクスポート"),
    "clipboardImport": MessageLookupByLibrary.simpleMessage("クリップボードからインポート"),
    "clipboardWriteFailed": MessageLookupByLibrary.simpleMessage(
      "クリップボードにコピーできませんでした。選択範囲が大きすぎる可能性があります",
    ),
    "close": MessageLookupByLibrary.simpleMessage("閉じる"),
    "closeConnections": MessageLookupByLibrary.simpleMessage("接続を閉じる"),
    "closePortal": MessageLookupByLibrary.simpleMessage("ポータルを閉じる"),
    "color": MessageLookupByLibrary.simpleMessage("カラー"),
    "colorStyle": MessageLookupByLibrary.simpleMessage("配色スタイル"),
    "compact": MessageLookupByLibrary.simpleMessage("コンパクト"),
    "confirm": MessageLookupByLibrary.simpleMessage("OK"),
    "confirmClearAllData": MessageLookupByLibrary.simpleMessage(
      "すべてのデータを消去してもよろしいですか？",
    ),
    "confirmDeleteProxyGroup": MessageLookupByLibrary.simpleMessage(
      "このプロキシグループを削除してもよろしいですか？",
    ),
    "confirmExitWindow": MessageLookupByLibrary.simpleMessage(
      "現在のウィンドウを閉じてもよろしいですか？",
    ),
    "confirmForceCrashCore": MessageLookupByLibrary.simpleMessage(
      "コアを強制クラッシュさせてもよろしいですか？",
    ),
    "congestionControl": MessageLookupByLibrary.simpleMessage("輻輳制御"),
    "congestionController": MessageLookupByLibrary.simpleMessage("TCP 輻輳制御"),
    "congestionControllerDesc": MessageLookupByLibrary.simpleMessage(
      "TCP 輻輳制御は mips スタックでのみ有効です。",
    ),
    "connected": MessageLookupByLibrary.simpleMessage("接続済み"),
    "connecting": MessageLookupByLibrary.simpleMessage("接続中…"),
    "connection": MessageLookupByLibrary.simpleMessage("接続"),
    "connectionStats": MessageLookupByLibrary.simpleMessage("接続統計"),
    "connectionStatsDesc": MessageLookupByLibrary.simpleMessage(
      "ライブ接続、最近のリクエスト、DNS クエリ",
    ),
    "connections": MessageLookupByLibrary.simpleMessage("接続"),
    "connectionsNotReset": MessageLookupByLibrary.simpleMessage(
      "切り替えは適用されましたが、既存の接続はリセットされていません。",
    ),
    "connectivity": MessageLookupByLibrary.simpleMessage("接続状態："),
    "content": MessageLookupByLibrary.simpleMessage("内容"),
    "contentNotEmpty": MessageLookupByLibrary.simpleMessage("内容は空にできません"),
    "controlGlobalAddedRules": MessageLookupByLibrary.simpleMessage(
      "グローバル追加ルールを管理",
    ),
    "copy": MessageLookupByLibrary.simpleMessage("コピー"),
    "copyEnvVar": MessageLookupByLibrary.simpleMessage("環境変数をコピー"),
    "copyLink": MessageLookupByLibrary.simpleMessage("リンクをコピー"),
    "copySuccess": MessageLookupByLibrary.simpleMessage("コピーしました"),
    "core": MessageLookupByLibrary.simpleMessage("コア"),
    "coreBlockedByPolicyTip": m5,
    "coreBlockedBySmartAppControlTip": MessageLookupByLibrary.simpleMessage(
      "Windows のスマート アプリ コントロールが、署名されていない FlClashCore.exe をブロックしました。Windows セキュリティ → アプリとブラウザーの制御 → スマート アプリ コントロールの設定で「オフ」を選び、Portal を再起動してください。一度オフにすると、Windows を再インストールしない限り再度オンにはできません。",
    ),
    "coreStatus": MessageLookupByLibrary.simpleMessage("コアの状態"),
    "crashDetected": MessageLookupByLibrary.simpleMessage("クラッシュを検出しました"),
    "crashDetectedTip": m6,
    "crashTest": MessageLookupByLibrary.simpleMessage("クラッシュテスト"),
    "create": MessageLookupByLibrary.simpleMessage("作成"),
    "creationTime": MessageLookupByLibrary.simpleMessage("作成日時"),
    "currentOutboundDesc": MessageLookupByLibrary.simpleMessage(
      "起動ボタンがあるため削除できません",
    ),
    "custom": MessageLookupByLibrary.simpleMessage("カスタム"),
    "customColor": MessageLookupByLibrary.simpleMessage("カスタムカラー"),
    "customImportDroppedSubRules": m7,
    "customIssueCoreRejected": m8,
    "customIssueDialerLoop": m9,
    "customIssueDuplicateName": m10,
    "customIssueEmptyName": MessageLookupByLibrary.simpleMessage("名前が空です"),
    "customIssueGroupLoop": m11,
    "customIssueInvalidEmptyFallback": m12,
    "customIssueInvalidFilter": m13,
    "customIssueMissingDialer": m14,
    "customIssueMissingProviders": m15,
    "customIssueMissingProxies": m16,
    "customIssueNoProxySource": MessageLookupByLibrary.simpleMessage(
      "プロキシもプロキシプロバイダーも選択されていないため、コアはこのグループを拒否します",
    ),
    "customIssueReservedName": m17,
    "customIssuesSummary": m18,
    "customProfile": MessageLookupByLibrary.simpleMessage("カスタム"),
    "customProfileResources": MessageLookupByLibrary.simpleMessage(
      "カスタムプロファイルのリソース",
    ),
    "customProfileResourcesDesc": MessageLookupByLibrary.simpleMessage(
      "カスタムプロファイルのリソースは、自分で追加してカスタムプロファイルから使うプロキシ、ルールプロバイダー、フィルター、アイコンセットです。",
    ),
    "cut": MessageLookupByLibrary.simpleMessage("切り取り"),
    "dark": MessageLookupByLibrary.simpleMessage("ダーク"),
    "dashboard": MessageLookupByLibrary.simpleMessage("ダッシュボード"),
    "dashboardAddableSection": MessageLookupByLibrary.simpleMessage("追加できるカード"),
    "databaseWriteFailedTip": MessageLookupByLibrary.simpleMessage(
      "変更の保存に失敗したため、元に戻しました",
    ),
    "daysAgo": m19,
    "daysAgoShort": m20,
    "defaultSelected": MessageLookupByLibrary.simpleMessage("デフォルトの選択"),
    "defaultText": MessageLookupByLibrary.simpleMessage("デフォルト"),
    "definitionNotMap": MessageLookupByLibrary.simpleMessage(
      "設定は name と type を含む YAML マッピングである必要があります",
    ),
    "delay": MessageLookupByLibrary.simpleMessage("遅延"),
    "delayFailed": MessageLookupByLibrary.simpleMessage("失敗"),
    "delayTest": MessageLookupByLibrary.simpleMessage("遅延テスト"),
    "delayTestAll": MessageLookupByLibrary.simpleMessage("すべての遅延をテスト"),
    "delayTestTimeout": MessageLookupByLibrary.simpleMessage("遅延テストのタイムアウト"),
    "delete": MessageLookupByLibrary.simpleMessage("削除"),
    "deleteMultipTip": m21,
    "deleteTip": m22,
    "desc": MessageLookupByLibrary.simpleMessage(
      "Mihomoベースのマルチプラットフォーム対応プロキシクライアント。シンプルで使いやすく、オープンソースで広告もありません。",
    ),
    "destination": MessageLookupByLibrary.simpleMessage("宛先"),
    "destinationGeoIP": MessageLookupByLibrary.simpleMessage("宛先GeoIP"),
    "destinationIPASN": MessageLookupByLibrary.simpleMessage("宛先IP ASN"),
    "details": m23,
    "detectionTip": MessageLookupByLibrary.simpleMessage(
      "サードパーティ API（ipinfo.io）を使用します",
    ),
    "developerMode": MessageLookupByLibrary.simpleMessage("開発者モード"),
    "developerModeEnableTip": MessageLookupByLibrary.simpleMessage(
      "開発者モードが有効になりました。",
    ),
    "deviceIdNotSent": MessageLookupByLibrary.simpleMessage(
      "このサブスクリプションは HWID を必要としますが、アプリは送信していません。プロファイル設定で HWID の送信を有効にしてください。",
    ),
    "deviceIdUnsupported": MessageLookupByLibrary.simpleMessage(
      "このサブスクリプションは HWID を必要としますが、このプラットフォームでは提供できません。",
    ),
    "deviceIdUnsupportedTitle": MessageLookupByLibrary.simpleMessage(
      "HWID は非対応",
    ),
    "deviceLimitReached": MessageLookupByLibrary.simpleMessage(
      "デバイス数の上限に達しました",
    ),
    "diagnostics": MessageLookupByLibrary.simpleMessage("診断"),
    "dialerProxy": MessageLookupByLibrary.simpleMessage("ダイヤラープロキシ"),
    "dialerProxyDesc": MessageLookupByLibrary.simpleMessage(
      "ダイヤラープロキシは NTP サーバーへの接続に使用するアウトバウンドです。",
    ),
    "dialerProxyLoopStopped": m24,
    "direct": MessageLookupByLibrary.simpleMessage("ダイレクト"),
    "disableIcmpForwarding": MessageLookupByLibrary.simpleMessage(
      "ICMP 転送を無効化",
    ),
    "disableIcmpForwardingDesc": MessageLookupByLibrary.simpleMessage(
      "ICMP 転送を無効にすると TUN が ping に直接応答するため、ping に実際の遅延が表示されなくなります。",
    ),
    "disableKeepAlive": MessageLookupByLibrary.simpleMessage("TCP キープアライブを無効化"),
    "disableUDP": MessageLookupByLibrary.simpleMessage("UDPを無効化"),
    "disabled": MessageLookupByLibrary.simpleMessage("無効"),
    "discardChanges": MessageLookupByLibrary.simpleMessage("変更を破棄しますか？"),
    "disclaimer": MessageLookupByLibrary.simpleMessage("免責事項"),
    "disclaimerDesc": MessageLookupByLibrary.simpleMessage(
      "Portal は Prizrak コアを使用した無料のオープンソースクライアントで、Portal Connect チームが自社のポータルネットワーク向けに開発しました。Portal Connect のサブスクリプションを第一に想定していますが、他のサブスクリプションにも対応しています。以下では、アプリの機能と収集するデータを簡単に説明します。「同意する」を押すと、これらの条件に同意したことになります。",
    ),
    "disclaimerLicenseContent": MessageLookupByLibrary.simpleMessage(
      "ソースコードは GPL-3.0 ライセンスで公開されています。Mihomo コアとその他のサードパーティ製コンポーネントには、それぞれのライセンスが適用されます。改変されたビルドや第三者が配布するビルドについて、作者は責任を負いません。",
    ),
    "disclaimerLicenseTitle": MessageLookupByLibrary.simpleMessage("ライセンス"),
    "disclaimerPrivacyContent": MessageLookupByLibrary.simpleMessage(
      "不具合の調査のため、本アプリは Google Firebase を通じて技術データを収集します。クラッシュレポート、アプリとシステムのバージョン、端末のモデル、匿名化した機能の利用統計です。\n\nサブスクリプションのリンク、設定の内容、サーバー、閲覧したサイト、接続、トラフィック、ログは収集も送信もしません。端末の中にのみ残ります。",
    ),
    "disclaimerPrivacyTitle": MessageLookupByLibrary.simpleMessage("データ"),
    "disclaimerResponsibilityContent": MessageLookupByLibrary.simpleMessage(
      "お住まいの国で本アプリの利用が合法かどうかはご自身で判断し、その利用についてはご自身が責任を負います。\n\n本アプリは「現状のまま」提供され、いかなる保証もありません。開発者は、利用または利用不能による損害、ならびに第三者のサブスクリプション、設定、リンクについて責任を負いません。",
    ),
    "disclaimerResponsibilityTitle": MessageLookupByLibrary.simpleMessage("責任"),
    "disclaimerSoftwareContent": MessageLookupByLibrary.simpleMessage(
      "本アプリは端末上で設定を管理し、ルールに従ってトラフィックを転送するだけです。\n\nPortal Connect はサブスクリプションを販売し、自社ネットワークのサーバーを提供しています。その品質と可用性には Portal Connect が責任を負います。その他のサブスクリプション、設定、リンクはそれぞれの提供者から届きます。その合法性、安全性、品質は利用者と提供者の間の問題であり、本アプリはそれらについて責任を負いません。",
    ),
    "disclaimerSoftwareTitle": MessageLookupByLibrary.simpleMessage(
      "できること、含まれないもの",
    ),
    "disconnected": MessageLookupByLibrary.simpleMessage("切断済み"),
    "discoverNewVersion": MessageLookupByLibrary.simpleMessage(
      "新しいバージョンが見つかりました",
    ),
    "dnsCacheCleared": MessageLookupByLibrary.simpleMessage("DNSキャッシュをクリアしました"),
    "dnsHijackDesc": MessageLookupByLibrary.simpleMessage(
      "追加しない場合、ポート 53 宛てのすべての DNS 問い合わせをハイジャックします（any:53）。",
    ),
    "dnsHijacking": MessageLookupByLibrary.simpleMessage("DNSハイジャック"),
    "dnsMode": MessageLookupByLibrary.simpleMessage("DNSモード"),
    "dnsOverrideDesc": MessageLookupByLibrary.simpleMessage(
      "ここで追加した項目は、すべての URL・ファイルプロファイルの DNS を上書きします。追加していない項目はプロファイル自身の設定のままです。カスタムプロファイルの DNS はその内容で設定します。",
    ),
    "dnsQueries": MessageLookupByLibrary.simpleMessage("DNSクエリ"),
    "docked": MessageLookupByLibrary.simpleMessage("固定"),
    "domain": MessageLookupByLibrary.simpleMessage("ドメイン"),
    "done": MessageLookupByLibrary.simpleMessage("完了"),
    "download": MessageLookupByLibrary.simpleMessage("ダウンロード"),
    "downloadBandwidth": MessageLookupByLibrary.simpleMessage("ダウンロード帯域幅"),
    "downloadTooLarge": MessageLookupByLibrary.simpleMessage(
      "ファイルが大きすぎてダウンロードできません",
    ),
    "duration": MessageLookupByLibrary.simpleMessage("経過時間"),
    "edit": MessageLookupByLibrary.simpleMessage("編集"),
    "editDashboard": MessageLookupByLibrary.simpleMessage("ダッシュボードを編集"),
    "editDiagnostics": MessageLookupByLibrary.simpleMessage("診断を編集"),
    "editGlobalRules": MessageLookupByLibrary.simpleMessage("グローバルルールを編集"),
    "editProxy": MessageLookupByLibrary.simpleMessage("プロキシを編集"),
    "editProxyGroup": MessageLookupByLibrary.simpleMessage("プロキシグループを編集"),
    "editRule": MessageLookupByLibrary.simpleMessage("ルールを編集"),
    "editSsid": MessageLookupByLibrary.simpleMessage("SSIDを編集"),
    "editorUnavailable": MessageLookupByLibrary.simpleMessage("エディターを利用できません"),
    "elapsed": MessageLookupByLibrary.simpleMessage("所要時間"),
    "emptyFallback": MessageLookupByLibrary.simpleMessage("空グループのフォールバック"),
    "emptyTip": m25,
    "en": MessageLookupByLibrary.simpleMessage("英語"),
    "enabled": MessageLookupByLibrary.simpleMessage("有効"),
    "engineFormatStale": MessageLookupByLibrary.simpleMessage(
      "サブスクリプションは更新されませんでした。ポータルは既存のルールで動作し続けます。",
    ),
    "engineFormatUnusable": m26,
    "error": MessageLookupByLibrary.simpleMessage("エラー"),
    "errorDetails": MessageLookupByLibrary.simpleMessage("エラーの詳細"),
    "es": MessageLookupByLibrary.simpleMessage("スペイン語"),
    "exclude": MessageLookupByLibrary.simpleMessage("最近のタスクから隠す"),
    "excludeDstPort": MessageLookupByLibrary.simpleMessage("除外宛先ポート"),
    "excludeDstPortDesc": MessageLookupByLibrary.simpleMessage(
      "除外宛先ポートへの通信は TUN を通りません。",
    ),
    "excludeFilter": MessageLookupByLibrary.simpleMessage("除外フィルター"),
    "excludeInterface": MessageLookupByLibrary.simpleMessage("除外インターフェース"),
    "excludeInterfaceDesc": MessageLookupByLibrary.simpleMessage(
      "docker0 などの除外インターフェースから入る通信は TUN を通りません。",
    ),
    "excludeSrcPort": MessageLookupByLibrary.simpleMessage("除外送信元ポート"),
    "excludeSrcPortDesc": MessageLookupByLibrary.simpleMessage(
      "除外送信元ポートからの通信は TUN を通りません。",
    ),
    "excludeSsids": MessageLookupByLibrary.simpleMessage("除外SSID"),
    "excludeSsidsDesc": MessageLookupByLibrary.simpleMessage(
      "除外した SSID の Wi-Fi に接続すると、アプリの実行状態が自動的に切り替わります。",
    ),
    "excludeUid": MessageLookupByLibrary.simpleMessage("除外ユーザー ID"),
    "excludeUidDesc": MessageLookupByLibrary.simpleMessage(
      "除外ユーザー ID のプロセスの通信は TUN を通りません。",
    ),
    "existsTip": m27,
    "exit": MessageLookupByLibrary.simpleMessage("終了"),
    "exitFullScreen": MessageLookupByLibrary.simpleMessage("全画面表示を終了"),
    "exitNodes": MessageLookupByLibrary.simpleMessage("出口ノード"),
    "expectedStatus": MessageLookupByLibrary.simpleMessage("期待するステータス"),
    "expireTime": MessageLookupByLibrary.simpleMessage("有効期限"),
    "expiresLine": m28,
    "expiresUntil": m29,
    "exportFile": MessageLookupByLibrary.simpleMessage("ファイルをエクスポート"),
    "exportLogs": MessageLookupByLibrary.simpleMessage("ログをエクスポート"),
    "exportSuccess": MessageLookupByLibrary.simpleMessage("エクスポートが完了しました"),
    "extend": MessageLookupByLibrary.simpleMessage("拡張"),
    "extendMode": MessageLookupByLibrary.simpleMessage("拡張モード"),
    "extendScript": MessageLookupByLibrary.simpleMessage("拡張スクリプト"),
    "externalController": MessageLookupByLibrary.simpleMessage("外部コントローラー"),
    "externalControllerDesc": m30,
    "externalControllerSecret": MessageLookupByLibrary.simpleMessage(
      "外部コントローラーのシークレット",
    ),
    "externalLink": MessageLookupByLibrary.simpleMessage("外部リンク"),
    "extraLarge": MessageLookupByLibrary.simpleMessage("特大"),
    "fade": MessageLookupByLibrary.simpleMessage("フェード"),
    "failedCount": m31,
    "failedItem": m32,
    "fakeipFilter": MessageLookupByLibrary.simpleMessage("Fake-IPフィルター"),
    "fakeipFilterMode": MessageLookupByLibrary.simpleMessage("Fake-IPフィルターモード"),
    "fakeipFilterModeDesc": MessageLookupByLibrary.simpleMessage(
      "Fake-IP フィルターモードでは、blacklist は一致を除外、whitelist は一致のみ、rule はルールで判定します。",
    ),
    "fakeipRange": MessageLookupByLibrary.simpleMessage("Fake-IP範囲"),
    "fakeipRange6": MessageLookupByLibrary.simpleMessage("Fake-IP範囲（IPv6）"),
    "fakeipTtl": MessageLookupByLibrary.simpleMessage("Fake-IP TTL"),
    "fallbackFilter": MessageLookupByLibrary.simpleMessage("フォールバックフィルター"),
    "file": MessageLookupByLibrary.simpleMessage("ファイル"),
    "fileIsUpdate": MessageLookupByLibrary.simpleMessage(
      "ファイルが変更されています。変更を保存しますか？",
    ),
    "filter": MessageLookupByLibrary.simpleMessage("フィルター"),
    "filterExpiryDate": MessageLookupByLibrary.simpleMessage("有効期限"),
    "filterHongKong": MessageLookupByLibrary.simpleMessage("香港"),
    "filterJapan": MessageLookupByLibrary.simpleMessage("日本"),
    "filterRemainingTraffic": MessageLookupByLibrary.simpleMessage("残りトラフィック"),
    "filterSingapore": MessageLookupByLibrary.simpleMessage("シンガポール"),
    "filterSouthKorea": MessageLookupByLibrary.simpleMessage("韓国"),
    "filterTaiwan": MessageLookupByLibrary.simpleMessage("台湾"),
    "filterTrafficReset": MessageLookupByLibrary.simpleMessage("トラフィックリセット"),
    "filterUnitedKingdom": MessageLookupByLibrary.simpleMessage("イギリス"),
    "filterUnitedStates": MessageLookupByLibrary.simpleMessage("アメリカ"),
    "filterWebsiteNotices": MessageLookupByLibrary.simpleMessage("ウェブサイトとお知らせ"),
    "filters": MessageLookupByLibrary.simpleMessage("フィルター"),
    "filtersHint": MessageLookupByLibrary.simpleMessage(
      "ドラッグして並べ替えます。オフにすると非表示になります。",
    ),
    "filtersTitle": MessageLookupByLibrary.simpleMessage("フィルター"),
    "findProcessAlways": MessageLookupByLibrary.simpleMessage("常に"),
    "findProcessMode": MessageLookupByLibrary.simpleMessage("プロセス検出"),
    "findProcessStrict": MessageLookupByLibrary.simpleMessage("ルールで必要なとき"),
    "floating": MessageLookupByLibrary.simpleMessage("フローティング"),
    "foldAllGroups": MessageLookupByLibrary.simpleMessage("すべてのグループを折りたたむ"),
    "followProfile": MessageLookupByLibrary.simpleMessage("プロファイルに従う"),
    "followSystem": MessageLookupByLibrary.simpleMessage("システムに従う"),
    "fontFamily": MessageLookupByLibrary.simpleMessage("フォント"),
    "fontSize": MessageLookupByLibrary.simpleMessage("サイズ"),
    "forceDnsMapping": MessageLookupByLibrary.simpleMessage("DNSマッピングを強制"),
    "forceDnsMappingDesc": MessageLookupByLibrary.simpleMessage(
      "DNS マッピングを強制すると、DNS マッピングでドメインを得た接続もスニッフィングします。",
    ),
    "forceDomain": MessageLookupByLibrary.simpleMessage("強制するドメイン"),
    "forceDomainDesc": MessageLookupByLibrary.simpleMessage(
      "強制するドメインもスニッフィングします。ドメインを持つその他の接続は対象外です。",
    ),
    "forceRestartCoreTip": MessageLookupByLibrary.simpleMessage(
      "コアを強制再起動してもよろしいですか？",
    ),
    "forkAuthor": MessageLookupByLibrary.simpleMessage("フォーク作者"),
    "formatModeNetwork": MessageLookupByLibrary.simpleMessage("ポータルネットワーク"),
    "formatModeSimple": MessageLookupByLibrary.simpleMessage("シンプルモード"),
    "fr": MessageLookupByLibrary.simpleMessage("フランス語"),
    "general": MessageLookupByLibrary.simpleMessage("一般"),
    "geoResources": MessageLookupByLibrary.simpleMessage("Geo"),
    "geoSkipped": m33,
    "geoUpdated": m34,
    "geodataLoader": MessageLookupByLibrary.simpleMessage("Geo低メモリモード"),
    "getSubscriptionHere": MessageLookupByLibrary.simpleMessage(
      "サブスクリプションをお持ちでない方はこちら",
    ),
    "global": MessageLookupByLibrary.simpleMessage("グローバル"),
    "go": MessageLookupByLibrary.simpleMessage("開く"),
    "goDownload": MessageLookupByLibrary.simpleMessage("ダウンロードへ"),
    "goToConfigureAddedRules": MessageLookupByLibrary.simpleMessage(
      "追加ルール設定へ移動",
    ),
    "goToConfigureScript": MessageLookupByLibrary.simpleMessage("スクリプト設定へ移動"),
    "grid": MessageLookupByLibrary.simpleMessage("グリッド"),
    "groupCount": m35,
    "groupCountUnit": MessageLookupByLibrary.simpleMessage("個"),
    "groupTimeoutCount": m36,
    "hasCacheChange": MessageLookupByLibrary.simpleMessage("変更をキャッシュしますか？"),
    "hashByInUser": MessageLookupByLibrary.simpleMessage("インバウンドユーザーでハッシュ"),
    "healthCheck": MessageLookupByLibrary.simpleMessage("ヘルスチェック"),
    "helperCorruptTip": MessageLookupByLibrary.simpleMessage(
      "Helper サービスが利用できないため、TUN モードを有効にできません。Portal を再インストールしてください。",
    ),
    "hex": MessageLookupByLibrary.simpleMessage("16進数"),
    "hideFromList": MessageLookupByLibrary.simpleMessage("リストから隠す"),
    "hideIp": MessageLookupByLibrary.simpleMessage("IP を隠す"),
    "hideIpDesc": MessageLookupByLibrary.simpleMessage(
      "ダッシュボードとサービスチェックから送信元 IP を表示しません。",
    ),
    "hidePassword": MessageLookupByLibrary.simpleMessage("パスワードを隠す"),
    "hideTimeoutProxies": MessageLookupByLibrary.simpleMessage(
      "タイムアウトしたプロキシを隠す",
    ),
    "hideTimeoutProxiesDesc": MessageLookupByLibrary.simpleMessage(
      "前回の遅延テストがタイムアウトしたプロキシを表示しない",
    ),
    "hopInterval": MessageLookupByLibrary.simpleMessage("ホップ間隔"),
    "host": MessageLookupByLibrary.simpleMessage("ホスト"),
    "hostname": MessageLookupByLibrary.simpleMessage("ホスト名"),
    "hotkeyConflictWith": m37,
    "hotkeyDesc": MessageLookupByLibrary.simpleMessage(
      "グローバルホットキーはウィンドウが非表示でも有効です。アクションをタップしてキーの組み合わせを記録します。",
    ),
    "hotkeyManagement": MessageLookupByLibrary.simpleMessage("ホットキー管理"),
    "hotkeyNeedsModifier": m38,
    "hotkeyNotSet": MessageLookupByLibrary.simpleMessage("未設定"),
    "hotkeyUnavailable": MessageLookupByLibrary.simpleMessage(
      "登録できませんでした。他のアプリが使用している可能性があります",
    ),
    "hours": MessageLookupByLibrary.simpleMessage("時間"),
    "hoursAgo": m39,
    "hoursAgoShort": m40,
    "hue": MessageLookupByLibrary.simpleMessage("色相"),
    "icon": MessageLookupByLibrary.simpleMessage("アイコン"),
    "iconSets": MessageLookupByLibrary.simpleMessage("アイコンセット"),
    "iconSetsEmptyTip": MessageLookupByLibrary.simpleMessage(
      "アイコンセットはまだありません。「カスタムプロファイルのリソース → アイコンセット」で追加できます",
    ),
    "iconStyle": MessageLookupByLibrary.simpleMessage("アイコンスタイル"),
    "iconStyleFilled": MessageLookupByLibrary.simpleMessage("背景あり"),
    "iconStyleHidden": MessageLookupByLibrary.simpleMessage("非表示"),
    "iconStylePlain": MessageLookupByLibrary.simpleMessage("背景なし"),
    "iconUrl": MessageLookupByLibrary.simpleMessage("アイコンURL"),
    "ignoreBatteryOptimization": MessageLookupByLibrary.simpleMessage(
      "電池の最適化を無視",
    ),
    "import": MessageLookupByLibrary.simpleMessage("インポート"),
    "importConfigInvalid": MessageLookupByLibrary.simpleMessage(
      "このファイルはインポートできる設定ではありません",
    ),
    "importConfigReplaceTip": MessageLookupByLibrary.simpleMessage(
      "インポートすると、このプロファイルの現在のプロキシグループ、ルール、設定が置き換えられます",
    ),
    "importFile": MessageLookupByLibrary.simpleMessage("ファイルからインポート"),
    "importFromLink": MessageLookupByLibrary.simpleMessage("リンクからインポート"),
    "importUrl": MessageLookupByLibrary.simpleMessage("URLからインポート"),
    "inPortal": MessageLookupByLibrary.simpleMessage("ポータル内"),
    "inbound": MessageLookupByLibrary.simpleMessage("インバウンド"),
    "includeInterface": MessageLookupByLibrary.simpleMessage("対象インターフェース"),
    "includeInterfaceDesc": MessageLookupByLibrary.simpleMessage(
      "対象インターフェースから入る通信だけが TUN を通り、除外インターフェースは無効になります。",
    ),
    "includeUid": MessageLookupByLibrary.simpleMessage("対象ユーザー ID"),
    "includeUidDesc": MessageLookupByLibrary.simpleMessage(
      "対象ユーザー ID のプロセスの通信だけが TUN を通ります。",
    ),
    "infiniteTime": MessageLookupByLibrary.simpleMessage("無期限"),
    "init": MessageLookupByLibrary.simpleMessage("初期化"),
    "initFailed": MessageLookupByLibrary.simpleMessage("起動に失敗しました"),
    "initFailedTip": MessageLookupByLibrary.simpleMessage(
      "Portal の起動中にエラーが発生したため、続行できません。詳細をコピーして問題を報告できます。繰り返し発生する場合は、データを消去すると起動できるようになることがあります。",
    ),
    "initiator": MessageLookupByLibrary.simpleMessage("発信元"),
    "initiatorShort": MessageLookupByLibrary.simpleMessage("発信元"),
    "inputProxyGroupName": MessageLookupByLibrary.simpleMessage(
      "プロキシグループ名を入力してください",
    ),
    "inputRuleContent": MessageLookupByLibrary.simpleMessage("ルールの内容を入力してください"),
    "insertSubscriptionLink": MessageLookupByLibrary.simpleMessage(
      "サブスクリプションのリンクを貼り付け",
    ),
    "installedAppsPermissionDeniedMessage":
        MessageLookupByLibrary.simpleMessage(
          "アプリ一覧の権限が拒否されたため、インストール済みアプリを取得できません。システム設定から手動で許可してください。",
        ),
    "installedAppsPermissionDesc": MessageLookupByLibrary.simpleMessage(
      "このシステムでは、許可するまでインストール済みアプリの一覧が提供されません。許可すると、アプリごとのプロキシを設定できます。",
    ),
    "installedAppsPermissionRequired": MessageLookupByLibrary.simpleMessage(
      "アプリ一覧の権限が必要です",
    ),
    "installedFonts": MessageLookupByLibrary.simpleMessage("インストール済みのフォント"),
    "intelligentSelected": MessageLookupByLibrary.simpleMessage("スマート選択"),
    "interfaceName": MessageLookupByLibrary.simpleMessage("インターフェース名"),
    "interfaceNameDesc": MessageLookupByLibrary.simpleMessage(
      "インターフェース名は、アウトバウンド接続に使用するネットワークインターフェースです。",
    ),
    "interfaceNameMode": MessageLookupByLibrary.simpleMessage(
      "アウトバウンドインターフェース",
    ),
    "interfaceNameModeClear": MessageLookupByLibrary.simpleMessage("クリア"),
    "interfaceNameModeCustom": MessageLookupByLibrary.simpleMessage("カスタム"),
    "interfaceNameModeFollow": MessageLookupByLibrary.simpleMessage("設定に従う"),
    "intranetIP": MessageLookupByLibrary.simpleMessage("イントラネットIP"),
    "invalidBackupFile": MessageLookupByLibrary.simpleMessage("無効なバックアップファイル"),
    "invalidCidrContent": MessageLookupByLibrary.simpleMessage(
      "192.168.0.0/16 のような CIDR 形式の IP 範囲を入力してください",
    ),
    "invalidDscpContent": MessageLookupByLibrary.simpleMessage(
      "DSCP マークは 63 を超えられません",
    ),
    "invalidHostContent": MessageLookupByLibrary.simpleMessage(
      "ドメインまたは IP アドレスを入力してください",
    ),
    "invalidIconSet": MessageLookupByLibrary.simpleMessage("有効なアイコンセットではありません"),
    "invalidLinkTip": MessageLookupByLibrary.simpleMessage(
      "サブスクリプションリンクまたはプロキシの共有リンクではありません",
    ),
    "invalidListenContent": MessageLookupByLibrary.simpleMessage(
      "0.0.0.0:1053 のようなアドレスとポートを入力してください",
    ),
    "invalidNetworkContent": MessageLookupByLibrary.simpleMessage(
      "tcp または udp のみ対応しています",
    ),
    "invalidPolicy": m41,
    "invalidPortRangeContent": MessageLookupByLibrary.simpleMessage(
      "443 や 8000-9000 のようなポートまたは範囲を入力してください",
    ),
    "invalidProfileQrcode": MessageLookupByLibrary.simpleMessage(
      "このQRコードにはプロファイルのリンクが含まれていません",
    ),
    "invalidProxy": m42,
    "invalidProxyProvider": m43,
    "invalidRangeContent": MessageLookupByLibrary.simpleMessage(
      "80 や 8000-9000 のような数値または範囲を / 区切りで入力してください",
    ),
    "invalidRuleSet": m44,
    "invalidSubRule": m45,
    "ipAddress": MessageLookupByLibrary.simpleMessage("IP アドレス"),
    "ipAsn": MessageLookupByLibrary.simpleMessage("ASN"),
    "ipFlagAbuser": MessageLookupByLibrary.simpleMessage("不正利用の履歴"),
    "ipFlagProxy": MessageLookupByLibrary.simpleMessage("プロキシ"),
    "ipFlagTor": MessageLookupByLibrary.simpleMessage("Tor"),
    "ipFlagVpn": MessageLookupByLibrary.simpleMessage("VPN"),
    "ipFlags": MessageLookupByLibrary.simpleMessage("検出"),
    "ipOrganization": MessageLookupByLibrary.simpleMessage("組織"),
    "ipQualityFailed": MessageLookupByLibrary.simpleMessage(
      "IP タイプを判定できませんでした",
    ),
    "ipQualityGood": MessageLookupByLibrary.simpleMessage("良好"),
    "ipQualityLevel": MessageLookupByLibrary.simpleMessage("レベル"),
    "ipQualityNormal": MessageLookupByLibrary.simpleMessage("普通"),
    "ipQualityRetry": MessageLookupByLibrary.simpleMessage("再確認"),
    "ipQualityRisky": MessageLookupByLibrary.simpleMessage("リスクあり"),
    "ipQualitySources": MessageLookupByLibrary.simpleMessage("各ソース"),
    "ipSourceIpMismatch": MessageLookupByLibrary.simpleMessage(
      "アウトバウンド IP が不一致",
    ),
    "ipSourceNoType": MessageLookupByLibrary.simpleMessage("判定不可"),
    "ipSourceRateLimited": MessageLookupByLibrary.simpleMessage("レート制限"),
    "ipType": MessageLookupByLibrary.simpleMessage("タイプ"),
    "ipTypeBusiness": MessageLookupByLibrary.simpleMessage("ビジネス"),
    "ipTypeHosting": MessageLookupByLibrary.simpleMessage("データセンター"),
    "ipTypeMobile": MessageLookupByLibrary.simpleMessage("モバイル回線"),
    "ipTypeResidential": MessageLookupByLibrary.simpleMessage("住宅"),
    "ipVersion": MessageLookupByLibrary.simpleMessage("IP バージョン"),
    "ipv6Desc": MessageLookupByLibrary.simpleMessage(
      "IPv6 トラフィックは IPv6 が有効なときだけ受信します。",
    ),
    "ipv6InboundDesc": MessageLookupByLibrary.simpleMessage(
      "IPv6 を有効にすると、VPN で IPv6 インバウンドを許可します。",
    ),
    "ipv6Timeout": MessageLookupByLibrary.simpleMessage("IPv6タイムアウト（ms）"),
    "itemsCount": m46,
    "ja": MessageLookupByLibrary.simpleMessage("日本語"),
    "justNow": MessageLookupByLibrary.simpleMessage("たった今"),
    "keepAliveIdle": MessageLookupByLibrary.simpleMessage("TCP キープアライブ待機時間"),
    "keepAliveIntervalDesc": MessageLookupByLibrary.simpleMessage(
      "TCPキープアライブ間隔",
    ),
    "key": MessageLookupByLibrary.simpleMessage("キー"),
    "ko": MessageLookupByLibrary.simpleMessage("韓国語"),
    "label": MessageLookupByLibrary.simpleMessage("ラベル"),
    "language": MessageLookupByLibrary.simpleMessage("言語"),
    "large": MessageLookupByLibrary.simpleMessage("大"),
    "lastUpdated": MessageLookupByLibrary.simpleMessage("最終更新"),
    "later": MessageLookupByLibrary.simpleMessage("後で"),
    "launchInterrupted": MessageLookupByLibrary.simpleMessage("起動が完了しませんでした"),
    "launchInterruptedTip": MessageLookupByLibrary.simpleMessage(
      "前回、アプリは起動中に予期せず終了しました。今回の自動セットアップはスキップしました。手動で起動して再試行できます。",
    ),
    "layout": MessageLookupByLibrary.simpleMessage("レイアウト"),
    "light": MessageLookupByLibrary.simpleMessage("ライト"),
    "lineIssueTip": m47,
    "lineWrap": MessageLookupByLibrary.simpleMessage("折り返し"),
    "link": MessageLookupByLibrary.simpleMessage("リンク"),
    "liquidGlass": MessageLookupByLibrary.simpleMessage("リキッドグラス"),
    "liquidGlassReduced": MessageLookupByLibrary.simpleMessage(
      "描画が追いつかないため、リキッドグラスを簡略化したままにします。",
    ),
    "list": MessageLookupByLibrary.simpleMessage("リスト"),
    "listen": MessageLookupByLibrary.simpleMessage("リッスン"),
    "listenRoutingMark": MessageLookupByLibrary.simpleMessage("リッスンのルーティングマーク"),
    "listenRoutingMarkDesc": MessageLookupByLibrary.simpleMessage(
      "リッスンのルーティングマークは Linux でのみ有効です。",
    ),
    "liveConnections": MessageLookupByLibrary.simpleMessage("リアルタイム接続"),
    "loading": MessageLookupByLibrary.simpleMessage("読み込み中…"),
    "local": MessageLookupByLibrary.simpleMessage("ローカル"),
    "localImage": MessageLookupByLibrary.simpleMessage("ローカル画像"),
    "localNetworkAccessMessage": MessageLookupByLibrary.simpleMessage(
      "ルーター、プリンター、NAS に接続するには、Portal にローカルネットワークへのアクセスを許可する必要があります。",
    ),
    "localNetworkAccessTitle": MessageLookupByLibrary.simpleMessage(
      "ローカルネットワークへのアクセス",
    ),
    "localNetworkDeniedTip": MessageLookupByLibrary.simpleMessage(
      "ローカルネットワークの権限が拒否されたため gvisor スタックを使用します。LAN にはアクセスできません。",
    ),
    "localNetworkSettingsMessage": MessageLookupByLibrary.simpleMessage(
      "設定で Portal のローカルネットワークへのアクセスを許可してください。",
    ),
    "localProxies": MessageLookupByLibrary.simpleMessage("ローカルプロキシ"),
    "locationPermission": MessageLookupByLibrary.simpleMessage("位置情報の権限"),
    "locationPermissionDeniedMessage": MessageLookupByLibrary.simpleMessage(
      "位置情報の権限が拒否されたため、現在の Wi-Fi 名を取得できません。システム設定で位置情報の権限を手動で有効にしてください。",
    ),
    "locationPermissionDesc": MessageLookupByLibrary.simpleMessage(
      "システムの要件により、Wi-Fi 名の取得には位置情報の権限が必要です。Android では「常に許可」を選択してください。そうしないと、アプリがバックグラウンドにあるときに Wi-Fi 名を取得できません。",
    ),
    "locationPermissionGuide": m48,
    "locationPermissionRequired": MessageLookupByLibrary.simpleMessage(
      "位置情報の権限が必要です",
    ),
    "logLevel": MessageLookupByLibrary.simpleMessage("ログレベル"),
    "logcat": MessageLookupByLibrary.simpleMessage("ログキャプチャ"),
    "logcatDesc": MessageLookupByLibrary.simpleMessage(
      "ログキャプチャを無効にすると、ログの入り口が非表示になります。",
    ),
    "logs": MessageLookupByLibrary.simpleMessage("ログ"),
    "logsAndDiagnostics": MessageLookupByLibrary.simpleMessage("ログと診断"),
    "logsTest": MessageLookupByLibrary.simpleMessage("ログテスト"),
    "loopback": MessageLookupByLibrary.simpleMessage("UWP ループバック解除"),
    "loose": MessageLookupByLibrary.simpleMessage("ゆったり"),
    "managedByProvider": MessageLookupByLibrary.simpleMessage("プロバイダーが管理"),
    "managedByProviderTip": MessageLookupByLibrary.simpleMessage(
      "この値はサブスクリプションから来ています。自分で変更すると、以後の更新ではこの項目に触れません。右クリックまたは長押しでプロバイダーに戻せます。",
    ),
    "managedByYou": MessageLookupByLibrary.simpleMessage("自分で管理"),
    "managedSettingsHint": MessageLookupByLibrary.simpleMessage(
      "閉じた鍵が付いた薄い表示の設定はサブスクリプションが指定しています。タップすると自分で変更できます。",
    ),
    "managedSettingsOwnedHint": MessageLookupByLibrary.simpleMessage(
      "開いた鍵が付いた設定は自分で管理しています。右クリックまたは長押しでプロバイダーに戻せます。",
    ),
    "matchCase": MessageLookupByLibrary.simpleMessage("大文字と小文字を区別"),
    "matchSourceIp": MessageLookupByLibrary.simpleMessage("送信元IPにマッチ"),
    "matchTarget": MessageLookupByLibrary.simpleMessage("MATCH-TARGET"),
    "maxFailedTimes": MessageLookupByLibrary.simpleMessage("最大失敗回数"),
    "maxLengthTip": m49,
    "maximize": MessageLookupByLibrary.simpleMessage("最大化"),
    "memoryAppResident": MessageLookupByLibrary.simpleMessage("常駐メモリ"),
    "memoryAppShared": MessageLookupByLibrary.simpleMessage("アプリと共有"),
    "memoryCoreHeapIdle": MessageLookupByLibrary.simpleMessage("未使用のヒープ"),
    "memoryCoreHeapInuse": MessageLookupByLibrary.simpleMessage("使用中のヒープ"),
    "memoryCoreNotRunning": MessageLookupByLibrary.simpleMessage(
      "コアは実行されていません",
    ),
    "memoryCoreRuntime": MessageLookupByLibrary.simpleMessage("ランタイムのオーバーヘッド"),
    "memoryCoreStack": MessageLookupByLibrary.simpleMessage("ゴルーチンスタック"),
    "memoryEstimateDesc": MessageLookupByLibrary.simpleMessage(
      "プロセスの常駐メモリからの推定値で、システムの表示とは異なる場合があります。",
    ),
    "memoryEstimateSharedDesc": MessageLookupByLibrary.simpleMessage(
      "コアはアプリと同じプロセスで動作します。コア分はランタイム統計から推定し、残りはアプリと共有メモリとして計上します。",
    ),
    "memoryInfo": MessageLookupByLibrary.simpleMessage("メモリ情報"),
    "memoryInfoDesc": MessageLookupByLibrary.simpleMessage("アプリとコアが使用するメモリ"),
    "memoryReleased": MessageLookupByLibrary.simpleMessage("メモリを解放しました"),
    "memoryReleasedSize": m50,
    "menuBarMode": MessageLookupByLibrary.simpleMessage("メニューバーに固定"),
    "menuBarModeDesc": MessageLookupByLibrary.simpleMessage(
      "アプリはメニューバーに常駐し、アイコンからポップオーバーとして開きます。Dock アイコンはありません。ズームボタンでも固定できます。",
    ),
    "messageTest": MessageLookupByLibrary.simpleMessage("メッセージテスト"),
    "messageTestTip": MessageLookupByLibrary.simpleMessage("これはメッセージです。"),
    "minimize": MessageLookupByLibrary.simpleMessage("最小化"),
    "minimizeOnExit": MessageLookupByLibrary.simpleMessage("終了時に最小化"),
    "minutes": MessageLookupByLibrary.simpleMessage("分"),
    "minutesAgo": m51,
    "minutesAgoShort": m52,
    "mixedPort": MessageLookupByLibrary.simpleMessage("Mixedポート"),
    "mode": MessageLookupByLibrary.simpleMessage("モード"),
    "modeNetwork": MessageLookupByLibrary.simpleMessage("ポータルネットワーク"),
    "modeSimple": MessageLookupByLibrary.simpleMessage("シンプルモード"),
    "monochromeIcon": MessageLookupByLibrary.simpleMessage("モノクロームアイコン"),
    "monochromeScheme": MessageLookupByLibrary.simpleMessage("モノクローム"),
    "monthsAgo": m53,
    "monthsAgoShort": m54,
    "more": MessageLookupByLibrary.simpleMessage("その他"),
    "name": MessageLookupByLibrary.simpleMessage("名前"),
    "navigationBarStyle": MessageLookupByLibrary.simpleMessage("ボトムバー"),
    "network": MessageLookupByLibrary.simpleMessage("ネットワーク"),
    "networkAccessDeniedError": m55,
    "networkBadResponseError": m56,
    "networkCancelledError": MessageLookupByLibrary.simpleMessage(
      "リクエストはキャンセルされました",
    ),
    "networkConnectionError": MessageLookupByLibrary.simpleMessage(
      "サーバーに接続できませんでした。ネットワーク接続またはプロキシ設定を確認してください",
    ),
    "networkHostLookupError": MessageLookupByLibrary.simpleMessage(
      "サーバーのアドレスを解決できませんでした。URL が正しいこと、DNS が使えることを確認してください",
    ),
    "networkName": MessageLookupByLibrary.simpleMessage("ネットワーク名"),
    "networkNotFoundError": m57,
    "networkRateLimitedError": MessageLookupByLibrary.simpleMessage(
      "リクエストが多すぎます（HTTP 429）。しばらく待ってから再試行してください",
    ),
    "networkRequestFailed": m58,
    "networkSecret": MessageLookupByLibrary.simpleMessage("ネットワークシークレット"),
    "networkServerError": m59,
    "networkSpeed": MessageLookupByLibrary.simpleMessage("ネットワーク速度"),
    "networkSubscriptionNeeded": MessageLookupByLibrary.simpleMessage(
      "スプリットトンネリングにはポータルネットワーク対応のサブスクリプションが必要です。当社で入手できます。",
    ),
    "networkTakeover": MessageLookupByLibrary.simpleMessage("トラフィックの引き継ぎ"),
    "networkTimeoutError": MessageLookupByLibrary.simpleMessage(
      "リクエストがタイムアウトしました。ネットワークまたはプロキシを確認してから再試行してください",
    ),
    "networkTlsError": MessageLookupByLibrary.simpleMessage(
      "安全な接続に失敗しました。サーバー証明書が無効か、接続が傍受されている可能性があります",
    ),
    "networkType": MessageLookupByLibrary.simpleMessage("ネットワーク種別"),
    "newProxyChain": MessageLookupByLibrary.simpleMessage("新しいチェーン"),
    "nextMatch": MessageLookupByLibrary.simpleMessage("次の一致"),
    "nextServer": MessageLookupByLibrary.simpleMessage("Next server"),
    "no": MessageLookupByLibrary.simpleMessage("いいえ"),
    "noData": MessageLookupByLibrary.simpleMessage("データがありません"),
    "noInfo": MessageLookupByLibrary.simpleMessage("情報がありません"),
    "noLogsToday": MessageLookupByLibrary.simpleMessage("今日のログはありません"),
    "noNetwork": MessageLookupByLibrary.simpleMessage("ネットワークがありません"),
    "noNetworkApp": MessageLookupByLibrary.simpleMessage("ネットワーク不使用アプリ"),
    "noResolveHostname": MessageLookupByLibrary.simpleMessage("ホスト名を解決しない"),
    "noSearchResults": MessageLookupByLibrary.simpleMessage("一致する結果はありません"),
    "nodes": MessageLookupByLibrary.simpleMessage("ノード"),
    "nonTextProviderFile": MessageLookupByLibrary.simpleMessage(
      "この外部リソースはテキストファイルではありません",
    ),
    "none": MessageLookupByLibrary.simpleMessage("なし"),
    "notSelectedTip": MessageLookupByLibrary.simpleMessage(
      "現在のプロキシグループは選択できません",
    ),
    "ntpInterval": MessageLookupByLibrary.simpleMessage("同期間隔（分）"),
    "ntpStatusDesc": MessageLookupByLibrary.simpleMessage(
      "NTP を有効にすると、システムクロックではなく NTP サーバーから時刻を取得します。",
    ),
    "nullProfileDesc": MessageLookupByLibrary.simpleMessage(
      "プロファイルを追加して始めましょう",
    ),
    "nullTip": m60,
    "numberRangeTip": m61,
    "numberTip": m62,
    "obfs": MessageLookupByLibrary.simpleMessage("難読化"),
    "obfsHost": MessageLookupByLibrary.simpleMessage("難読化ホスト"),
    "obfsMode": MessageLookupByLibrary.simpleMessage("難読化モード"),
    "obfsParam": MessageLookupByLibrary.simpleMessage("難読化パラメータ"),
    "obfsPassword": MessageLookupByLibrary.simpleMessage("難読化パスワード"),
    "onDemand": MessageLookupByLibrary.simpleMessage("オンデマンド"),
    "onDemandDesc": MessageLookupByLibrary.simpleMessage(
      "オンデマンドは、除外した Wi-Fi に接続している間プロキシを一時停止します。",
    ),
    "oneline": MessageLookupByLibrary.simpleMessage("1行"),
    "onlyStatisticsProxy": MessageLookupByLibrary.simpleMessage(
      "プロキシトラフィックのみ集計",
    ),
    "openLogsFolder": MessageLookupByLibrary.simpleMessage("ログフォルダーを開く"),
    "openPortal": MessageLookupByLibrary.simpleMessage("ポータルを開く"),
    "openSettings": MessageLookupByLibrary.simpleMessage("設定を開く"),
    "openVpnSettings": MessageLookupByLibrary.simpleMessage("VPN 設定を開く"),
    "optional": MessageLookupByLibrary.simpleMessage("任意"),
    "options": MessageLookupByLibrary.simpleMessage("オプション"),
    "originalRepository": MessageLookupByLibrary.simpleMessage("オリジナルリポジトリ"),
    "other": MessageLookupByLibrary.simpleMessage("その他"),
    "outbound": MessageLookupByLibrary.simpleMessage("アウトバウンド"),
    "outboundExit": MessageLookupByLibrary.simpleMessage("出口"),
    "outboundIp": MessageLookupByLibrary.simpleMessage("アウトバウンド IP"),
    "outboundMode": MessageLookupByLibrary.simpleMessage("アウトバウンドモード"),
    "overrideDestination": MessageLookupByLibrary.simpleMessage("宛先を上書き"),
    "overrideDestinationDesc": MessageLookupByLibrary.simpleMessage(
      "宛先を上書きすると、元のアドレスではなく検出したドメインに接続します。",
    ),
    "overrideEntries": MessageLookupByLibrary.simpleMessage("上書き項目"),
    "pairingCountdown": MessageLookupByLibrary.simpleMessage("コード更新まで"),
    "pairingExpired": MessageLookupByLibrary.simpleMessage(
      "コードの期限が切れました。新しいコードを待っています…",
    ),
    "pairingFailed": MessageLookupByLibrary.simpleMessage(
      "転送に失敗しました。Wi-Fi を確認し、新しいコードをスキャンしてください。",
    ),
    "pairingReceive": MessageLookupByLibrary.simpleMessage("サブスクリプションを受信"),
    "pairingReceiveHint": MessageLookupByLibrary.simpleMessage(
      "サブスクリプションがあるスマートフォンでスキャンしてください",
    ),
    "pairingReceiveNote": MessageLookupByLibrary.simpleMessage(
      "同じ信頼できる Wi-Fi に接続してください。コードは5分ごとに自動更新されます。",
    ),
    "pairingReceived": MessageLookupByLibrary.simpleMessage("サブスクリプションを追加しました"),
    "pairingRenew": MessageLookupByLibrary.simpleMessage("新しいQRコード"),
    "pairingScan": MessageLookupByLibrary.simpleMessage("QRコードをスキャン"),
    "pairingScanHint": MessageLookupByLibrary.simpleMessage(
      "サブスクリプションまたは端末ペアリングのQRコードをスキャンしてください。",
    ),
    "pairingSendHint": m63,
    "pairingSendTitle": MessageLookupByLibrary.simpleMessage("サブスクリプションを送信"),
    "pairingSent": MessageLookupByLibrary.simpleMessage("サブスクリプションを送信しました"),
    "parsePureIp": MessageLookupByLibrary.simpleMessage("純粋なIPを解析"),
    "parsePureIpDesc": MessageLookupByLibrary.simpleMessage(
      "純粋な IP を解析すると、IP アドレスしかない接続をスニッフィングします。",
    ),
    "password": MessageLookupByLibrary.simpleMessage("パスワード"),
    "paste": MessageLookupByLibrary.simpleMessage("貼り付け"),
    "peers": MessageLookupByLibrary.simpleMessage("ピア"),
    "pickFromAlbum": MessageLookupByLibrary.simpleMessage("アルバムから選択"),
    "pinWindow": MessageLookupByLibrary.simpleMessage("最前面に固定"),
    "pingAlternativeWarning": MessageLookupByLibrary.simpleMessage(
      "この方式はコア本来の測定ではありません。小さい数値でも高速な通信は保証されません。pingは確認パケットが戻る速さを示し、帯域幅は回線が運べるデータ量で、実際の通信でしか確認できません。遠いサーバーのほうが帯域幅が広いこともあります。",
    ),
    "pingBeautiful": MessageLookupByLibrary.simpleMessage("見栄え"),
    "pingBeautifulDescription": MessageLookupByLibrary.simpleMessage(
      "トンネル外で直接TCP接続とICMP応答を測定します。両方が応答した場合は平均を表示します。",
    ),
    "pingNormal": MessageLookupByLibrary.simpleMessage("通常"),
    "pingNormalDescription": MessageLookupByLibrary.simpleMessage(
      "Xray のアウトバウンド経由で HTTP 応答を測定します。テストサイトへの TLS は使いません。ノードのトランスポートと多重化はコアが維持します。",
    ),
    "pingTrue": MessageLookupByLibrary.simpleMessage("真の値"),
    "pingTrueDescription": MessageLookupByLibrary.simpleMessage(
      "「真の値」はコア本来の測定です。トンネルを通したリクエスト全体を測り、接続中のインターネット利用に相当します。",
    ),
    "pleaseBindWebDAV": MessageLookupByLibrary.simpleMessage("WebDAVを連携してください"),
    "pleaseEnterScriptName": MessageLookupByLibrary.simpleMessage(
      "スクリプト名を入力してください",
    ),
    "pleaseUploadValidQrcode": MessageLookupByLibrary.simpleMessage(
      "有効なQRコードをアップロードしてください",
    ),
    "plugin": MessageLookupByLibrary.simpleMessage("プラグイン"),
    "pluginCipher": MessageLookupByLibrary.simpleMessage("プラグイン暗号方式"),
    "pluginHost": MessageLookupByLibrary.simpleMessage("プラグインホスト"),
    "pluginMode": MessageLookupByLibrary.simpleMessage("プラグインモード"),
    "pluginPassword": MessageLookupByLibrary.simpleMessage("プラグインパスワード"),
    "pluginPath": MessageLookupByLibrary.simpleMessage("プラグインパス"),
    "pluginUsername": MessageLookupByLibrary.simpleMessage("プラグインユーザー名"),
    "port": MessageLookupByLibrary.simpleMessage("ポート"),
    "portConflictTip": MessageLookupByLibrary.simpleMessage("別のポートを入力してください"),
    "portHopping": MessageLookupByLibrary.simpleMessage("ポートホッピング"),
    "portTip": m64,
    "portValue": m65,
    "portalAutoExcludeHint": MessageLookupByLibrary.simpleMessage(
      "1位の座を競う対象からサーバーを除外します。たとえば、サブスクリプションにロシアのサーバーが含まれる場合は、遅延が最も低くても自動で選択されないよう除外してください。",
    ),
    "portalAutoExcludeOk": MessageLookupByLibrary.simpleMessage("OK"),
    "portalAutoFastest": MessageLookupByLibrary.simpleMessage("自動\n最速"),
    "portalBypassFilter": MessageLookupByLibrary.simpleMessage("ポータルを通さず直接接続"),
    "portalCheckIp": MessageLookupByLibrary.simpleMessage("自分の IP を確認"),
    "portalCheckIpDesc": MessageLookupByLibrary.simpleMessage(
      "api.ipify.org に公衆出口アドレスを問い合わせ、ポータル記録に表示します。既定では無効です（30 秒ごとの第三者リクエストになります）。",
    ),
    "portalConnectionsMore": m66,
    "portalDirectHub": MessageLookupByLibrary.simpleMessage("ダイレクト"),
    "portalDisconnecting": MessageLookupByLibrary.simpleMessage("切断中…"),
    "portalModeProfileMissing": MessageLookupByLibrary.simpleMessage(
      "このモードにはプロフィールが割り当てられていません。サブスクリプション一覧へ移動しますか？",
    ),
    "portalModeProfileMissingAssign": MessageLookupByLibrary.simpleMessage(
      "割り当て",
    ),
    "portalModeProfileMissingCancel": MessageLookupByLibrary.simpleMessage(
      "キャンセル",
    ),
    "portalModeUnavailable": m67,
    "portalModesUnavailable": m68,
    "portalNoConnectionData": MessageLookupByLibrary.simpleMessage(
      "接続データはまだありません",
    ),
    "portalNoCurrentConnections": MessageLookupByLibrary.simpleMessage(
      "現在の接続はありません",
    ),
    "portalNoNodes": MessageLookupByLibrary.simpleMessage(
      "このサブスクリプションにはシンプルポータルのサーバーがありません",
    ),
    "portalNoRules": MessageLookupByLibrary.simpleMessage(
      "このサブスクリプションにはポータルネットワークのルールがありません",
    ),
    "portalNotResponding": MessageLookupByLibrary.simpleMessage("ポータルが応答しません"),
    "portalOff": MessageLookupByLibrary.simpleMessage("ポータルはオフ"),
    "portalRestoreFilter": MessageLookupByLibrary.simpleMessage("ポータル経由に戻す"),
    "portalRules": MessageLookupByLibrary.simpleMessage("ルール"),
    "portalSimpleIntro": MessageLookupByLibrary.simpleMessage(
      "🙋🏼‍♂️ こんにちは！シンプルモードに切り替わりました。\n\nここでは X-Ray が動作し、より多くのブロック回避方法に対応しています。ただし、サービスごとに別の国を選べるのは「ポータルネットワーク」だけです。\n\n⚡️ 稲妻ボタンを長押しすると、遅延を確認する頻度と方法を設定できます。\n✨ 「自動最速」を長押しすると、サーバーを自動選択から除外できます。手動で選ぶことは引き続き可能です。\n\n両方のメニューを開いてみてください。",
    ),
    "portalStartFailed": m69,
    "portalStrikes": m70,
    "portalSwitchFailed": m71,
    "portalTelemetry": MessageLookupByLibrary.simpleMessage("ポータル診断ログ"),
    "portalTelemetryDesc": MessageLookupByLibrary.simpleMessage(
      "adb 診断用に portal-status.log、portal-transitions.log、xray.log を書き込みます。既定では無効です（5 秒ごとに状態ハートビートが起動して書き込みます）。",
    ),
    "ports": MessageLookupByLibrary.simpleMessage("ポート"),
    "preChannelTip": MessageLookupByLibrary.simpleMessage(
      "このプレリリース版は別アプリとしてインストールされ、Portal のプロファイルは参照できません。移行するには、Portal の「バックアップと復元」でバックアップを作成してここで復元するか、リンクからサブスクリプションを追加し直してください。",
    ),
    "preChannelTipTitle": MessageLookupByLibrary.simpleMessage("Portal Pre"),
    "preSharedKey": MessageLookupByLibrary.simpleMessage("事前共有鍵"),
    "preferred": MessageLookupByLibrary.simpleMessage("優先"),
    "prerequisites": MessageLookupByLibrary.simpleMessage("前提条件"),
    "presetRegionChina": MessageLookupByLibrary.simpleMessage("中国"),
    "presetRegionEu": MessageLookupByLibrary.simpleMessage("EU"),
    "presetRegionRussia": MessageLookupByLibrary.simpleMessage("ロシア"),
    "presetRegionUs": MessageLookupByLibrary.simpleMessage("米国"),
    "pressKeyboard": MessageLookupByLibrary.simpleMessage("キーの組み合わせを押してください"),
    "preview": MessageLookupByLibrary.simpleMessage("プレビュー"),
    "previousMatch": MessageLookupByLibrary.simpleMessage("前の一致"),
    "privateKey": MessageLookupByLibrary.simpleMessage("秘密鍵"),
    "privateKeyPassphrase": MessageLookupByLibrary.simpleMessage("秘密鍵のパスフレーズ"),
    "process": MessageLookupByLibrary.simpleMessage("プロセス"),
    "profile": MessageLookupByLibrary.simpleMessage("プロファイル"),
    "profileAddedTip": m72,
    "profileAutoUpdateIntervalInvalidValidationDesc":
        MessageLookupByLibrary.simpleMessage("有効な間隔を入力してください"),
    "profileAutoUpdateIntervalNullValidationDesc":
        MessageLookupByLibrary.simpleMessage("自動更新間隔を入力してください"),
    "profileDaysFigure": m73,
    "profileDetails": MessageLookupByLibrary.simpleMessage("詳細"),
    "profileExpired": MessageLookupByLibrary.simpleMessage("期限切れ"),
    "profileHasUpdate": MessageLookupByLibrary.simpleMessage(
      "プロファイルが変更されています。自動更新を無効にしますか？",
    ),
    "profileHoursFigure": m74,
    "profileLeftOfTotal": m75,
    "profileMinutesFigure": m76,
    "profileNameNullValidationDesc": MessageLookupByLibrary.simpleMessage(
      "プロファイル名を入力してください",
    ),
    "profileNoExpiry": MessageLookupByLibrary.simpleMessage("無期限"),
    "profileSettingsDesc": MessageLookupByLibrary.simpleMessage(
      "このプロファイルにのみ適用されます。追加していない項目はデフォルト値を使用します。",
    ),
    "profileTrafficUnlimited": MessageLookupByLibrary.simpleMessage("無制限"),
    "profileTunSettingsDesc": MessageLookupByLibrary.simpleMessage(
      "このプロファイルにのみ適用され、ネットワーク設定の TUN 上書き項目より優先されます。",
    ),
    "profileTypeCustom": MessageLookupByLibrary.simpleMessage("カスタム"),
    "profileTypeFile": MessageLookupByLibrary.simpleMessage("ファイル"),
    "profileTypeSubscription": MessageLookupByLibrary.simpleMessage(
      "サブスクリプション",
    ),
    "profileUntil": m77,
    "profileUrlInvalidValidationDesc": MessageLookupByLibrary.simpleMessage(
      "有効なプロファイルURLを入力してください",
    ),
    "profileUrlNullValidationDesc": MessageLookupByLibrary.simpleMessage(
      "プロファイルのURLを入力してください",
    ),
    "profiles": MessageLookupByLibrary.simpleMessage("プロファイル"),
    "profilesSort": MessageLookupByLibrary.simpleMessage("プロファイルの並べ替え"),
    "project": MessageLookupByLibrary.simpleMessage("プロジェクト"),
    "protocol": MessageLookupByLibrary.simpleMessage("プロトコル"),
    "protocolParam": MessageLookupByLibrary.simpleMessage("プロトコルパラメータ"),
    "protocolVersion": MessageLookupByLibrary.simpleMessage("プロトコルバージョン"),
    "providerInUse": m78,
    "providerReplacedTip": MessageLookupByLibrary.simpleMessage(
      "編集中にこのプロバイダーが置き換えられました。現在のものを編集するには開き直してください。",
    ),
    "providerUrlTip": MessageLookupByLibrary.simpleMessage("リモートリソースのみ対応しています"),
    "providers": MessageLookupByLibrary.simpleMessage("外部リソース"),
    "proxies": MessageLookupByLibrary.simpleMessage("プロキシ"),
    "proxiesCount": m79,
    "proxiesProfileLabel": m80,
    "proxiesRemovedTip": m81,
    "proxiesReplacedTip": m82,
    "proxyChain": MessageLookupByLibrary.simpleMessage("チェーン"),
    "proxyChainDevice": MessageLookupByLibrary.simpleMessage("端末"),
    "proxyChainEntry": MessageLookupByLibrary.simpleMessage("入口"),
    "proxyChainExit": MessageLookupByLibrary.simpleMessage("出口"),
    "proxyChainHopsDesc": MessageLookupByLibrary.simpleMessage(
      "端末は入口に接続し、通信は出口からインターネットへ出ます。",
    ),
    "proxyChainIncomplete": MessageLookupByLibrary.simpleMessage(
      "名前を付けて、すべてのホップを選んでください",
    ),
    "proxyChainInternet": MessageLookupByLibrary.simpleMessage("インターネット"),
    "proxyChainIsMatchTarget": m83,
    "proxyChainIsRuleTarget": m84,
    "proxyChainMiddle": MessageLookupByLibrary.simpleMessage("中継"),
    "proxyChainMissingHop": m85,
    "proxyChainNameTaken": m86,
    "proxyChainProviderHop": m87,
    "proxyChainRepeatedHop": MessageLookupByLibrary.simpleMessage(
      "同じホップが2回選ばれています",
    ),
    "proxyChainUnchainableHop": m88,
    "proxyChainUnreadableFilter": m89,
    "proxyChains": MessageLookupByLibrary.simpleMessage("プロキシチェーン"),
    "proxyChainsDesc": MessageLookupByLibrary.simpleMessage(
      "通信は順番に各ホップを通り、サイトからは出口だけが見えます。チェーンはこの端末に保存され、まだバックアップには含まれません。",
    ),
    "proxyChainsTitle": MessageLookupByLibrary.simpleMessage("プロキシチェーン"),
    "proxyGroup": MessageLookupByLibrary.simpleMessage("プロキシグループ"),
    "proxyGroupEmpty": MessageLookupByLibrary.simpleMessage("プロキシグループが空です"),
    "proxyGroupInUse": m90,
    "proxyGroupsAfterStart": MessageLookupByLibrary.simpleMessage(
      "起動するとここにグループが表示されます",
    ),
    "proxyGroupsCount": m91,
    "proxyProviders": MessageLookupByLibrary.simpleMessage("プロキシプロバイダー"),
    "proxyType": MessageLookupByLibrary.simpleMessage("プロキシタイプ"),
    "pruneCache": MessageLookupByLibrary.simpleMessage("キャッシュを整理"),
    "publicKey": MessageLookupByLibrary.simpleMessage("公開鍵"),
    "pureBlack": MessageLookupByLibrary.simpleMessage("ピュアブラック"),
    "pureBlackMode": MessageLookupByLibrary.simpleMessage("ピュアブラックモード"),
    "qrcode": MessageLookupByLibrary.simpleMessage("QRコード"),
    "qrcodeDesc": MessageLookupByLibrary.simpleMessage(
      "QRコードをスキャンしてプロファイルを取得します",
    ),
    "qrcodeTooLongTip": MessageLookupByLibrary.simpleMessage(
      "このリンクは長すぎて QR コードにできません。「リンクをコピー」を使ってください。",
    ),
    "quickActions": MessageLookupByLibrary.simpleMessage("クイック操作"),
    "quickEdit": MessageLookupByLibrary.simpleMessage("クイック編集"),
    "quickSettingsGuideAdd": MessageLookupByLibrary.simpleMessage(
      "П タイルを上へドラッグ",
    ),
    "quickSettingsGuideDeviceNote": MessageLookupByLibrary.simpleMessage(
      "手順は機種によって異なります。",
    ),
    "quickSettingsGuidePencil": MessageLookupByLibrary.simpleMessage("鉛筆をタップ"),
    "quickSettingsGuidePull": MessageLookupByLibrary.simpleMessage("シェードを開く"),
    "quickSettingsGuideScroll": MessageLookupByLibrary.simpleMessage("下にスクロール"),
    "recentRequests": MessageLookupByLibrary.simpleMessage("最近のリクエスト"),
    "recommendedIcons": MessageLookupByLibrary.simpleMessage("おすすめ"),
    "recordType": MessageLookupByLibrary.simpleMessage("レコードタイプ"),
    "redirPort": MessageLookupByLibrary.simpleMessage("Redirポート"),
    "redo": MessageLookupByLibrary.simpleMessage("やり直す"),
    "regex": MessageLookupByLibrary.simpleMessage("正規表現"),
    "releaseMemory": MessageLookupByLibrary.simpleMessage("メモリを解放"),
    "releaseMemoryFailed": MessageLookupByLibrary.simpleMessage(
      "メモリの解放に失敗しました",
    ),
    "remote": MessageLookupByLibrary.simpleMessage("リモート"),
    "remoteDestination": MessageLookupByLibrary.simpleMessage("リモート宛先"),
    "remoteDnsResolve": MessageLookupByLibrary.simpleMessage("リモート DNS 解決"),
    "remove": MessageLookupByLibrary.simpleMessage("削除"),
    "rename": MessageLookupByLibrary.simpleMessage("名前を変更"),
    "renew": MessageLookupByLibrary.simpleMessage("更新する"),
    "replace": MessageLookupByLibrary.simpleMessage("置換"),
    "replaceAll": MessageLookupByLibrary.simpleMessage("すべて置換"),
    "request": MessageLookupByLibrary.simpleMessage("リクエスト"),
    "requestHeaders": MessageLookupByLibrary.simpleMessage("リクエストヘッダー"),
    "requests": MessageLookupByLibrary.simpleMessage("リクエスト"),
    "requestsAndUpdates": MessageLookupByLibrary.simpleMessage("リクエストと更新"),
    "required": MessageLookupByLibrary.simpleMessage("必須"),
    "reset": MessageLookupByLibrary.simpleMessage("リセット"),
    "resetApp": MessageLookupByLibrary.simpleMessage("アプリをリセット"),
    "resetAppTip": MessageLookupByLibrary.simpleMessage(
      "すべてのプロファイル、設定、アプリの作業フォルダーを削除し、アプリを終了します。続行しますか？",
    ),
    "resetPageChangesTip": MessageLookupByLibrary.simpleMessage(
      "このページには変更があります。リセットしてもよろしいですか？",
    ),
    "resetTip": MessageLookupByLibrary.simpleMessage("リセットしてもよろしいですか？"),
    "resourceUpdateInterval": MessageLookupByLibrary.simpleMessage("自動更新間隔"),
    "resourceUpdateIntervalTip": MessageLookupByLibrary.simpleMessage(
      "自動更新間隔は0より大きくしてください",
    ),
    "resources": MessageLookupByLibrary.simpleMessage("リソース"),
    "respectRules": MessageLookupByLibrary.simpleMessage("ルールに従う"),
    "respectRulesDesc": MessageLookupByLibrary.simpleMessage(
      "ルールに従うを有効にすると DNS 接続がルールに従います。Proxy Server Nameserver の設定が必要です。",
    ),
    "responseCode": MessageLookupByLibrary.simpleMessage("応答コード"),
    "restart": MessageLookupByLibrary.simpleMessage("再起動"),
    "restartCoreTip": MessageLookupByLibrary.simpleMessage("コアを再起動してもよろしいですか？"),
    "restore": MessageLookupByLibrary.simpleMessage("復元"),
    "restoreAllData": MessageLookupByLibrary.simpleMessage("すべてのデータを復元"),
    "restoreOnlyConfig": MessageLookupByLibrary.simpleMessage("プロファイルのみ復元"),
    "restoreStrategy": MessageLookupByLibrary.simpleMessage("復元方式"),
    "restoreStrategyCompatible": MessageLookupByLibrary.simpleMessage("互換"),
    "restoreStrategyOverride": MessageLookupByLibrary.simpleMessage("上書き"),
    "restoreSuccess": MessageLookupByLibrary.simpleMessage("復元が完了しました"),
    "result": MessageLookupByLibrary.simpleMessage("結果"),
    "retry": MessageLookupByLibrary.simpleMessage("再試行"),
    "returnAllToProvider": MessageLookupByLibrary.simpleMessage("設定をプロバイダーに戻す"),
    "returnAllToProviderTip": MessageLookupByLibrary.simpleMessage(
      "自分で変更したすべての設定が再びサブスクリプションに従います。",
    ),
    "returnToProvider": MessageLookupByLibrary.simpleMessage("プロバイダーに戻す"),
    "routeAddress": MessageLookupByLibrary.simpleMessage("ルートアドレス"),
    "routeExcludeAddress": MessageLookupByLibrary.simpleMessage("ルート除外アドレス"),
    "routingMark": MessageLookupByLibrary.simpleMessage("ルーティングマーク"),
    "ru": MessageLookupByLibrary.simpleMessage("ロシア語"),
    "rule": MessageLookupByLibrary.simpleMessage("ルール"),
    "ruleActionAndDesc": MessageLookupByLibrary.simpleMessage("論理ルール AND"),
    "ruleActionDomainDesc": MessageLookupByLibrary.simpleMessage("完全なドメインにマッチ"),
    "ruleActionDomainKeywordDesc": MessageLookupByLibrary.simpleMessage(
      "ドメインキーワードにマッチ",
    ),
    "ruleActionDomainRegexDesc": MessageLookupByLibrary.simpleMessage(
      "ドメインの正規表現でマッチ",
    ),
    "ruleActionDomainSuffixDesc": MessageLookupByLibrary.simpleMessage(
      "ドメインサフィックスにマッチ",
    ),
    "ruleActionDomainWildcardDesc": MessageLookupByLibrary.simpleMessage(
      "ワイルドカードでマッチ（* と ? のみ対応）",
    ),
    "ruleActionDscpDesc": MessageLookupByLibrary.simpleMessage(
      "DSCPマークにマッチ（tproxy udpインバウンドのみ）",
    ),
    "ruleActionDstPortDesc": MessageLookupByLibrary.simpleMessage(
      "宛先ポート範囲にマッチ",
    ),
    "ruleActionGeoipDesc": MessageLookupByLibrary.simpleMessage("IPの国コードにマッチ"),
    "ruleActionGeositeDesc": MessageLookupByLibrary.simpleMessage(
      "Geosite 内のドメインにマッチ",
    ),
    "ruleActionInNameDesc": MessageLookupByLibrary.simpleMessage("インバウンド名にマッチ"),
    "ruleActionInPortDesc": MessageLookupByLibrary.simpleMessage(
      "インバウンドポートにマッチ",
    ),
    "ruleActionInTypeDesc": MessageLookupByLibrary.simpleMessage(
      "インバウンドタイプにマッチ",
    ),
    "ruleActionInUserDesc": MessageLookupByLibrary.simpleMessage(
      "インバウンドユーザー名にマッチ（/ で複数指定可）",
    ),
    "ruleActionIpAsnDesc": MessageLookupByLibrary.simpleMessage(
      "IPが属するASNにマッチ",
    ),
    "ruleActionIpCidr6Desc": MessageLookupByLibrary.simpleMessage(
      "IPアドレス範囲にマッチ（IP-CIDR6 は別名です）",
    ),
    "ruleActionIpCidrDesc": MessageLookupByLibrary.simpleMessage(
      "IPアドレス範囲にマッチ",
    ),
    "ruleActionIpSuffixDesc": MessageLookupByLibrary.simpleMessage(
      "IPサフィックス範囲にマッチ",
    ),
    "ruleActionMatchDesc": MessageLookupByLibrary.simpleMessage(
      "すべてのリクエストにマッチ（条件不要）",
    ),
    "ruleActionNetworkDesc": MessageLookupByLibrary.simpleMessage(
      "TCPまたはUDPにマッチ",
    ),
    "ruleActionNotDesc": MessageLookupByLibrary.simpleMessage("論理ルール NOT"),
    "ruleActionOrDesc": MessageLookupByLibrary.simpleMessage("論理ルール OR"),
    "ruleActionProcessNameDesc": MessageLookupByLibrary.simpleMessage(
      "プロセス名でマッチ（Androidではパッケージ名にマッチ）",
    ),
    "ruleActionProcessNameRegexDesc": MessageLookupByLibrary.simpleMessage(
      "プロセス名の正規表現でマッチ（Androidではパッケージ名にマッチ）",
    ),
    "ruleActionProcessNameWildcardDesc": MessageLookupByLibrary.simpleMessage(
      "プロセス名のワイルドカードでマッチ（* と ? のみ対応）",
    ),
    "ruleActionProcessPathDesc": MessageLookupByLibrary.simpleMessage(
      "プロセスのフルパスでマッチ",
    ),
    "ruleActionProcessPathRegexDesc": MessageLookupByLibrary.simpleMessage(
      "プロセスパスの正規表現でマッチ",
    ),
    "ruleActionProcessPathWildcardDesc": MessageLookupByLibrary.simpleMessage(
      "プロセスパスのワイルドカードでマッチ（* と ? のみ対応）",
    ),
    "ruleActionRematchNameDesc": MessageLookupByLibrary.simpleMessage(
      "再マッチ名にマッチ（複数は / で区切る）",
    ),
    "ruleActionRuleSetDesc": MessageLookupByLibrary.simpleMessage(
      "ルールセットを参照します。rule-providersの設定が必要です",
    ),
    "ruleActionSrcGeoipDesc": MessageLookupByLibrary.simpleMessage(
      "送信元IPの国コードにマッチ",
    ),
    "ruleActionSrcIpAsnDesc": MessageLookupByLibrary.simpleMessage(
      "送信元IPが属するASNにマッチ",
    ),
    "ruleActionSrcIpCidrDesc": MessageLookupByLibrary.simpleMessage(
      "送信元IPアドレス範囲にマッチ",
    ),
    "ruleActionSrcIpSuffixDesc": MessageLookupByLibrary.simpleMessage(
      "送信元IPサフィックス範囲にマッチ",
    ),
    "ruleActionSrcPortDesc": MessageLookupByLibrary.simpleMessage(
      "送信元ポート範囲にマッチ",
    ),
    "ruleActionSubRuleDesc": MessageLookupByLibrary.simpleMessage(
      "サブルールへマッチします。括弧の使い方に注意してください",
    ),
    "ruleActionUidDesc": MessageLookupByLibrary.simpleMessage(
      "LinuxのユーザーIDにマッチ",
    ),
    "ruleEmpty": MessageLookupByLibrary.simpleMessage("ルールが空です"),
    "ruleListInvalid": MessageLookupByLibrary.simpleMessage(
      "ルールは 1 項目に 1 つのルールを書いた YAML リストにしてください。例：- DOMAIN,example.com,DIRECT",
    ),
    "rulePresetBittorrentDirect": MessageLookupByLibrary.simpleMessage(
      "BitTorrent を直接接続",
    ),
    "rulePresetBlockDot": MessageLookupByLibrary.simpleMessage(
      "DNS over TLS をブロック",
    ),
    "rulePresetBlockLoopback": MessageLookupByLibrary.simpleMessage(
      "プロキシのループバックを防止",
    ),
    "rulePresetBlockQuic": MessageLookupByLibrary.simpleMessage("QUIC をブロック"),
    "rulePresetBlockStun": MessageLookupByLibrary.simpleMessage("STUN をブロック"),
    "rulePresetLanDirect": MessageLookupByLibrary.simpleMessage("LAN 直接接続"),
    "rulePresetSystemServicesDirect": MessageLookupByLibrary.simpleMessage(
      "Apple と Microsoft に直接接続",
    ),
    "ruleProviders": MessageLookupByLibrary.simpleMessage("ルールプロバイダー"),
    "ruleSet": MessageLookupByLibrary.simpleMessage("ルールセット"),
    "ruleSetEmptyTip": MessageLookupByLibrary.simpleMessage(
      "ルールセットに使用できるエントリがありません",
    ),
    "ruleSetInvalidTip": MessageLookupByLibrary.simpleMessage(
      "この mrs ファイルを読み込めません",
    ),
    "ruleSetMixedTip": MessageLookupByLibrary.simpleMessage(
      "ルールセットにドメインと IP 範囲が混在しているため、種類を判別できません",
    ),
    "ruleTarget": MessageLookupByLibrary.simpleMessage("ルールターゲット"),
    "ruleTextInvalid": MessageLookupByLibrary.simpleMessage(
      "ルールは対応する種類で始めてください。例：DOMAIN,example.com,DIRECT",
    ),
    "rules": MessageLookupByLibrary.simpleMessage("ルール"),
    "rulesCount": m92,
    "runtimeConfig": MessageLookupByLibrary.simpleMessage("ランタイム設定"),
    "safeModeAppTitle": m93,
    "saturation": MessageLookupByLibrary.simpleMessage("彩度"),
    "save": MessageLookupByLibrary.simpleMessage("保存"),
    "saveChanges": MessageLookupByLibrary.simpleMessage("変更を保存しますか？"),
    "script": MessageLookupByLibrary.simpleMessage("スクリプト"),
    "scriptModeDesc": MessageLookupByLibrary.simpleMessage(
      "スクリプトモード：拡張スクリプトでプロファイル全体を書き換えます",
    ),
    "scrollToSelected": MessageLookupByLibrary.simpleMessage("選択項目へスクロール"),
    "search": MessageLookupByLibrary.simpleMessage("検索"),
    "seconds": MessageLookupByLibrary.simpleMessage("秒"),
    "secondsCount": m94,
    "secretKey": MessageLookupByLibrary.simpleMessage("キー"),
    "sectionsInEffect": m95,
    "select": MessageLookupByLibrary.simpleMessage("選択"),
    "selectAll": MessageLookupByLibrary.simpleMessage("すべて選択"),
    "selectRuleSet": MessageLookupByLibrary.simpleMessage("ルールセットを選択してください"),
    "selectSplitStrategy": MessageLookupByLibrary.simpleMessage(
      "振り分け戦略を選択してください",
    ),
    "send": MessageLookupByLibrary.simpleMessage("送信"),
    "sendDeviceHeaders": MessageLookupByLibrary.simpleMessage("HWID を送信"),
    "sendFromPhone": MessageLookupByLibrary.simpleMessage("スマートフォンから送信"),
    "sendFromPhoneConfirmTitle": MessageLookupByLibrary.simpleMessage(
      "スマートフォンから届いたリンクをインポートしますか？",
    ),
    "sendFromPhoneNoNetwork": MessageLookupByLibrary.simpleMessage(
      "このデバイスはローカルネットワークに接続されていません",
    ),
    "sendFromPhonePageHint": MessageLookupByLibrary.simpleMessage(
      "サブスクリプションリンクまたはプロキシ共有リンク",
    ),
    "sendFromPhonePageSent": MessageLookupByLibrary.simpleMessage(
      "送信しました。もう一方のデバイスでインポートを確認してください。",
    ),
    "sendFromPhonePageTitle": MessageLookupByLibrary.simpleMessage(
      "Portal にリンクを送信",
    ),
    "sendFromPhonePermissionDenied": MessageLookupByLibrary.simpleMessage(
      "スマートフォンからリンクを受け取るには、Portal がローカルネットワークにアクセスするための「付近のデバイス」権限が必要です。アプリの設定でオンにしてください。",
    ),
    "sendFromPhoneTip": MessageLookupByLibrary.simpleMessage(
      "スマートフォンのカメラでコードをスキャンし、開いたページにリンクを貼り付けてください。両方のデバイスを同じネットワークに接続する必要があります。Android 17 以降でページが開かない場合は、スマートフォンのブラウザに「付近のデバイス」権限を許可してください。",
    ),
    "server": MessageLookupByLibrary.simpleMessage("サーバー"),
    "serviceAbnormalCount": m96,
    "serviceAllAvailable": MessageLookupByLibrary.simpleMessage("すべて利用可能"),
    "serviceAvailable": MessageLookupByLibrary.simpleMessage("利用可能"),
    "serviceBlocked": MessageLookupByLibrary.simpleMessage("ブロック済み"),
    "serviceCheckAll": MessageLookupByLibrary.simpleMessage("すべて検査"),
    "serviceComingSoon": MessageLookupByLibrary.simpleMessage("近日提供予定"),
    "serviceDisallowedIsp": MessageLookupByLibrary.simpleMessage(
      "許可されていない ISP",
    ),
    "serviceFailed": MessageLookupByLibrary.simpleMessage("検出に失敗しました"),
    "serviceManage": MessageLookupByLibrary.simpleMessage("サービスを管理"),
    "serviceOriginalsOnly": MessageLookupByLibrary.simpleMessage("オリジナル作品のみ"),
    "servicePending": MessageLookupByLibrary.simpleMessage("未検査"),
    "serviceRestricted": MessageLookupByLibrary.simpleMessage("アクセス制限"),
    "serviceShownOnDashboard": MessageLookupByLibrary.simpleMessage(
      "ダッシュボードに表示",
    ),
    "serviceStatus": MessageLookupByLibrary.simpleMessage("サービスの状態"),
    "serviceUnavailable": MessageLookupByLibrary.simpleMessage("利用不可"),
    "serviceUnsupportedRegion": MessageLookupByLibrary.simpleMessage("対象外の地域"),
    "settingEntries": MessageLookupByLibrary.simpleMessage("設定項目"),
    "settings": MessageLookupByLibrary.simpleMessage("設定"),
    "settingsCount": m97,
    "shareLinkUnreadable": m98,
    "shareLinksInvalid": MessageLookupByLibrary.simpleMessage(
      "リンクからプロキシを読み取れませんでした",
    ),
    "shareLogs": MessageLookupByLibrary.simpleMessage("ログを共有"),
    "shareQrcodeTip": MessageLookupByLibrary.simpleMessage(
      "別のデバイスの Portal でスキャンすると、このプロファイルをインポートできます。",
    ),
    "sharingDisable": MessageLookupByLibrary.simpleMessage("共有をオフにする"),
    "sharingDisableInfo": MessageLookupByLibrary.simpleMessage(
      "共有をオフにすると、他の端末はこの接続を利用できなくなります。Portal は共有を元に戻しません。",
    ),
    "sharingPrompt": m99,
    "sharingRemember": MessageLookupByLibrary.simpleMessage("次回から確認しない"),
    "sharingRoutes": MessageLookupByLibrary.simpleMessage("一時ルート"),
    "sharingRoutesInfo": MessageLookupByLibrary.simpleMessage(
      "ポータルと DNS サーバーへの一時ルートはすべてのアプリに適用されます。停止時に Portal が削除します。",
    ),
    "sharingTitle": MessageLookupByLibrary.simpleMessage("インターネット共有"),
    "show": MessageLookupByLibrary.simpleMessage("表示"),
    "showLess": MessageLookupByLibrary.simpleMessage("折りたたむ"),
    "showMore": MessageLookupByLibrary.simpleMessage("展開"),
    "showNotificationStopAction": MessageLookupByLibrary.simpleMessage(
      "通知に停止ボタンを表示",
    ),
    "showPassword": MessageLookupByLibrary.simpleMessage("パスワードを表示"),
    "sidebarBlurDesc": MessageLookupByLibrary.simpleMessage(
      "背景のぼかしでは、ウィンドウの背後のデスクトップがサイドバー越しに見えます。",
    ),
    "silentLaunch": MessageLookupByLibrary.simpleMessage("サイレント起動"),
    "silentLaunchDesc": MessageLookupByLibrary.simpleMessage(
      "サイレント起動ではウィンドウを表示しません。",
    ),
    "singleAdd": MessageLookupByLibrary.simpleMessage("個別追加"),
    "singleImport": MessageLookupByLibrary.simpleMessage("個別インポート"),
    "singleShareLinkOnly": MessageLookupByLibrary.simpleMessage(
      "ここにはリンクを 1 つだけ入力してください。複数の場合は一覧のクイック編集を使ってください",
    ),
    "singleValueTip": m100,
    "site": MessageLookupByLibrary.simpleMessage("サイト"),
    "size": MessageLookupByLibrary.simpleMessage("サイズ"),
    "skipCertVerify": MessageLookupByLibrary.simpleMessage("証明書の検証をスキップ"),
    "skipDomain": MessageLookupByLibrary.simpleMessage("スキップするドメイン"),
    "skipDomainDesc": MessageLookupByLibrary.simpleMessage(
      "スキップするドメインにあるドメインを検出しても使用しません。",
    ),
    "skipDstAddress": MessageLookupByLibrary.simpleMessage("スキップする宛先アドレス"),
    "skipSrcAddress": MessageLookupByLibrary.simpleMessage("スキップする送信元アドレス"),
    "slide": MessageLookupByLibrary.simpleMessage("スライド"),
    "sliders": MessageLookupByLibrary.simpleMessage("スライダ"),
    "sniffProtocols": MessageLookupByLibrary.simpleMessage("プロトコル"),
    "sniffer": MessageLookupByLibrary.simpleMessage("スニッファー"),
    "snifferStatusDesc": MessageLookupByLibrary.simpleMessage(
      "スニッファーは TLS・HTTP・QUIC の通信からドメインを読み取り、ルールで照合できるようにします。",
    ),
    "socksPort": MessageLookupByLibrary.simpleMessage("SOCKSポート"),
    "softStyle": MessageLookupByLibrary.simpleMessage("ソフト"),
    "sort": MessageLookupByLibrary.simpleMessage("並べ替え"),
    "sortAsSubscription": MessageLookupByLibrary.simpleMessage("サブスクリプション順"),
    "sortByName": MessageLookupByLibrary.simpleMessage("名前順"),
    "sortByPing": MessageLookupByLibrary.simpleMessage("遅延順"),
    "sortTooltip": m101,
    "source": MessageLookupByLibrary.simpleMessage("ソース"),
    "specialProxy": MessageLookupByLibrary.simpleMessage("特殊プロキシ"),
    "specialRules": MessageLookupByLibrary.simpleMessage("特殊ルール"),
    "spectrum": MessageLookupByLibrary.simpleMessage("スペクトル"),
    "speedKilobytes": m102,
    "speedStatistics": MessageLookupByLibrary.simpleMessage("速度統計"),
    "splitStrategy": MessageLookupByLibrary.simpleMessage("振り分け戦略"),
    "splitStrategyNotEmpty": MessageLookupByLibrary.simpleMessage(
      "振り分け戦略は空にできません",
    ),
    "ssidsEmpty": MessageLookupByLibrary.simpleMessage("SSIDが空です"),
    "stableImportRetry": MessageLookupByLibrary.simpleMessage("再試行"),
    "stableImportSkip": MessageLookupByLibrary.simpleMessage("移行せずに続行"),
    "stableImportTip": MessageLookupByLibrary.simpleMessage(
      "Portal Pre はまだ Portal のプロファイルと設定を取り込めていません。Portal が起動している場合は終了してから再試行してください。",
    ),
    "stableImportTitle": MessageLookupByLibrary.simpleMessage(
      "Portal のプロファイルを移行",
    ),
    "stackMode": MessageLookupByLibrary.simpleMessage("スタックモード"),
    "stackTrace": MessageLookupByLibrary.simpleMessage("スタックトレース"),
    "standard": MessageLookupByLibrary.simpleMessage("標準"),
    "standardModeDesc": MessageLookupByLibrary.simpleMessage(
      "標準モード：プロファイルにルールを追加します",
    ),
    "start": MessageLookupByLibrary.simpleMessage("開始"),
    "startFromScratch": MessageLookupByLibrary.simpleMessage("最初から作成"),
    "startVpn": MessageLookupByLibrary.simpleMessage("VPNを起動しています…"),
    "startVpnNetwork": MessageLookupByLibrary.simpleMessage(
      "VPN は分割トンネルで起動します",
    ),
    "startVpnSimple": MessageLookupByLibrary.simpleMessage(
      "VPN はシンプルモードで起動します",
    ),
    "startupAndBackground": MessageLookupByLibrary.simpleMessage("起動とバックグラウンド"),
    "status": MessageLookupByLibrary.simpleMessage("状態"),
    "statusDesc": MessageLookupByLibrary.simpleMessage(
      "DNS を無効にすると、システム DNS を使用します。",
    ),
    "stop": MessageLookupByLibrary.simpleMessage("停止"),
    "stopVpn": MessageLookupByLibrary.simpleMessage("VPNを停止しています…"),
    "strategy": MessageLookupByLibrary.simpleMessage("戦略"),
    "strictRoute": MessageLookupByLibrary.simpleMessage("厳格なルーティング"),
    "strictRouteDesc": MessageLookupByLibrary.simpleMessage(
      "厳格なルーティングは DNS などの通信が TUN を迂回するのを防ぎます。IPv6 がオフの場合、この端末の IPv6 通信は遮断されます。",
    ),
    "style": MessageLookupByLibrary.simpleMessage("スタイル"),
    "submit": MessageLookupByLibrary.simpleMessage("送信"),
    "subscriptionConnectedSuccessfully": MessageLookupByLibrary.simpleMessage(
      "接続成功",
    ),
    "subscriptionExpired": MessageLookupByLibrary.simpleMessage(
      "サブスクリプションは終了しました",
    ),
    "subscriptionExpiresInDays": m103,
    "subscriptionExpiresInHours": m104,
    "subscriptionExpiresInMinutes": m105,
    "subscriptionExpiresSoon": MessageLookupByLibrary.simpleMessage(
      "サブスクリプションがまもなく終了します",
    ),
    "subscriptionExpiresToday": MessageLookupByLibrary.simpleMessage(
      "サブスクリプションは今日で終了します",
    ),
    "subscriptionExpiryPaymentWarning": MessageLookupByLibrary.simpleMessage(
      "終了後に別のVPNがないと、支払いサイトにアクセスできず、更新できなくなる可能性があります。",
    ),
    "subscriptionFormatCached": MessageLookupByLibrary.simpleMessage(
      "このバージョンはまだコア起動で確認されていません。",
    ),
    "subscriptionFormatCount": m106,
    "subscriptionFormatInvalid": MessageLookupByLibrary.simpleMessage(
      "保存ファイルに不完全または未対応のノード定義が含まれています。",
    ),
    "subscriptionFormatLaunched": MessageLookupByLibrary.simpleMessage(
      "コアがこの保存バージョンを承認しました。",
    ),
    "subscriptionFormatMissing": MessageLookupByLibrary.simpleMessage(
      "保存された形式がありません。",
    ),
    "subscriptionFormatNoNodes": MessageLookupByLibrary.simpleMessage(
      "保存ファイルに使用可能なノード定義がありません。",
    ),
    "subscriptionFormatNoRules": MessageLookupByLibrary.simpleMessage(
      "このファイルにはサーバーがありますが、ポータルネットワークのルーティングルールがありません。",
    ),
    "subscriptionFormatPlaceholder": MessageLookupByLibrary.simpleMessage(
      "プロバイダーが App not supported のプレースホルダーを返しました。",
    ),
    "subscriptionFormatStartFailed": MessageLookupByLibrary.simpleMessage(
      "このバージョンではコアを起動できませんでした。ログを確認してください。",
    ),
    "subscriptionFormatUnavailable": m107,
    "subscriptionFormatUnsupported": MessageLookupByLibrary.simpleMessage(
      "このファイルには共有リンクがありますが、実行可能な X-Ray 設定がありません。",
    ),
    "subscriptionFormatUnusable": MessageLookupByLibrary.simpleMessage(
      "この保存形式には使用可能なサーバーがありません。",
    ),
    "subscriptionInfo": MessageLookupByLibrary.simpleMessage("サブスクリプション情報"),
    "subscriptionLastConnected": MessageLookupByLibrary.simpleMessage("最終接続"),
    "subscriptionMihomoAbsent": MessageLookupByLibrary.simpleMessage(
      "Mihomo / ゴースト：形式なし",
    ),
    "subscriptionMihomoPresent": MessageLookupByLibrary.simpleMessage(
      "Mihomo / ゴースト：形式あり",
    ),
    "subscriptionNodeConversionWarning": MessageLookupByLibrary.simpleMessage(
      "サーバーノードのみ変換します。Xray のルーティング、予備経路、監視設定はシンプルモードに残り、Mihomo へ移行できません。",
    ),
    "subscriptionRestoreFailed": MessageLookupByLibrary.simpleMessage(
      "以前の正常なサブスクリプションを復元できませんでした。",
    ),
    "subscriptionRestoreQuestion": MessageLookupByLibrary.simpleMessage(
      "以前の正常なサブスクリプションを復元しますか？",
    ),
    "subscriptionRestoreUnavailable": MessageLookupByLibrary.simpleMessage(
      "復元できる以前の正常なサブスクリプションがありません。",
    ),
    "subscriptionRollback": MessageLookupByLibrary.simpleMessage("元に戻す"),
    "subscriptionTicketNodes": m108,
    "subscriptionUpdateFailed": MessageLookupByLibrary.simpleMessage(
      "サブスクリプションの更新に失敗しました。最後に受け入れた設定を保持しています。",
    ),
    "subscriptionUsageModes": MessageLookupByLibrary.simpleMessage(
      "サブスクリプションの用途:",
    ),
    "subscriptionXrayAbsent": MessageLookupByLibrary.simpleMessage("Xray：形式なし"),
    "subscriptionXrayPresent": MessageLookupByLibrary.simpleMessage(
      "Xray：形式あり",
    ),
    "sudoPasswordTitle": MessageLookupByLibrary.simpleMessage("sudo のパスワードを入力"),
    "support": MessageLookupByLibrary.simpleMessage("サポート"),
    "suspended": MessageLookupByLibrary.simpleMessage("一時停止中…"),
    "switchProfile": MessageLookupByLibrary.simpleMessage("プロファイルを切り替え"),
    "sync": MessageLookupByLibrary.simpleMessage("同期"),
    "system": MessageLookupByLibrary.simpleMessage("システム"),
    "systemApp": MessageLookupByLibrary.simpleMessage("システムアプリ"),
    "systemProxy": MessageLookupByLibrary.simpleMessage("システムプロキシ"),
    "tab": MessageLookupByLibrary.simpleMessage("タブ"),
    "tabAnimation": MessageLookupByLibrary.simpleMessage("タブアニメーション"),
    "takeOver": MessageLookupByLibrary.simpleMessage("変更する"),
    "tapIconToRetry": MessageLookupByLibrary.simpleMessage("アイコンをタップして再試行"),
    "tapToAuthorize": MessageLookupByLibrary.simpleMessage("タップして許可"),
    "target": MessageLookupByLibrary.simpleMessage("宛先"),
    "tcpConcurrent": MessageLookupByLibrary.simpleMessage("TCP同時接続"),
    "testInterval": MessageLookupByLibrary.simpleMessage("テスト間隔"),
    "testShort": MessageLookupByLibrary.simpleMessage("Test"),
    "testUrl": MessageLookupByLibrary.simpleMessage("テストURL"),
    "testWhenUsed": MessageLookupByLibrary.simpleMessage("使用時にテスト"),
    "textScale": MessageLookupByLibrary.simpleMessage("テキストの拡大縮小"),
    "textScalePreview": MessageLookupByLibrary.simpleMessage(
      "アプリ内の文字はこの大きさで表示されます",
    ),
    "theme": MessageLookupByLibrary.simpleMessage("テーマ"),
    "themeColor": MessageLookupByLibrary.simpleMessage("テーマカラー"),
    "themeMode": MessageLookupByLibrary.simpleMessage("外観"),
    "themeStyle": MessageLookupByLibrary.simpleMessage("テーマモード"),
    "themeStyleDesc": MessageLookupByLibrary.simpleMessage(
      "FLClashX はウィジェットをグリッド表示します。Portal Classic は円形のポータル、Portal Space は光るゲートとネオンカラーを使います。",
    ),
    "themeStyleEnhanced": MessageLookupByLibrary.simpleMessage(
      "Portal Classic",
    ),
    "themeStyleOriginal": MessageLookupByLibrary.simpleMessage("FLClashX"),
    "themeStyleSpace": MessageLookupByLibrary.simpleMessage("Portal Space"),
    "ticketBackupHint": MessageLookupByLibrary.simpleMessage(
      "システムがバックアップを作成できるように、選択した設定で一度接続してください。",
    ),
    "ticketCreated": MessageLookupByLibrary.simpleMessage("作成日"),
    "ticketDeviceLimit": MessageLookupByLibrary.simpleMessage("デバイス上限"),
    "ticketDevices": MessageLookupByLibrary.simpleMessage("デバイス"),
    "ticketEmail": MessageLookupByLibrary.simpleMessage("メールアドレス"),
    "ticketLastBackup": MessageLookupByLibrary.simpleMessage("前回のバックアップ："),
    "ticketLastReset": MessageLookupByLibrary.simpleMessage("前回の通信量リセット"),
    "ticketLifetimeTraffic": MessageLookupByLibrary.simpleMessage("累計通信量"),
    "ticketNoBackup": MessageLookupByLibrary.simpleMessage("バックアップなし"),
    "ticketPlan": MessageLookupByLibrary.simpleMessage("プラン"),
    "ticketProvider": MessageLookupByLibrary.simpleMessage("プロバイダー"),
    "ticketUpdated": MessageLookupByLibrary.simpleMessage("更新"),
    "tight": MessageLookupByLibrary.simpleMessage("コンパクト"),
    "tilePortal": MessageLookupByLibrary.simpleMessage("ポータル"),
    "time": MessageLookupByLibrary.simpleMessage("時刻"),
    "timeout": MessageLookupByLibrary.simpleMessage("タイムアウト"),
    "timeoutLabel": MessageLookupByLibrary.simpleMessage("タイムアウト"),
    "tintedStyle": MessageLookupByLibrary.simpleMessage("ティント"),
    "tip": MessageLookupByLibrary.simpleMessage("ヒント"),
    "toggle": MessageLookupByLibrary.simpleMessage("切り替え"),
    "tolerance": MessageLookupByLibrary.simpleMessage("許容値"),
    "tools": MessageLookupByLibrary.simpleMessage("設定"),
    "torch": MessageLookupByLibrary.simpleMessage("ライト"),
    "total": MessageLookupByLibrary.simpleMessage("合計"),
    "totalDownload": MessageLookupByLibrary.simpleMessage("ダウンロード量"),
    "totalTraffic": MessageLookupByLibrary.simpleMessage("合計トラフィック"),
    "totalUpload": MessageLookupByLibrary.simpleMessage("アップロード量"),
    "tproxyPort": MessageLookupByLibrary.simpleMessage("TProxyポート"),
    "traffic": MessageLookupByLibrary.simpleMessage("通信量"),
    "trafficLine": m109,
    "trafficPeak": m110,
    "trafficTotal": m111,
    "trafficUsage": MessageLookupByLibrary.simpleMessage("トラフィック統計"),
    "transport": MessageLookupByLibrary.simpleMessage("トランスポート"),
    "transportHeaders": m112,
    "tun": MessageLookupByLibrary.simpleMessage("TUN"),
    "tunAuthorizationFailed": MessageLookupByLibrary.simpleMessage(
      "TUN の権限を取得できなかったため、オフにしました。",
    ),
    "tunDesc": MessageLookupByLibrary.simpleMessage("TUN は管理者モードでのみ有効です。"),
    "tunOverrideDesc": MessageLookupByLibrary.simpleMessage(
      "ここで追加した項目は、すべてのプロファイルの TUN 設定を上書きします。追加していない項目はプロファイル自身の設定のままです。カスタムプロファイル自身が追加した項目が優先されます。",
    ),
    "tunStartFailed": MessageLookupByLibrary.simpleMessage(
      "TUN を起動できなかったため、オフにしました。",
    ),
    "turnOff": MessageLookupByLibrary.simpleMessage("オフにする"),
    "turnOn": MessageLookupByLibrary.simpleMessage("オンにする"),
    "tutorialAccessHint": MessageLookupByLibrary.simpleMessage(
      "Add exceptions if needed: Chinese and Russian services are offered below via Smart selection, or pick apps in the list.\nDeny — the selected apps do NOT go through the VPN.\nAllow — the VPN is ONLY for the selected apps.",
    ),
    "tutorialBody1": MessageLookupByLibrary.simpleMessage(
      "Portal アプリでは、【2つ】の世界の【最良】の部分を活用できます。\n\nシンプルモード (X-Ray) - より新しいブロック回避手法に対応しています。\nポータルネットワーク (Mihomo/Prizrak) - アプリごとに異なる国を経由するトンネルを使い、通信を分割できます。これは「動的スプリットトンネリング」と呼ばれます。\n\nportal サブスクリプションは両方のモードに対応しています。他のサブスクリプションは片方のみに対応している場合があります。",
    ),
    "tutorialBody10": MessageLookupByLibrary.simpleMessage(
      "稲妻ボタンを長押しすると、サーバーへの遅延の測定方法を設定するオプションが開きます。\n\nトンネル経由では動作しないアプリがあります。アプリ一覧を開くと、例外の追加、スマート選択による中国やロシアのサービスの指定、アプリの手動選択ができます。下部の「許可」を選ぶと、選択したアプリだけが VPN を経由します。",
    ),
    "tutorialBody1Active": MessageLookupByLibrary.simpleMessage(
      "ポータルネットワークはすでに有効です。確認してフィルターを見てみましょう。",
    ),
    "tutorialBody1Chips": MessageLookupByLibrary.simpleMessage(
      "これはアプリごとにトラフィックを分けるフィルターです。フィルターごとに別のサーバーを割り当てられます。タイルを左右にスワイプしてください。",
    ),
    "tutorialBody2": MessageLookupByLibrary.simpleMessage(
      "地球のアイコンを長押ししてください。「プロキシ」のカードが折りたたまれ、スイッチが表示されます。左のハンドルをドラッグすると順序を変えられます。チュートリアルの終了後は、目のアイコンでこのモードを切り替えられます。",
    ),
    "tutorialBody2Off": MessageLookupByLibrary.simpleMessage(
      "最後のフィルターを非表示にしてみましょう。タイルとそのプロキシ一覧が消えますが、通信経路は変わりません。",
    ),
    "tutorialBody3": MessageLookupByLibrary.simpleMessage(
      "このタイルはタップでフィルターをオンにし、長押しでオフにできます。パソコンでもスマートフォンと同じ操作です。タイルをタップしてオンにし、長押ししてオフにしてください。TVでは長押しせず、選択キーで切り替えられます。テレビにもこのアプリを入れる場合に便利です。\n\nたとえば Telegram・YouTube・Instagram だけをトンネルに通せます。",
    ),
    "tutorialBody4": MessageLookupByLibrary.simpleMessage(
      "タイルをダブルタップすると見た目が切り替わります。",
    ),
    "tutorialBody5": MessageLookupByLibrary.simpleMessage(
      "今度は地球のアイコンをタップして「プロキシ」を開き、電源ボタンで最初のフィルターをオンにしてください。",
    ),
    "tutorialBody6": MessageLookupByLibrary.simpleMessage(
      "ポータルをタップすると接続が始まります。\n\nアプリが付近のデバイスの検索許可を求めた場合、選択した Wi-Fi に接続したときに接続を自動で一時停止するために必要です。\n\nPortal は対応ルーターでも使えます。プロジェクトへのリンクは「アプリについて」にあります。",
    ),
    "tutorialBody6Desktop": MessageLookupByLibrary.simpleMessage(
      "ポータルをクリックすると接続が始まります。\n\nPortal は対応ルーターでも使えます。プロジェクトへのリンクは「アプリについて」にあります。",
    ),
    "tutorialBody7": MessageLookupByLibrary.simpleMessage(
      "稲妻を押すと、このモードの全サーバーへの遅延を測ります。ダッシュがスピナーに変わり、やがて数字になります。",
    ),
    "tutorialBody7Hold": MessageLookupByLibrary.simpleMessage(
      "次に稲妻ボタンを長押ししてください。サーバーへの遅延の測定方法を設定するオプションが開きます。確認したらウィンドウを閉じて続けてください。",
    ),
    "tutorialBody8": MessageLookupByLibrary.simpleMessage(
      "サーバーの数字はトンネルを通した実際の遅延です。その行を長押しすると、そのサーバーだけを測ります。",
    ),
    "tutorialBody9": MessageLookupByLibrary.simpleMessage(
      "どの画面からでもタイルでポータルを起動できます。シェードを開き、鉛筆をタップし、利用可能なタイルまで下にスクロールしてから「П」を上へドラッグしてください。",
    ),
    "tutorialChipOff": MessageLookupByLibrary.simpleMessage(
      "フィルターはオフです。タイルをタップしてオンにしてください。",
    ),
    "tutorialChipOn": MessageLookupByLibrary.simpleMessage(
      "The filter is on. Hold it to switch it off.",
    ),
    "tutorialNext": MessageLookupByLibrary.simpleMessage("次へ"),
    "tutorialOk": MessageLookupByLibrary.simpleMessage("OK"),
    "tutorialServerListHint": MessageLookupByLibrary.simpleMessage(
      "電源ボタンで最初のフィルターをオンにしてください。最初のタップ後に「OK」が表示され、フィルターをオンにしたままポータルに戻れます。\n\nHere are all the routing rules of your subscription at once. Enter the tiles and choose servers.\n🔌 — manages a filter: whether to tunnel through a country or not.\n§ OFF is done through Direct — straight through, past the tunnel.\n⚡️ — checks the latency; the lower, the better.\n§ Under blocking, bandwidth depends more on your provider. A server can be close while the channel to it is throttled.",
    ),
    "tutorialSkip": MessageLookupByLibrary.simpleMessage("スキップ"),
    "tutorialStart": MessageLookupByLibrary.simpleMessage("チュートリアル"),
    "tutorialStepOf": m113,
    "tutorialTitle1": MessageLookupByLibrary.simpleMessage("ポータルネットワーク"),
    "tutorialTitle10": MessageLookupByLibrary.simpleMessage("例外の追加"),
    "tutorialTitle2": MessageLookupByLibrary.simpleMessage("フィルターの表示設定"),
    "tutorialTitle3": MessageLookupByLibrary.simpleMessage("タップしてフィルターをオンにする"),
    "tutorialTitle4": MessageLookupByLibrary.simpleMessage("タイルの表示"),
    "tutorialTitle5": MessageLookupByLibrary.simpleMessage("フィルターをまとめて設定"),
    "tutorialTitle6": MessageLookupByLibrary.simpleMessage("起動"),
    "tutorialTitle7": MessageLookupByLibrary.simpleMessage("遅延の計測"),
    "tutorialTitle8": MessageLookupByLibrary.simpleMessage("行に表示される数字"),
    "tutorialTitle9": MessageLookupByLibrary.simpleMessage("通知シェードのタイル"),
    "tutorialUnavailableSplitTunnel": MessageLookupByLibrary.simpleMessage(
      "Your subscription does not support split-tunneling mode, so this mode is unavailable to you and this tutorial is not needed.",
    ),
    "udpRelayMode": MessageLookupByLibrary.simpleMessage("UDP リレーモード"),
    "udpTimeout": MessageLookupByLibrary.simpleMessage("UDP タイムアウト"),
    "udpTimeoutDesc": MessageLookupByLibrary.simpleMessage(
      "UDP タイムアウトは秒単位で、gvisor・system・mixed スタックでのみ有効です。",
    ),
    "ultra": MessageLookupByLibrary.simpleMessage("最高"),
    "undo": MessageLookupByLibrary.simpleMessage("元に戻す"),
    "unfoldAllGroups": MessageLookupByLibrary.simpleMessage("すべてのグループを展開"),
    "unifiedDelay": MessageLookupByLibrary.simpleMessage("統一遅延"),
    "unknown": MessageLookupByLibrary.simpleMessage("不明"),
    "unknownNetworkError": MessageLookupByLibrary.simpleMessage("不明なネットワークエラー"),
    "unmaximize": MessageLookupByLibrary.simpleMessage("元に戻す"),
    "unnamed": MessageLookupByLibrary.simpleMessage("名称未設定"),
    "unpinWindow": MessageLookupByLibrary.simpleMessage("固定を解除"),
    "update": MessageLookupByLibrary.simpleMessage("更新"),
    "updateErrorBusy": MessageLookupByLibrary.simpleMessage(
      "接続の開始または停止が終わるまでお待ちください。",
    ),
    "updateErrorChecksum": MessageLookupByLibrary.simpleMessage(
      "ダウンロードがリリースのチェックサムと一致しないため削除しました。",
    ),
    "updateErrorIdentity": MessageLookupByLibrary.simpleMessage(
      "ダウンロードがこのアプリと同じ署名ではないため削除しました。",
    ),
    "updateErrorIncomplete": MessageLookupByLibrary.simpleMessage(
      "ダウンロードが途中で終了しました。",
    ),
    "updateErrorInstall": MessageLookupByLibrary.simpleMessage(
      "アップデートをインストールできませんでした。",
    ),
    "updateErrorNetwork": MessageLookupByLibrary.simpleMessage(
      "ダウンロードに失敗しました。接続を確認して再試行してください。",
    ),
    "updateErrorNoAsset": MessageLookupByLibrary.simpleMessage(
      "このリリースにはこのデバイス向けのビルドがありません。",
    ),
    "updateErrorNoChecksum": MessageLookupByLibrary.simpleMessage(
      "このリリースはチェックサムを公開していないため、ダウンロードを検証できません。",
    ),
    "updateErrorNotNewer": MessageLookupByLibrary.simpleMessage(
      "ダウンロードはこのアプリより新しくありません。",
    ),
    "updateErrorPermission": MessageLookupByLibrary.simpleMessage(
      "このソースからのアプリのインストールを許可してから、もう一度「インストール」をタップしてください。",
    ),
    "updateErrorSafeMode": MessageLookupByLibrary.simpleMessage(
      "セーフモードではアップデートをインストールしません。",
    ),
    "updateErrorTooLarge": MessageLookupByLibrary.simpleMessage(
      "ダウンロードがリリースの記載より大きいです。",
    ),
    "updateErrorUntrustedHost": MessageLookupByLibrary.simpleMessage(
      "ダウンロードが GitHub 以外のアドレスにリダイレクトされました。",
    ),
    "updateExiting": MessageLookupByLibrary.simpleMessage(
      "アップデートを完了するため終了しています…",
    ),
    "updateFailedOffline": m114,
    "updateHandedOff": MessageLookupByLibrary.simpleMessage(
      "開いたインストーラでアップデートを完了してください。",
    ),
    "updateHide": MessageLookupByLibrary.simpleMessage("非表示"),
    "updateInstall": MessageLookupByLibrary.simpleMessage("インストール"),
    "updateInstalling": MessageLookupByLibrary.simpleMessage("インストーラを起動しています…"),
    "updateOpenedImage": MessageLookupByLibrary.simpleMessage(
      "このコピーはその場で置き換えられません。開いたディスクイメージからアプリを「アプリケーション」にドラッグしてください。",
    ),
    "updatePackageManager": MessageLookupByLibrary.simpleMessage(
      "このコピーはパッケージマネージャで管理されています。そちらで更新してください。",
    ),
    "updateReady": MessageLookupByLibrary.simpleMessage("ダウンロードと検証が完了しました。"),
    "updateUnsupported": MessageLookupByLibrary.simpleMessage(
      "このコピーは自動で更新できません。GitHub から新しいバージョンを入手してください。",
    ),
    "updateVerifying": MessageLookupByLibrary.simpleMessage("ダウンロードを確認しています…"),
    "updateViewOnGitHub": MessageLookupByLibrary.simpleMessage("GitHub で表示"),
    "upload": MessageLookupByLibrary.simpleMessage("アップロード"),
    "uploadBandwidth": MessageLookupByLibrary.simpleMessage("アップロード帯域幅"),
    "url": MessageLookupByLibrary.simpleMessage("URL"),
    "urlTip": m115,
    "useHosts": MessageLookupByLibrary.simpleMessage("Hostsを使用"),
    "useSystemHosts": MessageLookupByLibrary.simpleMessage("システムのHostsを使用"),
    "usedTraffic": MessageLookupByLibrary.simpleMessage("使用済みトラフィック"),
    "username": MessageLookupByLibrary.simpleMessage("ユーザー名"),
    "value": MessageLookupByLibrary.simpleMessage("値"),
    "vibration": MessageLookupByLibrary.simpleMessage("バイブレーション"),
    "vibrationDesc": MessageLookupByLibrary.simpleMessage(
      "タップの触覚フィードバック、長押し切り替えと起動時の振動。",
    ),
    "view": MessageLookupByLibrary.simpleMessage("表示"),
    "virtualIpv4": MessageLookupByLibrary.simpleMessage("仮想 IPv4"),
    "vividStyle": MessageLookupByLibrary.simpleMessage("ビビッド"),
    "vpnBlockedByAnotherApp": MessageLookupByLibrary.simpleMessage(
      "別のアプリが VPN をブロックしています",
    ),
    "vpnBlockedByAnotherAppTip": MessageLookupByLibrary.simpleMessage(
      "別の VPN アプリで「常時接続 VPN」がオンになっています。VPN 設定でそのアプリの設定をオフにしてから、もう一度開始してください。",
    ),
    "vpnConfigChangeDetected": MessageLookupByLibrary.simpleMessage(
      "VPN関連の設定変更を検出しました",
    ),
    "vpnEnableDesc": MessageLookupByLibrary.simpleMessage(
      "VPN は VpnService でシステムの全トラフィックを自動的にルーティングします。",
    ),
    "vpnPermissionNotGranted": m116,
    "vpnRestrictedByAdministrator": MessageLookupByLibrary.simpleMessage(
      "このデバイスでは管理者によって VPN が制限されています",
    ),
    "webDAVConfiguration": MessageLookupByLibrary.simpleMessage("WebDAV設定"),
    "website": MessageLookupByLibrary.simpleMessage("ウェブサイト"),
    "whitelistMode": MessageLookupByLibrary.simpleMessage("ホワイトリストモード"),
    "writeToSystem": MessageLookupByLibrary.simpleMessage("システムに書き込む"),
    "writeToSystemDesc": MessageLookupByLibrary.simpleMessage(
      "システムに書き込むを有効にするとシステムクロックも設定します。Android では無視されます。",
    ),
    "yearsAgo": m117,
    "yearsAgoShort": m118,
    "yes": MessageLookupByLibrary.simpleMessage("はい"),
    "zhCN": MessageLookupByLibrary.simpleMessage("簡体字中国語"),
  };
}
