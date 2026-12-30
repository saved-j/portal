// DO NOT EDIT. This is code generated via package:intl/generate_localized.dart
// This is a library that provides messages for a ru locale. All the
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
  String get localeName => 'ru';

  static String m0(count) => "Выбрано: ${count}";

  static String m1(name) => "«${name}» добавлен в локальные прокси";

  static String m2(name) => "«${name}» уже есть в локальных прокси";

  static String m3(count, skipped) =>
      "Будет добавлено: ${count}, пропущено (уже есть): ${skipped}";

  static String m4(detail) => "Не удалось очистить данные: ${detail}";

  static String m5(code) =>
      "Windows отказалась запускать FlClashCore.exe (ошибка ${code}). Политики контроля приложений, такие как Smart App Control или AppLocker, блокируют неподписанные программы; разрешите Portal в этой политике или отключите её и повторите попытку.";

  static String m6(name) =>
      "Приложение два раза подряд не смогло завершить запуск. Чтобы разорвать цикл, профиль ${name} снят с выбора, а автоматическая настройка пропущена. Вы можете выбрать его снова в любой момент.";

  static String m7(count, label) =>
      "${Intl.plural(count, one: 'Отброшено ${label} правило SUB-RULE: пользовательские профили не поддерживают подправила', few: 'Отброшено ${label} правила SUB-RULE: пользовательские профили не поддерживают подправила', many: 'Отброшено ${label} правил SUB-RULE: пользовательские профили не поддерживают подправила', other: 'Отброшено ${label} правила SUB-RULE: пользовательские профили не поддерживают подправила')}";

  static String m8(message) =>
      "Ядро не может разобрать этот прокси: ${message}";

  static String m9(proxy, target) =>
      "${proxy} подключается через ${target}, а ${target} снова ведёт к ${proxy}, поэтому подключение зацикливается";

  static String m10(name) =>
      "Имя ${name} уже занято другим прокси или группой прокси";

  static String m11(path) =>
      "Группы прокси ссылаются друг на друга по кругу: ${path}";

  static String m12(name) =>
      "Резервом для пустой группы может быть только прокси, а ${name} не существует или является группой прокси";

  static String m13(name, message) =>
      "${name}: недопустимое регулярное выражение: ${message}";

  static String m14(name) => "Прокси для подключения ${name} не существует";

  static String m15(names) => "Эти провайдеры прокси не существуют: ${names}";

  static String m16(names) => "Эти прокси или политики не существуют: ${names}";

  static String m17(name) =>
      "${name} — встроенное имя политики, его нельзя использовать";

  static String m18(count) =>
      "Проблем: ${count}, применение профиля может завершиться ошибкой";

  static String m19(count) =>
      "${Intl.plural(count, one: '${count} день назад', few: '${count} дня назад', many: '${count} дней назад', other: '${count} дня назад')}";

  static String m20(count) => "${count} дн. назад";

  static String m21(label) => "Удалить выбранные элементы (${label})?";

  static String m22(label) => "Удалить «${label}»?";

  static String m23(label) => "Сведения: ${label}";

  static String m24(name) =>
      "Подключение через ${name} ведёт обратно к прокси, который его использует, поэтому соединение остановлено";

  static String m25(label) => "Поле «${label}» не может быть пустым";

  static String m26(reason) => "Не удалось скачать подписку: ${reason}";

  static String m27(label) => "«${label}» уже существует";

  static String m28(value) => "Истекает: ${value}";

  static String m29(value) => "до ${value}";

  static String m30(address) =>
      "Внешний контроллер позволяет управлять ядром по адресу ${address}.";

  static String m31(count) => "Ошибок: ${count}";

  static String m32(label, message) => "${label}: ${message}";

  static String m33(name) => "${name}: уже последняя версия";

  static String m34(name) => "${name}: обновлено";

  static String m35(count) =>
      "${Intl.plural(count, one: '${count} группа', few: '${count} группы', many: '${count} групп', other: '${count} группы')}";

  static String m36(count) => "Тайм-аут: ${count}";

  static String m37(action) =>
      "Уже используется для «${action}». При сохранении будет перенесено сюда.";

  static String m38(modifiers) =>
      "Добавьте хотя бы одну из клавиш: ${modifiers}";

  static String m39(count) =>
      "${Intl.plural(count, one: '${count} час назад', few: '${count} часа назад', many: '${count} часов назад', other: '${count} часа назад')}";

  static String m40(count) => "${count} ч назад";

  static String m41(target) => "${target} — недопустимая политика";

  static String m42(proxyName) => "${proxyName} — недопустимый прокси";

  static String m43(providerName) =>
      "${providerName} — недопустимый провайдер прокси";

  static String m44(ruleSet) => "${ruleSet} — недопустимый набор правил";

  static String m45(subRule) => "${subRule} — недопустимый SUB_RULE";

  static String m46(count) =>
      "${Intl.plural(count, one: '${count} элемент', few: '${count} элемента', many: '${count} элементов', other: '${count} элемента')}";

  static String m47(line, message) => "Строка ${line}: ${message}";

  static String m48(appName) =>
      "1. Откройте Системные настройки → Конфиденциальность и безопасность\n2. Выберите «Службы геолокации»\n3. Найдите в списке ${appName} и включите его\n\nПосле этого вернитесь в приложение.";

  static String m49(label, max) => "«${label}» — не более ${max} символов";

  static String m50(size) => "Освобождено ${size}";

  static String m51(count) =>
      "${Intl.plural(count, one: '${count} минуту назад', few: '${count} минуты назад', many: '${count} минут назад', other: '${count} минуты назад')}";

  static String m52(count) => "${count} мин назад";

  static String m53(count) =>
      "${Intl.plural(count, one: '${count} месяц назад', few: '${count} месяца назад', many: '${count} месяцев назад', other: '${count} месяца назад')}";

  static String m54(count) => "${count} мес. назад";

  static String m55(code) =>
      "Сервер запретил доступ (HTTP ${code}). Возможно, ссылка устарела или учётные данные неверны";

  static String m56(code) => "Сервер отклонил запрос (HTTP ${code})";

  static String m57(code) =>
      "По этому адресу ничего не найдено (HTTP ${code}). Проверьте правильность URL";

  static String m58(detail) => "Сетевой запрос не выполнен: ${detail}";

  static String m59(code) =>
      "На сервере произошла ошибка (HTTP ${code}). Повторите попытку позже";

  static String m60(label) => "${label}: пока пусто";

  static String m61(label, min, max) =>
      "Значение «${label}» должно быть от ${min} до ${max}";

  static String m62(label) => "Значение «${label}» должно быть числом";

  static String m63(host) =>
      "Отправить на ${host}? Отметьте подписки галочками или введите ссылку, чтобы отправить только её. Используйте доверенную локальную сеть: передача не зашифрована.";

  static String m64(label) =>
      "Значение «${label}» должно быть от 1024 до 49151";

  static String m65(port) => "Порт ${port}";

  static String m66(count) => "ещё ${count}";

  static String m67(reason) => "Этот режим недоступен: ${reason}";

  static String m68(reason) => "Оба режима недоступны: ${reason}";

  static String m69(reason) => "Не удалось открыть портал: ${reason}";

  static String m70(count) => "Неудачных попыток подряд: ${count}";

  static String m71(reason) => "Не удалось переключить портал: ${reason}";

  static String m72(name) => "Подписка «${name}» добавлена";

  static String m73(days) =>
      "${Intl.plural(days, one: '${days} день', few: '${days} дня', many: '${days} дней', other: '${days} дня')}";

  static String m74(hours) =>
      "${Intl.plural(hours, one: '${hours} час', few: '${hours} часа', many: '${hours} часов', other: '${hours} часа')}";

  static String m75(total) => "осталось из ${total}";

  static String m76(minutes) =>
      "${Intl.plural(minutes, one: '${minutes} минута', few: '${minutes} минуты', many: '${minutes} минут', other: '${minutes} минуты')}";

  static String m77(date) => "до ${date}";

  static String m78(label, profiles) =>
      "«${label}» ещё используется профилями: ${profiles}. После удаления они будут работать неправильно. Удалить?";

  static String m79(count, label) =>
      "${Intl.plural(count, other: '${label} прокси')}";

  static String m80(name, count) => "${name} и другие (${count} прокси)";

  static String m81(removed) =>
      "Будут удалены прокси: ${removed}. Строка с изменённым именем считается новым прокси, а пользовательские профили, ссылающиеся на удалённые, пометят их как отсутствующие. Применить?";

  static String m82(removed, added) =>
      "Будут удалены прокси: ${removed}. Будут добавлены: ${added}. Строка с изменённым именем считается новым прокси, а пользовательские профили, ссылающиеся на удалённые, пометят их как отсутствующие. Применить?";

  static String m83(name) =>
      "${name} выбрана целью MATCH. Сначала выберите другую цель, потом выключайте или удаляйте";

  static String m84(name) =>
      "${name} выбрана целью добавленных правил. Сначала смените им цель, потом выключайте или удаляйте";

  static String m85(name) => "${name} нет в профиле";

  static String m86(name) => "Имя ${name} уже занято в профиле";

  static String m87(name) =>
      "${name} берёт узлы из провайдера, такие звенья пока не поддерживаются";

  static String m88(name) =>
      "В ${name} есть узлы, которые не подключаются через другое звено, например direct";

  static String m89(name) =>
      "Фильтр группы ${name} использует синтаксис, который приложение пока не читает";

  static String m90(label) =>
      "На «${label}» ещё ссылаются правила, группы прокси, прокси для подключения, DNS или NTP этого профиля, после удаления эти ссылки перестанут работать. Удалить?";

  static String m91(count, label) =>
      "${Intl.plural(count, one: '${label} группа прокси', few: '${label} группы прокси', many: '${label} групп прокси', other: '${label} группы прокси')}";

  static String m92(count, label) =>
      "${Intl.plural(count, one: '${label} правило', few: '${label} правила', many: '${label} правил', other: '${label} правила')}";

  static String m93(appName) => "${appName} (Безопасный режим)";

  static String m94(count) =>
      "${Intl.plural(count, one: '${count} секунда', few: '${count} секунды', many: '${count} секунд', other: '${count} секунды')}";

  static String m95(count) => "Действуют: ${count}";

  static String m96(count) =>
      "${Intl.plural(count, one: '${count} проблема', few: '${count} проблемы', many: '${count} проблем', other: '${count} проблемы')}";

  static String m97(count) =>
      "${Intl.plural(count, one: '${count} настройка', few: '${count} настройки', many: '${count} настроек', other: '${count} настройки')}";

  static String m98(link) => "Не удалось прочитать прокси из ${link}";

  static String m99(adapter) =>
      "На интерфейсе «${adapter}» включён общий доступ (шаринг). Как запустить туннель?";

  static String m100(label) => "«${label}» — только одно значение";

  static String m101(value) => "Сортировка: ${value}";

  static String m102(value) => "${value} КБ/с";

  static String m103(days) =>
      "Ваша подписка истекает через ${Intl.plural(days, one: '${days} день', few: '${days} дня', many: '${days} дней', other: '${days} дня')}";

  static String m104(hours) =>
      "Ваша подписка истекает через ${Intl.plural(hours, one: '${hours} час', few: '${hours} часа', many: '${hours} часов', other: '${hours} часа')}";

  static String m105(minutes) =>
      "Ваша подписка истекает через ${Intl.plural(minutes, one: '${minutes} минуту', few: '${minutes} минуты', many: '${minutes} минут', other: '${minutes} минуты')}";

  static String m106(count) => "Серверов в сохранённом файле: ${count}";

  static String m107(format) => "У подписки нет профиля ${format}.";

  static String m108(count) => "${count} нод";

  static String m109(value) => "Трафик: ${value}";

  static String m110(value) => "Пик ${value}";

  static String m111(value) => "Всего ${value}";

  static String m112(transport) => "Заголовки ${transport}";

  static String m113(index, total) => "${index} из ${total}";

  static String m114(time) =>
      "Обновление не удалось. Подписка продолжит работать в автономном режиме, следующая попытка в ${time}.";

  static String m115(label) => "Значение «${label}» должно быть URL";

  static String m116(appName) =>
      "Вы не дали ${appName} разрешение на подключение VPN";

  static String m117(count) =>
      "${Intl.plural(count, one: '${count} год назад', few: '${count} года назад', many: '${count} лет назад', other: '${count} года назад')}";

  static String m118(count) =>
      "${Intl.plural(count, one: '${count} г. назад', few: '${count} г. назад', many: '${count} лет назад', other: '${count} г. назад')}";

  final messages = _notInlinedMessages(_notInlinedMessages);
  static Map<String, Function> _notInlinedMessages(_) => <String, Function>{
    "about": MessageLookupByLibrary.simpleMessage("О программе"),
    "aboutBuiltOn": MessageLookupByLibrary.simpleMessage("На чём построено"),
    "aboutChat": MessageLookupByLibrary.simpleMessage("💬 Чат"),
    "aboutContributors": MessageLookupByLibrary.simpleMessage("Контрибуторы"),
    "aboutCores": MessageLookupByLibrary.simpleMessage("Ядра"),
    "aboutPortal": MessageLookupByLibrary.simpleMessage("Портал"),
    "aboutPortalNetworkCore": MessageLookupByLibrary.simpleMessage(
      "ядро сети порталов",
    ),
    "aboutSite": MessageLookupByLibrary.simpleMessage("🌐 Сайт"),
    "aboutSubscribe": MessageLookupByLibrary.simpleMessage(
      "💳 Оформить подписку",
    ),
    "aboutTelegramSupport": MessageLookupByLibrary.simpleMessage(
      "📱 Поддержка в Telegram",
    ),
    "aboutVkSupport": MessageLookupByLibrary.simpleMessage("📱 Поддержка в VK"),
    "accessControl": MessageLookupByLibrary.simpleMessage("Контроль доступа"),
    "accessControlAllow": MessageLookupByLibrary.simpleMessage("Разрешить"),
    "accessControlAllowDesc": MessageLookupByLibrary.simpleMessage(
      "Через VPN проходят только выбранные приложения",
    ),
    "accessControlDeny": MessageLookupByLibrary.simpleMessage("Запретить"),
    "accessControlDesc": MessageLookupByLibrary.simpleMessage(
      "Контроль доступа определяет, какие приложения идут через портал.",
    ),
    "accessControlDisabledDesc": MessageLookupByLibrary.simpleMessage(
      "Контроль доступа приложений отключён",
    ),
    "accessControlNetworkOnly": MessageLookupByLibrary.simpleMessage(
      "Контроль приложений действует в режиме «Сеть порталов». Простой портал работает через системный прокси и не умеет разделять трафик по приложениям.",
    ),
    "accessControlNotAllowDesc": MessageLookupByLibrary.simpleMessage(
      "Выбранные приложения исключаются из VPN",
    ),
    "accessControlProxyOnly": MessageLookupByLibrary.simpleMessage(
      "Без TUN списки действуют только для соединений через системный прокси.",
    ),
    "accessControlSelectedCount": m0,
    "accessControlSettings": MessageLookupByLibrary.simpleMessage(
      "Настройки контроля доступа",
    ),
    "accessPresetOfferMessage": MessageLookupByLibrary.simpleMessage(
      "Добавить российские приложения в исключения? Банки, госуслуги и маркетплейсы часто не работают через VPN — они будут ходить в обход туннеля.",
    ),
    "account": MessageLookupByLibrary.simpleMessage("Аккаунт"),
    "action": MessageLookupByLibrary.simpleMessage("Действие"),
    "actionDelayTest": MessageLookupByLibrary.simpleMessage(
      "Проверить все задержки",
    ),
    "actionDirectMode": MessageLookupByLibrary.simpleMessage("Прямой режим"),
    "actionGlobalMode": MessageLookupByLibrary.simpleMessage(
      "Глобальный режим",
    ),
    "actionMode": MessageLookupByLibrary.simpleMessage("Переключить режим"),
    "actionProxy": MessageLookupByLibrary.simpleMessage("Системный прокси"),
    "actionRuleMode": MessageLookupByLibrary.simpleMessage("Режим правил"),
    "actionStart": MessageLookupByLibrary.simpleMessage("Старт/Стоп"),
    "actionTun": MessageLookupByLibrary.simpleMessage("TUN"),
    "actionUpdateProfiles": MessageLookupByLibrary.simpleMessage(
      "Обновить профили",
    ),
    "actionView": MessageLookupByLibrary.simpleMessage("Показать/Скрыть"),
    "add": MessageLookupByLibrary.simpleMessage("Добавить"),
    "addCustomProxy": MessageLookupByLibrary.simpleMessage("Добавить прокси"),
    "addFilters": MessageLookupByLibrary.simpleMessage("Добавить фильтры"),
    "addNodes": MessageLookupByLibrary.simpleMessage("Добавить узлы"),
    "addOverrideEntry": MessageLookupByLibrary.simpleMessage(
      "Добавить параметр",
    ),
    "addProfile": MessageLookupByLibrary.simpleMessage("Добавить профиль"),
    "addProfileFromClipboard": MessageLookupByLibrary.simpleMessage(
      "Добавить профиль из буфера",
    ),
    "addProxyChain": MessageLookupByLibrary.simpleMessage("Добавить цепочку"),
    "addProxyChainHop": MessageLookupByLibrary.simpleMessage("Добавить звено"),
    "addProxyGroup": MessageLookupByLibrary.simpleMessage(
      "Добавить группу прокси",
    ),
    "addRule": MessageLookupByLibrary.simpleMessage("Добавить правило"),
    "addSettingEntry": MessageLookupByLibrary.simpleMessage(
      "Добавить параметр",
    ),
    "addSsid": MessageLookupByLibrary.simpleMessage("Добавить SSID"),
    "addToLocalProxies": MessageLookupByLibrary.simpleMessage(
      "Добавить в локальные прокси",
    ),
    "addedRules": MessageLookupByLibrary.simpleMessage("Добавленные правила"),
    "addedToLocalProxies": m1,
    "additionalParameters": MessageLookupByLibrary.simpleMessage(
      "Дополнительные параметры",
    ),
    "additionalPrefix": MessageLookupByLibrary.simpleMessage("Префикс имени"),
    "additionalSuffix": MessageLookupByLibrary.simpleMessage("Суффикс имени"),
    "address": MessageLookupByLibrary.simpleMessage("Адрес"),
    "addressHelp": MessageLookupByLibrary.simpleMessage("Адрес сервера WebDAV"),
    "addressTip": MessageLookupByLibrary.simpleMessage(
      "Введите корректный адрес WebDAV",
    ),
    "advancedConfig": MessageLookupByLibrary.simpleMessage(
      "Расширенная конфигурация",
    ),
    "advancedConfigDesc": MessageLookupByLibrary.simpleMessage(
      "Расширенная конфигурация включает сеть, DNS, добавленные правила и скрипты.",
    ),
    "ageEncryptedProfile": MessageLookupByLibrary.simpleMessage(
      "Зашифрованный профиль",
    ),
    "ageSecretKey": MessageLookupByLibrary.simpleMessage("Секретный ключ age"),
    "ageSecretKeyRequiredTip": MessageLookupByLibrary.simpleMessage(
      "Подписка зашифрована с помощью age, для расшифровки нужен секретный ключ age",
    ),
    "agentAccess": MessageLookupByLibrary.simpleMessage("Доступ агента"),
    "agentActive": MessageLookupByLibrary.simpleMessage(
      "Пока Портал запущен, доступ остаётся включённым, даже если закрыть это окно. Когда закончите, отключите доступ здесь.",
    ),
    "agentAll": MessageLookupByLibrary.simpleMessage("Всё"),
    "agentAllowed": MessageLookupByLibrary.simpleMessage(
      "Что разрешено агенту",
    ),
    "agentAndroidPairHint": MessageLookupByLibrary.simpleMessage(
      "Подключите телефон по USB к доверенному компьютеру. Запустите агента с инструментами Портала на компьютере, а доступ подтвердите на телефоне.",
    ),
    "agentAndroidPrompt": MessageLookupByLibrary.simpleMessage(
      "Я подключаю телефон Android по USB. Сначала помоги выполнить на доверенном компьютере команду:",
    ),
    "agentBasicOnly": MessageLookupByLibrary.simpleMessage(
      "Агент запросил только просмотр",
    ),
    "agentChanges": MessageLookupByLibrary.simpleMessage(
      "Перед каждым изменением VPN Портал запросит подтверждение.",
    ),
    "agentConsent": MessageLookupByLibrary.simpleMessage(
      "Сверьте этот код с кодом в терминале. Если они совпадают, выберите, что разрешить агенту.",
    ),
    "agentCopyLine": MessageLookupByLibrary.simpleMessage(
      "Скопировать строку подключения",
    ),
    "agentCopyPin": MessageLookupByLibrary.simpleMessage("Скопировать PIN"),
    "agentCopyScopes": MessageLookupByLibrary.simpleMessage(
      "Скопировать список разрешений",
    ),
    "agentDecline": MessageLookupByLibrary.simpleMessage(
      "Отклонить и отключить доступ",
    ),
    "agentDiagnostics": MessageLookupByLibrary.simpleMessage(
      "Искать причины сбоев связи",
    ),
    "agentEnable": MessageLookupByLibrary.simpleMessage("Включить доступ"),
    "agentGrant": MessageLookupByLibrary.simpleMessage("Разрешить выбранное"),
    "agentGranted": MessageLookupByLibrary.simpleMessage("Доступ разрешён"),
    "agentImpact": MessageLookupByLibrary.simpleMessage(
      "Смена маршрута или отключение VPN может прервать связь или раскрыть трафик. Разрешить один раз?",
    ),
    "agentIntro": MessageLookupByLibrary.simpleMessage(
      "Ваш ИИ-ассистент поможет выяснить, почему не работает VPN, и подскажет, что делать. Вы сами решаете, что ему разрешить.",
    ),
    "agentLocal": MessageLookupByLibrary.simpleMessage(
      "Нужен агент на этом компьютере с инструментами Портала и доступом к терминалу. Обычный чат в браузере не подойдёт.",
    ),
    "agentLogs": MessageLookupByLibrary.simpleMessage("Читать журнал событий"),
    "agentMode": MessageLookupByLibrary.simpleMessage("Менять режим VPN"),
    "agentObserve": MessageLookupByLibrary.simpleMessage(
      "Видеть состояние VPN, порталы и объём трафика (обязательно)",
    ),
    "agentPairHint": MessageLookupByLibrary.simpleMessage(
      "Скопируйте инструкцию и вставьте её в чат со своим агентом. Затем вернитесь сюда и выберите разрешения.",
    ),
    "agentPermissions": MessageLookupByLibrary.simpleMessage(
      "Выберите разрешения",
    ),
    "agentPinHint": MessageLookupByLibrary.simpleMessage(
      "Введите PIN только в терминале, не в чате. В скопированной инструкции его нет.",
    ),
    "agentProbe": MessageLookupByLibrary.simpleMessage(
      "Проверять время отклика порталов",
    ),
    "agentProfiles": MessageLookupByLibrary.simpleMessage(
      "Видеть сведения о подписках",
    ),
    "agentPrompt": MessageLookupByLibrary.simpleMessage(
      "Помоги проверить VPN в Портале, не меняя настроек. Вызови portal_pair без аргументов через portalctl mcp или помоги его настроить. Проведи меня по шагам раздела «Подключение в терминале» в Портале. Строка подключения ниже. PIN я введу сам в терминале, не в чате. Перед проверкой дождись моего подтверждения.",
    ),
    "agentRefresh": MessageLookupByLibrary.simpleMessage(
      "PIN и инструкция действуют до",
    ),
    "agentRoute": MessageLookupByLibrary.simpleMessage("Менять портал"),
    "agentShare": MessageLookupByLibrary.simpleMessage(
      "Скопировать инструкцию",
    ),
    "agentStartVpn": MessageLookupByLibrary.simpleMessage("Включать VPN"),
    "agentStarting": MessageLookupByLibrary.simpleMessage(
      "Подготовка к подключению…",
    ),
    "agentStop": MessageLookupByLibrary.simpleMessage("Отключить доступ"),
    "agentStopVpn": MessageLookupByLibrary.simpleMessage("Выключать VPN"),
    "agentStopped": MessageLookupByLibrary.simpleMessage(
      "Не удалось включить доступ. Закройте другие копии Портала и повторите попытку.",
    ),
    "agentSummary": MessageLookupByLibrary.simpleMessage(
      "Помощь ИИ-ассистента с VPN",
    ),
    "agentTerminal": MessageLookupByLibrary.simpleMessage(
      "Подключение в терминале",
    ),
    "agentTerminalHint": MessageLookupByLibrary.simpleMessage(
      "Вставьте строку подключения по запросу portalctl. На шаге «Optional scopes» нажмите Enter для базового доступа или вставьте список, чтобы выбрать разрешения в Портале. Затем введите PIN.",
    ),
    "agentWaiting": MessageLookupByLibrary.simpleMessage(
      "Ждём подключения агента",
    ),
    "agree": MessageLookupByLibrary.simpleMessage("Я согласен"),
    "allReferencedProxies": MessageLookupByLibrary.simpleMessage(
      "Все используемые прокси",
    ),
    "allReferencedProxyProviders": MessageLookupByLibrary.simpleMessage(
      "Все используемые провайдеры прокси",
    ),
    "allowBypass": MessageLookupByLibrary.simpleMessage(
      "Разрешить приложениям обходить VPN",
    ),
    "allowLan": MessageLookupByLibrary.simpleMessage("Разрешить LAN"),
    "allowedIps": MessageLookupByLibrary.simpleMessage("Разрешённые IP"),
    "alreadyInLocalProxies": m2,
    "announcement": MessageLookupByLibrary.simpleMessage("Объявление"),
    "answers": MessageLookupByLibrary.simpleMessage("Ответы"),
    "app": MessageLookupByLibrary.simpleMessage("Приложение"),
    "appAccessControl": MessageLookupByLibrary.simpleMessage(
      "Контроль доступа приложений",
    ),
    "appProxiesEmpty": MessageLookupByLibrary.simpleMessage(
      "Нет локальных прокси",
    ),
    "appendSystemDns": MessageLookupByLibrary.simpleMessage(
      "Добавлять системный DNS",
    ),
    "applied": MessageLookupByLibrary.simpleMessage("Применено"),
    "applyNow": MessageLookupByLibrary.simpleMessage("Применить сейчас"),
    "authentication": MessageLookupByLibrary.simpleMessage("Аутентификация"),
    "authenticationDesc": MessageLookupByLibrary.simpleMessage(
      "Аутентификация требует логин и пароль для локального порта прокси.",
    ),
    "authenticationSystemProxyDesc": MessageLookupByLibrary.simpleMessage(
      "Пока включена аутентификация, системный прокси не применяется.",
    ),
    "authorize": MessageLookupByLibrary.simpleMessage("Разрешить"),
    "authorized": MessageLookupByLibrary.simpleMessage("Разрешено"),
    "auto": MessageLookupByLibrary.simpleMessage("Авто"),
    "autoCheckUpdate": MessageLookupByLibrary.simpleMessage(
      "Автопроверка обновлений",
    ),
    "autoCloseConnections": MessageLookupByLibrary.simpleMessage(
      "Автозакрытие соединений",
    ),
    "autoCloseConnectionsDesc": MessageLookupByLibrary.simpleMessage(
      "Автозакрытие соединений обрывает открытые соединения при смене прокси.",
    ),
    "autoInclude": MessageLookupByLibrary.simpleMessage(
      "Автоматическое включение",
    ),
    "autoLaunch": MessageLookupByLibrary.simpleMessage("Автозапуск"),
    "autoPingAsInSubscription": MessageLookupByLibrary.simpleMessage(
      "Как в подписке",
    ),
    "autoPingDefault": MessageLookupByLibrary.simpleMessage("По умолчанию"),
    "autoPingExplainedBody": MessageLookupByLibrary.simpleMessage(
      "Прочтите это внимательно.\n\nВ отличие от других приложений, наше замеряет реальную задержку через тоннель, а не просто даёт вам красивые цифры.\n\nДело в том, что пинг (задержка) — это просто скорость отклика сервера, не отражающая ПРОПУСКНУЮ СПОСОБНОСТЬ. Сервер может откликаться быстро, но иметь неприлично узкий канал с низкой пропускной способностью: пинг красивый, а скорости нет.\n\nПоэтому не стоит брезговать серверами, у которых не самая красивая задержка, — пробуйте и их.",
    ),
    "autoPingExplainedTitle": MessageLookupByLibrary.simpleMessage(
      "Автозамер задержки включён",
    ),
    "autoPingHoldHint": MessageLookupByLibrary.simpleMessage(
      "Удерживайте палец на сервере, чтобы проверить пинг именно его, прямо сейчас.",
    ),
    "autoPingOff": MessageLookupByLibrary.simpleMessage("Выключен"),
    "autoPingPeriod": MessageLookupByLibrary.simpleMessage(
      "Интервал автопинга",
    ),
    "autoPingPeriodNote": MessageLookupByLibrary.simpleMessage(
      "Чем короче интервал, тем больше расход батареи: каждый сервер опрашивается в каждом периоде.",
    ),
    "autoPingThirtyAccept": MessageLookupByLibrary.simpleMessage("Я ПОНЯЛ"),
    "autoPingThirtyCancel": MessageLookupByLibrary.simpleMessage("НЕ НАДО"),
    "autoPingThirtyConfirm": MessageLookupByLibrary.simpleMessage(
      "Энергопотребление может сильно увеличиться, вы уверены что хотите тестировать все сервера каждые 30 секунд?",
    ),
    "autoRun": MessageLookupByLibrary.simpleMessage("Автовключение"),
    "autoRunDesc": MessageLookupByLibrary.simpleMessage(
      "Автовключение открывает портал при запуске приложения.",
    ),
    "autoSetSystemDns": MessageLookupByLibrary.simpleMessage(
      "Автонастройка системного DNS",
    ),
    "autoUpdate": MessageLookupByLibrary.simpleMessage("Автообновление"),
    "autoUpdateInterval": MessageLookupByLibrary.simpleMessage(
      "Интервал автообновления",
    ),
    "back": MessageLookupByLibrary.simpleMessage("Назад"),
    "backgroundBlur": MessageLookupByLibrary.simpleMessage("Размытие фона"),
    "backup": MessageLookupByLibrary.simpleMessage("Резервное копирование"),
    "backupAndRestore": MessageLookupByLibrary.simpleMessage(
      "Резервное копирование и восстановление",
    ),
    "backupFromNewerVersion": MessageLookupByLibrary.simpleMessage(
      "Резервная копия создана более новой версией приложения. Обновите приложение перед восстановлением",
    ),
    "backupSuccess": MessageLookupByLibrary.simpleMessage(
      "Резервная копия создана",
    ),
    "basicInfo": MessageLookupByLibrary.simpleMessage("Основная информация"),
    "basicStrategy": MessageLookupByLibrary.simpleMessage("Базовые политики"),
    "batchAdd": MessageLookupByLibrary.simpleMessage("Массовое добавление"),
    "batchImport": MessageLookupByLibrary.simpleMessage("Массовый импорт"),
    "batchLinkInputTip": MessageLookupByLibrary.simpleMessage(
      "По одной ссылке на строку",
    ),
    "batchListInputTip": MessageLookupByLibrary.simpleMessage(
      "По одному значению на строку или через запятую",
    ),
    "batchMapInputTip": MessageLookupByLibrary.simpleMessage(
      "По одной записи на строку: ключ, пробел, значение",
    ),
    "batchPreviewTip": m3,
    "batchUrlInputTip": MessageLookupByLibrary.simpleMessage(
      "По одному URL на строку",
    ),
    "batteryOptimizationDesc": MessageLookupByLibrary.simpleMessage(
      "Игнорирование оптимизации батареи позволяет приложению работать в фоне.",
    ),
    "beta": MessageLookupByLibrary.simpleMessage("Beta"),
    "bind": MessageLookupByLibrary.simpleMessage("Привязать"),
    "blacklistMode": MessageLookupByLibrary.simpleMessage(
      "Режим чёрного списка",
    ),
    "blockConnection": MessageLookupByLibrary.simpleMessage(
      "Заблокировать соединение",
    ),
    "brightness": MessageLookupByLibrary.simpleMessage("Яркость"),
    "buyPlan": MessageLookupByLibrary.simpleMessage("Продлить подписку"),
    "buyTraffic": MessageLookupByLibrary.simpleMessage("Докупить трафик"),
    "bypassDomain": MessageLookupByLibrary.simpleMessage("Исключённые домены"),
    "bypassDomainDesc": MessageLookupByLibrary.simpleMessage(
      "Исключённые домены действуют только при включённом системном прокси.",
    ),
    "bypassPrivateRoute": MessageLookupByLibrary.simpleMessage(
      "Обходить частные адреса",
    ),
    "bypassPrivateRouteDesc": MessageLookupByLibrary.simpleMessage(
      "При обходе частных адресов адреса LAN, loopback и multicast идут в обход TUN.",
    ),
    "cache": MessageLookupByLibrary.simpleMessage("Кэш"),
    "cacheAlgorithm": MessageLookupByLibrary.simpleMessage("Алгоритм кэша"),
    "cacheCorrupt": MessageLookupByLibrary.simpleMessage(
      "Кэш повреждён. Очистить его?",
    ),
    "cacheMaxSize": MessageLookupByLibrary.simpleMessage("Размер кэша"),
    "cameraPermissionDesc": MessageLookupByLibrary.simpleMessage(
      "Разрешите доступ к камере в системных настройках, чтобы сканировать QR-коды, или выберите изображение QR-кода из галереи.",
    ),
    "cameraPermissionRequired": MessageLookupByLibrary.simpleMessage(
      "Требуется доступ к камере",
    ),
    "cameraUnavailable": MessageLookupByLibrary.simpleMessage(
      "Камера недоступна",
    ),
    "cancel": MessageLookupByLibrary.simpleMessage("Отмена"),
    "cancelSelectAll": MessageLookupByLibrary.simpleMessage("Снять выделение"),
    "cannotSave": MessageLookupByLibrary.simpleMessage("Не удалось сохранить"),
    "changeProxyFailedTip": MessageLookupByLibrary.simpleMessage(
      "Не удалось переключить портал, возвращён предыдущий выбор",
    ),
    "changeServer": MessageLookupByLibrary.simpleMessage("Сменить портал"),
    "changelogBreaking": MessageLookupByLibrary.simpleMessage(
      "Важные изменения",
    ),
    "changelogFeatures": MessageLookupByLibrary.simpleMessage("Новые функции"),
    "changelogFixes": MessageLookupByLibrary.simpleMessage("Исправления"),
    "changelogPerformance": MessageLookupByLibrary.simpleMessage(
      "Производительность",
    ),
    "changelogReverts": MessageLookupByLibrary.simpleMessage("Откаты"),
    "checkUpdate": MessageLookupByLibrary.simpleMessage("Проверить обновления"),
    "checkUpdateError": MessageLookupByLibrary.simpleMessage(
      "Установлена последняя версия",
    ),
    "cipher": MessageLookupByLibrary.simpleMessage("Шифр"),
    "clearData": MessageLookupByLibrary.simpleMessage("Очистить данные"),
    "clearDataAndExitTip": MessageLookupByLibrary.simpleMessage(
      "Все профили, настройки и локальные данные будут удалены, после чего приложение закроется. Откройте его снова, чтобы начать заново.",
    ),
    "clearDataFailed": m4,
    "clearDnsCache": MessageLookupByLibrary.simpleMessage("Очистить кэш DNS"),
    "clearDnsCacheFailed": MessageLookupByLibrary.simpleMessage(
      "Не удалось очистить кэш DNS",
    ),
    "clearSearch": MessageLookupByLibrary.simpleMessage("Очистить поиск"),
    "clientFingerprint": MessageLookupByLibrary.simpleMessage(
      "Отпечаток клиента",
    ),
    "clipboardExport": MessageLookupByLibrary.simpleMessage(
      "Экспорт в буфер обмена",
    ),
    "clipboardImport": MessageLookupByLibrary.simpleMessage(
      "Импорт из буфера обмена",
    ),
    "clipboardWriteFailed": MessageLookupByLibrary.simpleMessage(
      "Не удалось скопировать в буфер обмена. Возможно, выделение слишком велико",
    ),
    "close": MessageLookupByLibrary.simpleMessage("Закрыть"),
    "closeConnections": MessageLookupByLibrary.simpleMessage(
      "Закрыть соединения",
    ),
    "closePortal": MessageLookupByLibrary.simpleMessage("Закрыть портал"),
    "color": MessageLookupByLibrary.simpleMessage("Цвет"),
    "colorStyle": MessageLookupByLibrary.simpleMessage("Стиль палитры"),
    "compact": MessageLookupByLibrary.simpleMessage("Компактный"),
    "confirm": MessageLookupByLibrary.simpleMessage("Подтвердить"),
    "confirmClearAllData": MessageLookupByLibrary.simpleMessage(
      "Удалить все данные?",
    ),
    "confirmDeleteProxyGroup": MessageLookupByLibrary.simpleMessage(
      "Удалить эту группу прокси?",
    ),
    "confirmExitWindow": MessageLookupByLibrary.simpleMessage(
      "Закрыть это окно?",
    ),
    "confirmForceCrashCore": MessageLookupByLibrary.simpleMessage(
      "Принудительно уронить ядро?",
    ),
    "congestionControl": MessageLookupByLibrary.simpleMessage(
      "Управление перегрузкой",
    ),
    "congestionController": MessageLookupByLibrary.simpleMessage(
      "Управление перегрузкой TCP",
    ),
    "congestionControllerDesc": MessageLookupByLibrary.simpleMessage(
      "Управление перегрузкой TCP действует только со стеком mips.",
    ),
    "connected": MessageLookupByLibrary.simpleMessage("Подключено"),
    "connecting": MessageLookupByLibrary.simpleMessage("Подключение…"),
    "connection": MessageLookupByLibrary.simpleMessage("Соединение"),
    "connectionStats": MessageLookupByLibrary.simpleMessage(
      "Статистика подключений",
    ),
    "connectionStatsDesc": MessageLookupByLibrary.simpleMessage(
      "Подключения, запросы и DNS-запросы",
    ),
    "connections": MessageLookupByLibrary.simpleMessage("Соединения"),
    "connectionsNotReset": MessageLookupByLibrary.simpleMessage(
      "Выбор применён, существующие подключения не сброшены",
    ),
    "connectivity": MessageLookupByLibrary.simpleMessage("Подключение: "),
    "content": MessageLookupByLibrary.simpleMessage("Содержимое"),
    "contentNotEmpty": MessageLookupByLibrary.simpleMessage(
      "Содержимое не может быть пустым",
    ),
    "controlGlobalAddedRules": MessageLookupByLibrary.simpleMessage(
      "Глобальные добавленные правила",
    ),
    "copy": MessageLookupByLibrary.simpleMessage("Копировать"),
    "copyEnvVar": MessageLookupByLibrary.simpleMessage(
      "Копировать переменные окружения",
    ),
    "copyLink": MessageLookupByLibrary.simpleMessage("Копировать ссылку"),
    "copySuccess": MessageLookupByLibrary.simpleMessage("Скопировано"),
    "core": MessageLookupByLibrary.simpleMessage("Ядро"),
    "coreBlockedByPolicyTip": m5,
    "coreBlockedBySmartAppControlTip": MessageLookupByLibrary.simpleMessage(
      "Smart App Control в Windows заблокировал неподписанный FlClashCore.exe. Откройте Безопасность Windows → Управление приложениями и браузером → Параметры Smart App Control, выберите «Выкл.» и снова запустите Portal. Повторно включить Smart App Control без переустановки Windows нельзя.",
    ),
    "coreStatus": MessageLookupByLibrary.simpleMessage("Статус ядра"),
    "crashDetected": MessageLookupByLibrary.simpleMessage("Обнаружен сбой"),
    "crashDetectedTip": m6,
    "crashTest": MessageLookupByLibrary.simpleMessage("Тест сбоя"),
    "create": MessageLookupByLibrary.simpleMessage("Создать"),
    "creationTime": MessageLookupByLibrary.simpleMessage("Время создания"),
    "currentOutboundDesc": MessageLookupByLibrary.simpleMessage(
      "Здесь кнопка запуска, эту карточку нельзя убрать",
    ),
    "custom": MessageLookupByLibrary.simpleMessage("Вручную"),
    "customColor": MessageLookupByLibrary.simpleMessage("Свой цвет"),
    "customImportDroppedSubRules": m7,
    "customIssueCoreRejected": m8,
    "customIssueDialerLoop": m9,
    "customIssueDuplicateName": m10,
    "customIssueEmptyName": MessageLookupByLibrary.simpleMessage(
      "Имя не задано",
    ),
    "customIssueGroupLoop": m11,
    "customIssueInvalidEmptyFallback": m12,
    "customIssueInvalidFilter": m13,
    "customIssueMissingDialer": m14,
    "customIssueMissingProviders": m15,
    "customIssueMissingProxies": m16,
    "customIssueNoProxySource": MessageLookupByLibrary.simpleMessage(
      "Не выбраны ни прокси, ни провайдеры прокси, поэтому ядро отклонит эту группу",
    ),
    "customIssueReservedName": m17,
    "customIssuesSummary": m18,
    "customProfile": MessageLookupByLibrary.simpleMessage("Пользовательский"),
    "customProfileResources": MessageLookupByLibrary.simpleMessage(
      "Ресурсы пользовательских профилей",
    ),
    "customProfileResourcesDesc": MessageLookupByLibrary.simpleMessage(
      "Ресурсы пользовательских профилей — это прокси, провайдеры правил, фильтры и наборы значков, которые вы сами добавляете для пользовательских профилей.",
    ),
    "cut": MessageLookupByLibrary.simpleMessage("Вырезать"),
    "dark": MessageLookupByLibrary.simpleMessage("Тёмная"),
    "dashboard": MessageLookupByLibrary.simpleMessage("Панель"),
    "dashboardAddableSection": MessageLookupByLibrary.simpleMessage(
      "Можно добавить",
    ),
    "databaseWriteFailedTip": MessageLookupByLibrary.simpleMessage(
      "Не удалось сохранить изменение, оно отменено",
    ),
    "daysAgo": m19,
    "daysAgoShort": m20,
    "defaultSelected": MessageLookupByLibrary.simpleMessage(
      "Выбор по умолчанию",
    ),
    "defaultText": MessageLookupByLibrary.simpleMessage("По умолчанию"),
    "definitionNotMap": MessageLookupByLibrary.simpleMessage(
      "Конфигурация должна быть YAML-словарём с полями name и type",
    ),
    "delay": MessageLookupByLibrary.simpleMessage("Задержка"),
    "delayFailed": MessageLookupByLibrary.simpleMessage("Сбой"),
    "delayTest": MessageLookupByLibrary.simpleMessage("Тест задержки"),
    "delayTestAll": MessageLookupByLibrary.simpleMessage(
      "Проверить задержку всех узлов",
    ),
    "delayTestTimeout": MessageLookupByLibrary.simpleMessage(
      "Тайм-аут теста задержки",
    ),
    "delete": MessageLookupByLibrary.simpleMessage("Удалить"),
    "deleteMultipTip": m21,
    "deleteTip": m22,
    "desc": MessageLookupByLibrary.simpleMessage(
      "Бесплатный клиент с открытым исходным кодом, построенный на FLClashX.",
    ),
    "destination": MessageLookupByLibrary.simpleMessage("Назначение"),
    "destinationGeoIP": MessageLookupByLibrary.simpleMessage(
      "GeoIP назначения",
    ),
    "destinationIPASN": MessageLookupByLibrary.simpleMessage(
      "ASN IP назначения",
    ),
    "details": m23,
    "detectionTip": MessageLookupByLibrary.simpleMessage(
      "Использует сторонний API — ipinfo.io",
    ),
    "developerMode": MessageLookupByLibrary.simpleMessage("Режим разработчика"),
    "developerModeEnableTip": MessageLookupByLibrary.simpleMessage(
      "Режим разработчика включён.",
    ),
    "deviceIdNotSent": MessageLookupByLibrary.simpleMessage(
      "Подписка требует HWID, но приложение его не отправило. Включите отправку HWID в настройках профиля.",
    ),
    "deviceIdUnsupported": MessageLookupByLibrary.simpleMessage(
      "Подписка требует HWID, но эта платформа не может его предоставить.",
    ),
    "deviceIdUnsupportedTitle": MessageLookupByLibrary.simpleMessage(
      "HWID не поддерживается",
    ),
    "deviceLimitReached": MessageLookupByLibrary.simpleMessage(
      "Достигнут лимит устройств",
    ),
    "diagnostics": MessageLookupByLibrary.simpleMessage("Диагностика"),
    "dialerProxy": MessageLookupByLibrary.simpleMessage(
      "Прокси для подключения",
    ),
    "dialerProxyDesc": MessageLookupByLibrary.simpleMessage(
      "Прокси для подключения — исходящий прокси, через который идёт обращение к NTP-серверу.",
    ),
    "dialerProxyLoopStopped": m24,
    "direct": MessageLookupByLibrary.simpleMessage("Прямой"),
    "disableIcmpForwarding": MessageLookupByLibrary.simpleMessage(
      "Отключить пересылку ICMP",
    ),
    "disableIcmpForwardingDesc": MessageLookupByLibrary.simpleMessage(
      "При отключённой пересылке ICMP TUN сам отвечает на ping, поэтому ping больше не показывает реальную задержку.",
    ),
    "disableKeepAlive": MessageLookupByLibrary.simpleMessage(
      "Отключить TCP keep-alive",
    ),
    "disableUDP": MessageLookupByLibrary.simpleMessage("Отключить UDP"),
    "disabled": MessageLookupByLibrary.simpleMessage("Выключено"),
    "discardChanges": MessageLookupByLibrary.simpleMessage(
      "Отменить изменения?",
    ),
    "disclaimer": MessageLookupByLibrary.simpleMessage(
      "Отказ от ответственности",
    ),
    "disclaimerDesc": MessageLookupByLibrary.simpleMessage(
      "Portal — бесплатный клиент с открытым исходным кодом на ядре Prizrak, сделанный командой Portal Connect для своей сети порталов. Он работает с подпиской Portal Connect в первую очередь, но принимает и другие подписки. Ниже коротко о том, что он делает и какие данные собирает. Нажимая «Согласен», вы принимаете эти условия.",
    ),
    "disclaimerLicenseContent": MessageLookupByLibrary.simpleMessage(
      "Исходный код открыт и распространяется по лицензии GPL-3.0. Ядро Mihomo и другие сторонние компоненты имеют собственные лицензии. За изменённые или распространяемые третьими лицами сборки авторы не отвечают.",
    ),
    "disclaimerLicenseTitle": MessageLookupByLibrary.simpleMessage("Лицензия"),
    "disclaimerPrivacyContent": MessageLookupByLibrary.simpleMessage(
      "Для поиска ошибок программа собирает технические данные через Google Firebase: отчёты о сбоях, версию программы и системы, модель устройства и обезличенную статистику использования функций.\n\nАдреса подписок, содержимое конфигураций, серверы, посещённые сайты, подключения, трафик и журналы не собираются и никуда не отправляются. Они остаются только на вашем устройстве.",
    ),
    "disclaimerPrivacyTitle": MessageLookupByLibrary.simpleMessage("Данные"),
    "disclaimerResponsibilityContent": MessageLookupByLibrary.simpleMessage(
      "Законность использования программы в вашей стране вы оцениваете сами и сами отвечаете за свои действия с ней.\n\nПрограмма предоставляется «как есть», без каких-либо гарантий. Разработчики не несут ответственности за ущерб от её использования или невозможности использования, а также за сторонние подписки, конфигурации и ссылки.",
    ),
    "disclaimerResponsibilityTitle": MessageLookupByLibrary.simpleMessage(
      "Ответственность",
    ),
    "disclaimerSoftwareContent": MessageLookupByLibrary.simpleMessage(
      "Программа только управляет конфигурациями и направляет трафик по правилам на вашем устройстве.\n\nPortal Connect продаёт подписку и предоставляет серверы своей сети — их качество и доступность на нём. Остальные подписки, конфигурации и ссылки приходят от своих поставщиков: их законность, безопасность и качество остаются между вами и ними, клиент за них не отвечает.",
    ),
    "disclaimerSoftwareTitle": MessageLookupByLibrary.simpleMessage(
      "Что это и чего здесь нет",
    ),
    "disconnected": MessageLookupByLibrary.simpleMessage("Отключено"),
    "discoverNewVersion": MessageLookupByLibrary.simpleMessage(
      "Доступна новая версия",
    ),
    "dnsCacheCleared": MessageLookupByLibrary.simpleMessage("Кэш DNS очищен"),
    "dnsHijackDesc": MessageLookupByLibrary.simpleMessage(
      "Без этого параметра TUN перехватывает все DNS-запросы на порт 53 (any:53).",
    ),
    "dnsHijacking": MessageLookupByLibrary.simpleMessage("Перехват DNS"),
    "dnsMode": MessageLookupByLibrary.simpleMessage("Режим DNS"),
    "dnsOverrideDesc": MessageLookupByLibrary.simpleMessage(
      "Добавленные здесь параметры заменяют DNS всех профилей из URL и файлов; остальные остаются такими, как в профиле. DNS пользовательского профиля задаётся в его содержимом.",
    ),
    "dnsQueries": MessageLookupByLibrary.simpleMessage("DNS-запросы"),
    "docked": MessageLookupByLibrary.simpleMessage("Закреплённая"),
    "domain": MessageLookupByLibrary.simpleMessage("Домен"),
    "done": MessageLookupByLibrary.simpleMessage("Готово"),
    "download": MessageLookupByLibrary.simpleMessage("Загрузка"),
    "downloadBandwidth": MessageLookupByLibrary.simpleMessage(
      "Скорость загрузки",
    ),
    "downloadTooLarge": MessageLookupByLibrary.simpleMessage(
      "Файл слишком большой для загрузки",
    ),
    "duration": MessageLookupByLibrary.simpleMessage("Длительность"),
    "edit": MessageLookupByLibrary.simpleMessage("Редактировать"),
    "editDashboard": MessageLookupByLibrary.simpleMessage("Изменить панель"),
    "editDiagnostics": MessageLookupByLibrary.simpleMessage(
      "Настроить диагностику",
    ),
    "editGlobalRules": MessageLookupByLibrary.simpleMessage(
      "Редактировать глобальные правила",
    ),
    "editProxy": MessageLookupByLibrary.simpleMessage("Редактировать прокси"),
    "editProxyGroup": MessageLookupByLibrary.simpleMessage(
      "Редактировать группу прокси",
    ),
    "editRule": MessageLookupByLibrary.simpleMessage("Редактировать правило"),
    "editSsid": MessageLookupByLibrary.simpleMessage("Изменить SSID"),
    "editorUnavailable": MessageLookupByLibrary.simpleMessage(
      "Редактор недоступен",
    ),
    "elapsed": MessageLookupByLibrary.simpleMessage("Заняло"),
    "emptyFallback": MessageLookupByLibrary.simpleMessage(
      "Резерв для пустой группы",
    ),
    "emptyTip": m25,
    "en": MessageLookupByLibrary.simpleMessage("Английский"),
    "enabled": MessageLookupByLibrary.simpleMessage("Включено"),
    "engineFormatStale": MessageLookupByLibrary.simpleMessage(
      "Подписка не обновилась, портал продолжит работать на сохранённых правилах.",
    ),
    "engineFormatUnusable": m26,
    "error": MessageLookupByLibrary.simpleMessage("Ошибка"),
    "errorDetails": MessageLookupByLibrary.simpleMessage("Подробности ошибки"),
    "es": MessageLookupByLibrary.simpleMessage("Испанский"),
    "exclude": MessageLookupByLibrary.simpleMessage("Скрыть из недавних задач"),
    "excludeDstPort": MessageLookupByLibrary.simpleMessage(
      "Исключённые порты назначения",
    ),
    "excludeDstPortDesc": MessageLookupByLibrary.simpleMessage(
      "Трафик на исключённые порты назначения идёт в обход TUN.",
    ),
    "excludeFilter": MessageLookupByLibrary.simpleMessage("Фильтр исключения"),
    "excludeInterface": MessageLookupByLibrary.simpleMessage(
      "Исключённые интерфейсы",
    ),
    "excludeInterfaceDesc": MessageLookupByLibrary.simpleMessage(
      "Трафик с исключённых интерфейсов, например с docker0, идёт в обход TUN.",
    ),
    "excludeSrcPort": MessageLookupByLibrary.simpleMessage(
      "Исключённые исходные порты",
    ),
    "excludeSrcPortDesc": MessageLookupByLibrary.simpleMessage(
      "Трафик с исключённых исходных портов идёт в обход TUN.",
    ),
    "excludeSsids": MessageLookupByLibrary.simpleMessage("Исключённые SSID"),
    "excludeSsidsDesc": MessageLookupByLibrary.simpleMessage(
      "При подключении к Wi-Fi с исключённым SSID состояние работы приложения переключается автоматически.",
    ),
    "excludeUid": MessageLookupByLibrary.simpleMessage(
      "Исключённые ID пользователей",
    ),
    "excludeUidDesc": MessageLookupByLibrary.simpleMessage(
      "Трафик процессов исключённых ID пользователей идёт в обход TUN.",
    ),
    "existsTip": m27,
    "exit": MessageLookupByLibrary.simpleMessage("Выход"),
    "exitFullScreen": MessageLookupByLibrary.simpleMessage(
      "Выйти из полноэкранного режима",
    ),
    "exitNodes": MessageLookupByLibrary.simpleMessage("Выходные узлы"),
    "expectedStatus": MessageLookupByLibrary.simpleMessage("Ожидаемый статус"),
    "expireTime": MessageLookupByLibrary.simpleMessage("Срок действия"),
    "expiresLine": m28,
    "expiresUntil": m29,
    "exportFile": MessageLookupByLibrary.simpleMessage("Экспорт файла"),
    "exportLogs": MessageLookupByLibrary.simpleMessage("Экспорт логов"),
    "exportSuccess": MessageLookupByLibrary.simpleMessage("Экспорт выполнен"),
    "extend": MessageLookupByLibrary.simpleMessage("Расширение"),
    "extendMode": MessageLookupByLibrary.simpleMessage("Режим расширения"),
    "extendScript": MessageLookupByLibrary.simpleMessage("Скрипт расширения"),
    "externalController": MessageLookupByLibrary.simpleMessage(
      "Внешний контроллер",
    ),
    "externalControllerDesc": m30,
    "externalControllerSecret": MessageLookupByLibrary.simpleMessage(
      "Секрет внешнего контроллера",
    ),
    "externalLink": MessageLookupByLibrary.simpleMessage("Внешняя ссылка"),
    "extraLarge": MessageLookupByLibrary.simpleMessage("Очень крупный"),
    "fade": MessageLookupByLibrary.simpleMessage("Растворение"),
    "failedCount": m31,
    "failedItem": m32,
    "fakeipFilter": MessageLookupByLibrary.simpleMessage("Фильтр Fake-IP"),
    "fakeipFilterMode": MessageLookupByLibrary.simpleMessage(
      "Режим фильтра Fake-IP",
    ),
    "fakeipFilterModeDesc": MessageLookupByLibrary.simpleMessage(
      "blacklist: совпавшие домены не получают Fake-IP; whitelist: Fake-IP получают только они; rule: по правилам.",
    ),
    "fakeipRange": MessageLookupByLibrary.simpleMessage("Диапазон Fake-IP"),
    "fakeipRange6": MessageLookupByLibrary.simpleMessage(
      "Диапазон Fake-IP (IPv6)",
    ),
    "fakeipTtl": MessageLookupByLibrary.simpleMessage("TTL Fake-IP"),
    "fallbackFilter": MessageLookupByLibrary.simpleMessage("Фильтр fallback"),
    "file": MessageLookupByLibrary.simpleMessage("Файл"),
    "fileIsUpdate": MessageLookupByLibrary.simpleMessage(
      "Файл изменён. Сохранить изменения?",
    ),
    "filter": MessageLookupByLibrary.simpleMessage("Фильтр"),
    "filterExpiryDate": MessageLookupByLibrary.simpleMessage("Дата окончания"),
    "filterHongKong": MessageLookupByLibrary.simpleMessage("Гонконг"),
    "filterJapan": MessageLookupByLibrary.simpleMessage("Япония"),
    "filterRemainingTraffic": MessageLookupByLibrary.simpleMessage(
      "Остаток трафика",
    ),
    "filterSingapore": MessageLookupByLibrary.simpleMessage("Сингапур"),
    "filterSouthKorea": MessageLookupByLibrary.simpleMessage("Южная Корея"),
    "filterTaiwan": MessageLookupByLibrary.simpleMessage("Тайвань"),
    "filterTrafficReset": MessageLookupByLibrary.simpleMessage("Сброс трафика"),
    "filterUnitedKingdom": MessageLookupByLibrary.simpleMessage(
      "Великобритания",
    ),
    "filterUnitedStates": MessageLookupByLibrary.simpleMessage("США"),
    "filterWebsiteNotices": MessageLookupByLibrary.simpleMessage(
      "Сайты и уведомления",
    ),
    "filters": MessageLookupByLibrary.simpleMessage("Фильтры"),
    "filtersHint": MessageLookupByLibrary.simpleMessage(
      "Перетащите, чтобы изменить порядок. Выключите, чтобы скрыть.",
    ),
    "filtersTitle": MessageLookupByLibrary.simpleMessage("Фильтры"),
    "findProcessAlways": MessageLookupByLibrary.simpleMessage("Всегда"),
    "findProcessMode": MessageLookupByLibrary.simpleMessage("Поиск процесса"),
    "findProcessStrict": MessageLookupByLibrary.simpleMessage(
      "Когда нужно правилам",
    ),
    "floating": MessageLookupByLibrary.simpleMessage("Плавающая"),
    "foldAllGroups": MessageLookupByLibrary.simpleMessage(
      "Свернуть все группы",
    ),
    "followProfile": MessageLookupByLibrary.simpleMessage("Как в профиле"),
    "followSystem": MessageLookupByLibrary.simpleMessage("Как в системе"),
    "fontFamily": MessageLookupByLibrary.simpleMessage("Шрифт"),
    "fontSize": MessageLookupByLibrary.simpleMessage("Размер"),
    "forceDnsMapping": MessageLookupByLibrary.simpleMessage(
      "Принудительно для DNS-сопоставлений",
    ),
    "forceDnsMappingDesc": MessageLookupByLibrary.simpleMessage(
      "«Принудительно для DNS-сопоставлений» анализирует и те соединения, домен которых уже известен из DNS.",
    ),
    "forceDomain": MessageLookupByLibrary.simpleMessage(
      "Принудительные домены",
    ),
    "forceDomainDesc": MessageLookupByLibrary.simpleMessage(
      "Принудительные домены тоже анализируются; остальные соединения с доменом не затрагиваются.",
    ),
    "forceRestartCoreTip": MessageLookupByLibrary.simpleMessage(
      "Принудительно перезапустить ядро?",
    ),
    "forkAuthor": MessageLookupByLibrary.simpleMessage("Автор форка"),
    "formatModeNetwork": MessageLookupByLibrary.simpleMessage("Сеть порталов"),
    "formatModeSimple": MessageLookupByLibrary.simpleMessage("Простой режим"),
    "fr": MessageLookupByLibrary.simpleMessage("Французский"),
    "general": MessageLookupByLibrary.simpleMessage("Общие"),
    "geoResources": MessageLookupByLibrary.simpleMessage("Geo"),
    "geoSkipped": m33,
    "geoUpdated": m34,
    "geodataLoader": MessageLookupByLibrary.simpleMessage(
      "Geo: экономия памяти",
    ),
    "getSubscriptionHere": MessageLookupByLibrary.simpleMessage(
      "Если подписки нет — можно взять тут",
    ),
    "global": MessageLookupByLibrary.simpleMessage("Простой портал"),
    "go": MessageLookupByLibrary.simpleMessage("Перейти"),
    "goDownload": MessageLookupByLibrary.simpleMessage("Скачать"),
    "goToConfigureAddedRules": MessageLookupByLibrary.simpleMessage(
      "Перейти к настройке добавленных правил",
    ),
    "goToConfigureScript": MessageLookupByLibrary.simpleMessage(
      "Перейти к настройке скрипта",
    ),
    "grid": MessageLookupByLibrary.simpleMessage("Сетка"),
    "groupCount": m35,
    "groupCountUnit": MessageLookupByLibrary.simpleMessage("групп"),
    "groupTimeoutCount": m36,
    "hasCacheChange": MessageLookupByLibrary.simpleMessage(
      "Сохранить изменения как черновик?",
    ),
    "hashByInUser": MessageLookupByLibrary.simpleMessage(
      "Хешировать по пользователю входящего подключения",
    ),
    "healthCheck": MessageLookupByLibrary.simpleMessage("Проверка состояния"),
    "helperCorruptTip": MessageLookupByLibrary.simpleMessage(
      "Служба Helper недоступна, поэтому TUN-режим включить нельзя. Переустановите Portal.",
    ),
    "hex": MessageLookupByLibrary.simpleMessage("Hex"),
    "hideFromList": MessageLookupByLibrary.simpleMessage("Скрыть из списка"),
    "hideIp": MessageLookupByLibrary.simpleMessage("Скрыть IP"),
    "hideIpDesc": MessageLookupByLibrary.simpleMessage(
      "Убирает исходящий IP с главной и из проверки сервисов.",
    ),
    "hidePassword": MessageLookupByLibrary.simpleMessage("Скрыть пароль"),
    "hideTimeoutProxies": MessageLookupByLibrary.simpleMessage(
      "Скрывать прокси с таймаутом",
    ),
    "hideTimeoutProxiesDesc": MessageLookupByLibrary.simpleMessage(
      "Не показывать прокси, у которых последний тест задержки завершился таймаутом",
    ),
    "hopInterval": MessageLookupByLibrary.simpleMessage("Интервал перескока"),
    "host": MessageLookupByLibrary.simpleMessage("Хост"),
    "hostname": MessageLookupByLibrary.simpleMessage("Имя хоста"),
    "hotkeyConflictWith": m37,
    "hotkeyDesc": MessageLookupByLibrary.simpleMessage(
      "Глобальные горячие клавиши работают, даже когда окно скрыто. Нажмите на действие, чтобы записать сочетание клавиш.",
    ),
    "hotkeyManagement": MessageLookupByLibrary.simpleMessage("Горячие клавиши"),
    "hotkeyNeedsModifier": m38,
    "hotkeyNotSet": MessageLookupByLibrary.simpleMessage("Не задано"),
    "hotkeyUnavailable": MessageLookupByLibrary.simpleMessage(
      "Не зарегистрировано: сочетание может быть занято другим приложением",
    ),
    "hours": MessageLookupByLibrary.simpleMessage("ч"),
    "hoursAgo": m39,
    "hoursAgoShort": m40,
    "hue": MessageLookupByLibrary.simpleMessage("Оттенок"),
    "icon": MessageLookupByLibrary.simpleMessage("Значок"),
    "iconSets": MessageLookupByLibrary.simpleMessage("Наборы значков"),
    "iconSetsEmptyTip": MessageLookupByLibrary.simpleMessage(
      "Наборов значков пока нет. Добавьте их в разделе «Ресурсы пользовательских профилей → Наборы значков»",
    ),
    "iconStyle": MessageLookupByLibrary.simpleMessage("Стиль значков"),
    "iconStyleFilled": MessageLookupByLibrary.simpleMessage("С подложкой"),
    "iconStyleHidden": MessageLookupByLibrary.simpleMessage("Скрыто"),
    "iconStylePlain": MessageLookupByLibrary.simpleMessage("Без подложки"),
    "iconUrl": MessageLookupByLibrary.simpleMessage("URL значка"),
    "ignoreBatteryOptimization": MessageLookupByLibrary.simpleMessage(
      "Игнорировать оптимизацию батареи",
    ),
    "import": MessageLookupByLibrary.simpleMessage("Импорт"),
    "importConfigInvalid": MessageLookupByLibrary.simpleMessage(
      "Этот файл не является конфигурацией, которую можно импортировать",
    ),
    "importConfigReplaceTip": MessageLookupByLibrary.simpleMessage(
      "Импорт заменит текущие группы прокси, правила и настройки этого профиля",
    ),
    "importFile": MessageLookupByLibrary.simpleMessage("Импорт из файла"),
    "importFromLink": MessageLookupByLibrary.simpleMessage("Импорт по ссылке"),
    "importUrl": MessageLookupByLibrary.simpleMessage("Импорт по URL"),
    "inPortal": MessageLookupByLibrary.simpleMessage("В портале"),
    "inbound": MessageLookupByLibrary.simpleMessage("Входящие"),
    "includeInterface": MessageLookupByLibrary.simpleMessage(
      "Включённые интерфейсы",
    ),
    "includeInterfaceDesc": MessageLookupByLibrary.simpleMessage(
      "Через TUN идёт только трафик с включённых интерфейсов, а исключённые интерфейсы больше не действуют.",
    ),
    "includeUid": MessageLookupByLibrary.simpleMessage(
      "Включённые ID пользователей",
    ),
    "includeUidDesc": MessageLookupByLibrary.simpleMessage(
      "Через TUN идёт только трафик процессов включённых ID пользователей.",
    ),
    "infiniteTime": MessageLookupByLibrary.simpleMessage("Бессрочно"),
    "init": MessageLookupByLibrary.simpleMessage("Инициализация"),
    "initFailed": MessageLookupByLibrary.simpleMessage("Не удалось запустить"),
    "initFailedTip": MessageLookupByLibrary.simpleMessage(
      "При запуске Portal произошла ошибка, и работа не может быть продолжена. Скопируйте подробности, чтобы сообщить о проблеме. Если ошибка повторяется, очистка данных обычно позволяет снова запустить приложение.",
    ),
    "initiator": MessageLookupByLibrary.simpleMessage("Инициатор"),
    "initiatorShort": MessageLookupByLibrary.simpleMessage("Откуда"),
    "inputProxyGroupName": MessageLookupByLibrary.simpleMessage(
      "Введите название группы прокси",
    ),
    "inputRuleContent": MessageLookupByLibrary.simpleMessage(
      "Введите содержимое правила",
    ),
    "insertSubscriptionLink": MessageLookupByLibrary.simpleMessage(
      "Вставьте свою ссылку подписки",
    ),
    "installedAppsPermissionDeniedMessage":
        MessageLookupByLibrary.simpleMessage(
          "Разрешение на список приложений отклонено, поэтому установленные приложения недоступны. Предоставьте его вручную в системных настройках.",
        ),
    "installedAppsPermissionDesc": MessageLookupByLibrary.simpleMessage(
      "Эта система не выдаёт список установленных приложений без разрешения. Предоставьте его, чтобы настроить прокси для отдельных приложений.",
    ),
    "installedAppsPermissionRequired": MessageLookupByLibrary.simpleMessage(
      "Требуется разрешение на список приложений",
    ),
    "installedFonts": MessageLookupByLibrary.simpleMessage(
      "Установленные шрифты",
    ),
    "intelligentSelected": MessageLookupByLibrary.simpleMessage("Умный выбор"),
    "interfaceName": MessageLookupByLibrary.simpleMessage("Имя интерфейса"),
    "interfaceNameDesc": MessageLookupByLibrary.simpleMessage(
      "Имя интерфейса задаёт сетевой интерфейс для исходящих соединений.",
    ),
    "interfaceNameMode": MessageLookupByLibrary.simpleMessage(
      "Исходящий интерфейс",
    ),
    "interfaceNameModeClear": MessageLookupByLibrary.simpleMessage(
      "Не задавать",
    ),
    "interfaceNameModeCustom": MessageLookupByLibrary.simpleMessage("Вручную"),
    "interfaceNameModeFollow": MessageLookupByLibrary.simpleMessage(
      "Как в конфигурации",
    ),
    "intranetIP": MessageLookupByLibrary.simpleMessage("Внутренний IP"),
    "invalidBackupFile": MessageLookupByLibrary.simpleMessage(
      "Недопустимый файл резервной копии",
    ),
    "invalidCidrContent": MessageLookupByLibrary.simpleMessage(
      "Введите диапазон IP в формате CIDR, например 192.168.0.0/16",
    ),
    "invalidDscpContent": MessageLookupByLibrary.simpleMessage(
      "Метка DSCP не может превышать 63",
    ),
    "invalidHostContent": MessageLookupByLibrary.simpleMessage(
      "Введите домен или IP-адрес",
    ),
    "invalidIconSet": MessageLookupByLibrary.simpleMessage(
      "Это не набор значков",
    ),
    "invalidLinkTip": MessageLookupByLibrary.simpleMessage(
      "Это не ссылка на подписку и не ссылка на прокси",
    ),
    "invalidListenContent": MessageLookupByLibrary.simpleMessage(
      "Введите адрес и порт, например 0.0.0.0:1053",
    ),
    "invalidNetworkContent": MessageLookupByLibrary.simpleMessage(
      "Поддерживаются только tcp и udp",
    ),
    "invalidPolicy": m41,
    "invalidPortRangeContent": MessageLookupByLibrary.simpleMessage(
      "Введите порт или диапазон, например 443 или 8000-9000",
    ),
    "invalidProfileQrcode": MessageLookupByLibrary.simpleMessage(
      "Этот QR-код не содержит ссылку на профиль",
    ),
    "invalidProxy": m42,
    "invalidProxyProvider": m43,
    "invalidRangeContent": MessageLookupByLibrary.simpleMessage(
      "Введите числа или диапазоны, например 80 или 8000-9000, через /",
    ),
    "invalidRuleSet": m44,
    "invalidSubRule": m45,
    "ipAddress": MessageLookupByLibrary.simpleMessage("IP-адрес"),
    "ipAsn": MessageLookupByLibrary.simpleMessage("ASN"),
    "ipFlagAbuser": MessageLookupByLibrary.simpleMessage("Злоупотребления"),
    "ipFlagProxy": MessageLookupByLibrary.simpleMessage("Прокси"),
    "ipFlagTor": MessageLookupByLibrary.simpleMessage("Tor"),
    "ipFlagVpn": MessageLookupByLibrary.simpleMessage("VPN"),
    "ipFlags": MessageLookupByLibrary.simpleMessage("Метки"),
    "ipOrganization": MessageLookupByLibrary.simpleMessage("Организация"),
    "ipQualityFailed": MessageLookupByLibrary.simpleMessage(
      "Не удалось определить тип IP",
    ),
    "ipQualityGood": MessageLookupByLibrary.simpleMessage("Хороший"),
    "ipQualityLevel": MessageLookupByLibrary.simpleMessage("Уровень"),
    "ipQualityNormal": MessageLookupByLibrary.simpleMessage("Обычный"),
    "ipQualityRetry": MessageLookupByLibrary.simpleMessage("Проверить снова"),
    "ipQualityRisky": MessageLookupByLibrary.simpleMessage("Подозрительный"),
    "ipQualitySources": MessageLookupByLibrary.simpleMessage("Источники"),
    "ipSourceIpMismatch": MessageLookupByLibrary.simpleMessage(
      "Другой исходящий IP",
    ),
    "ipSourceNoType": MessageLookupByLibrary.simpleMessage("Тип не определён"),
    "ipSourceRateLimited": MessageLookupByLibrary.simpleMessage(
      "Лимит запросов",
    ),
    "ipType": MessageLookupByLibrary.simpleMessage("Тип"),
    "ipTypeBusiness": MessageLookupByLibrary.simpleMessage("Бизнес"),
    "ipTypeHosting": MessageLookupByLibrary.simpleMessage("Дата-центр"),
    "ipTypeMobile": MessageLookupByLibrary.simpleMessage("Мобильная сеть"),
    "ipTypeResidential": MessageLookupByLibrary.simpleMessage("Домашний"),
    "ipVersion": MessageLookupByLibrary.simpleMessage("Версия IP"),
    "ipv6Desc": MessageLookupByLibrary.simpleMessage(
      "IPv6-трафик идёт через прокси, только когда IPv6 включён.",
    ),
    "ipv6InboundDesc": MessageLookupByLibrary.simpleMessage(
      "При включённом IPv6 VPN принимает входящий IPv6.",
    ),
    "ipv6Timeout": MessageLookupByLibrary.simpleMessage("Тайм-аут IPv6 (мс)"),
    "itemsCount": m46,
    "ja": MessageLookupByLibrary.simpleMessage("Японский"),
    "justNow": MessageLookupByLibrary.simpleMessage("Только что"),
    "keepAliveIdle": MessageLookupByLibrary.simpleMessage(
      "Простой до TCP keep-alive",
    ),
    "keepAliveIntervalDesc": MessageLookupByLibrary.simpleMessage(
      "Интервал TCP keep-alive",
    ),
    "key": MessageLookupByLibrary.simpleMessage("Ключ"),
    "ko": MessageLookupByLibrary.simpleMessage("Корейский"),
    "label": MessageLookupByLibrary.simpleMessage("Метка"),
    "language": MessageLookupByLibrary.simpleMessage("Язык"),
    "large": MessageLookupByLibrary.simpleMessage("Крупный"),
    "lastUpdated": MessageLookupByLibrary.simpleMessage("Последнее обновление"),
    "later": MessageLookupByLibrary.simpleMessage("Позже"),
    "launchInterrupted": MessageLookupByLibrary.simpleMessage(
      "Запуск не завершён",
    ),
    "launchInterruptedTip": MessageLookupByLibrary.simpleMessage(
      "В прошлый раз приложение неожиданно завершилось во время запуска. Автоматическая настройка для этого запуска пропущена; вы можете запустить её вручную.",
    ),
    "layout": MessageLookupByLibrary.simpleMessage("Макет"),
    "light": MessageLookupByLibrary.simpleMessage("Светлая"),
    "lineIssueTip": m47,
    "lineWrap": MessageLookupByLibrary.simpleMessage("Перенос строк"),
    "link": MessageLookupByLibrary.simpleMessage("Ссылка"),
    "liquidGlass": MessageLookupByLibrary.simpleMessage("Жидкое стекло"),
    "liquidGlassReduced": MessageLookupByLibrary.simpleMessage(
      "Стекло упрощено насовсем: устройство не успевает.",
    ),
    "list": MessageLookupByLibrary.simpleMessage("Список"),
    "listen": MessageLookupByLibrary.simpleMessage("Адрес прослушивания"),
    "listenRoutingMark": MessageLookupByLibrary.simpleMessage(
      "Метка маршрутизации",
    ),
    "listenRoutingMarkDesc": MessageLookupByLibrary.simpleMessage(
      "Метка маршрутизации действует только в Linux.",
    ),
    "liveConnections": MessageLookupByLibrary.simpleMessage(
      "Активные соединения",
    ),
    "loading": MessageLookupByLibrary.simpleMessage("Загрузка…"),
    "local": MessageLookupByLibrary.simpleMessage("Локально"),
    "localImage": MessageLookupByLibrary.simpleMessage("Локальное изображение"),
    "localNetworkAccessMessage": MessageLookupByLibrary.simpleMessage(
      "Portal нужен доступ к локальной сети, чтобы видеть роутер, принтер и NAS.",
    ),
    "localNetworkAccessTitle": MessageLookupByLibrary.simpleMessage(
      "Доступ к локальной сети",
    ),
    "localNetworkDeniedTip": MessageLookupByLibrary.simpleMessage(
      "Доступ к локальной сети запрещён: используется стек gvisor, локальная сеть недоступна.",
    ),
    "localNetworkSettingsMessage": MessageLookupByLibrary.simpleMessage(
      "Разрешите Portal доступ к локальной сети в настройках.",
    ),
    "localProxies": MessageLookupByLibrary.simpleMessage("Локальные прокси"),
    "locationPermission": MessageLookupByLibrary.simpleMessage(
      "Разрешение на геолокацию",
    ),
    "locationPermissionDeniedMessage": MessageLookupByLibrary.simpleMessage(
      "Разрешение на геолокацию отклонено, поэтому невозможно получить имя текущей сети Wi-Fi. Включите разрешение на геолокацию вручную в системных настройках.",
    ),
    "locationPermissionDesc": MessageLookupByLibrary.simpleMessage(
      "По требованию системы для получения имени сети Wi-Fi необходимо разрешение на геолокацию. На Android выберите «Разрешить всегда», иначе имя сети Wi-Fi нельзя получить, пока приложение в фоне.",
    ),
    "locationPermissionGuide": m48,
    "locationPermissionRequired": MessageLookupByLibrary.simpleMessage(
      "Требуется разрешение на геолокацию",
    ),
    "logLevel": MessageLookupByLibrary.simpleMessage("Уровень логов"),
    "logcat": MessageLookupByLibrary.simpleMessage("Захват логов"),
    "logcatDesc": MessageLookupByLibrary.simpleMessage(
      "Если захват логов выключен, раздел логов скрыт.",
    ),
    "logs": MessageLookupByLibrary.simpleMessage("Логи"),
    "logsAndDiagnostics": MessageLookupByLibrary.simpleMessage(
      "Логи и диагностика",
    ),
    "logsTest": MessageLookupByLibrary.simpleMessage("Тест логов"),
    "loopback": MessageLookupByLibrary.simpleMessage(
      "Снятие ограничения loopback для UWP",
    ),
    "loose": MessageLookupByLibrary.simpleMessage("Свободный"),
    "managedByProvider": MessageLookupByLibrary.simpleMessage(
      "Управляет провайдер",
    ),
    "managedByProviderTip": MessageLookupByLibrary.simpleMessage(
      "Это значение приходит из подписки. Если изменить его самому, обновления подписки перестанут его трогать. Вернуть настройку провайдера можно правой кнопкой или долгим нажатием по строке.",
    ),
    "managedByYou": MessageLookupByLibrary.simpleMessage("Управляете вы"),
    "managedSettingsHint": MessageLookupByLibrary.simpleMessage(
      "Приглушённые параметры с закрытым замком задаёт подписка. Нажмите на параметр, чтобы изменить его самому.",
    ),
    "managedSettingsOwnedHint": MessageLookupByLibrary.simpleMessage(
      "Открытым замком отмечены параметры, которые вы забрали себе; вернуть настройку провайдера можно правой кнопкой или долгим нажатием.",
    ),
    "matchCase": MessageLookupByLibrary.simpleMessage("Учитывать регистр"),
    "matchSourceIp": MessageLookupByLibrary.simpleMessage(
      "Сопоставлять IP источника",
    ),
    "matchTarget": MessageLookupByLibrary.simpleMessage("MATCH-TARGET"),
    "maxFailedTimes": MessageLookupByLibrary.simpleMessage(
      "Макс. число ошибок",
    ),
    "maxLengthTip": m49,
    "maximize": MessageLookupByLibrary.simpleMessage("Развернуть"),
    "memoryAppResident": MessageLookupByLibrary.simpleMessage(
      "Резидентная память",
    ),
    "memoryAppShared": MessageLookupByLibrary.simpleMessage(
      "Приложение и общая",
    ),
    "memoryCoreHeapIdle": MessageLookupByLibrary.simpleMessage(
      "Свободная куча",
    ),
    "memoryCoreHeapInuse": MessageLookupByLibrary.simpleMessage(
      "Используемая куча",
    ),
    "memoryCoreNotRunning": MessageLookupByLibrary.simpleMessage(
      "Ядро не запущено",
    ),
    "memoryCoreRuntime": MessageLookupByLibrary.simpleMessage(
      "Накладные расходы среды",
    ),
    "memoryCoreStack": MessageLookupByLibrary.simpleMessage("Стеки горутин"),
    "memoryEstimateDesc": MessageLookupByLibrary.simpleMessage(
      "Оценка по резидентной памяти процессов; может отличаться от данных системы.",
    ),
    "memoryEstimateSharedDesc": MessageLookupByLibrary.simpleMessage(
      "Ядро работает в процессе приложения. Его доля оценивается по статистике среды выполнения, остальное относится к приложению и общей памяти.",
    ),
    "memoryInfo": MessageLookupByLibrary.simpleMessage("Память"),
    "memoryInfoDesc": MessageLookupByLibrary.simpleMessage(
      "Память приложения и ядра",
    ),
    "memoryReleased": MessageLookupByLibrary.simpleMessage(
      "Память освобождена",
    ),
    "memoryReleasedSize": m50,
    "menuBarMode": MessageLookupByLibrary.simpleMessage(
      "Прикрепить к строке меню",
    ),
    "menuBarModeDesc": MessageLookupByLibrary.simpleMessage(
      "Приложение живёт в строке меню: окно открывается по клику на иконку, значка в Dock нет. Зелёная кнопка окна тоже прикрепляет.",
    ),
    "messageTest": MessageLookupByLibrary.simpleMessage("Тест сообщения"),
    "messageTestTip": MessageLookupByLibrary.simpleMessage("Это сообщение."),
    "minimize": MessageLookupByLibrary.simpleMessage("Свернуть"),
    "minimizeOnExit": MessageLookupByLibrary.simpleMessage(
      "Сворачивать при выходе",
    ),
    "minutes": MessageLookupByLibrary.simpleMessage("мин"),
    "minutesAgo": m51,
    "minutesAgoShort": m52,
    "mixedPort": MessageLookupByLibrary.simpleMessage("Смешанный порт"),
    "mode": MessageLookupByLibrary.simpleMessage("Режим"),
    "modeNetwork": MessageLookupByLibrary.simpleMessage("Сеть порталов"),
    "modeSimple": MessageLookupByLibrary.simpleMessage("Простой режим"),
    "monochromeIcon": MessageLookupByLibrary.simpleMessage(
      "Монохромный значок",
    ),
    "monochromeScheme": MessageLookupByLibrary.simpleMessage("Монохром"),
    "monthsAgo": m53,
    "monthsAgoShort": m54,
    "more": MessageLookupByLibrary.simpleMessage("Ещё"),
    "name": MessageLookupByLibrary.simpleMessage("Название"),
    "navigationBarStyle": MessageLookupByLibrary.simpleMessage("Нижняя панель"),
    "network": MessageLookupByLibrary.simpleMessage("Сеть"),
    "networkAccessDeniedError": m55,
    "networkBadResponseError": m56,
    "networkCancelledError": MessageLookupByLibrary.simpleMessage(
      "Запрос отменён",
    ),
    "networkConnectionError": MessageLookupByLibrary.simpleMessage(
      "Не удалось подключиться к серверу. Проверьте подключение к сети или настройки прокси",
    ),
    "networkHostLookupError": MessageLookupByLibrary.simpleMessage(
      "Не удалось определить адрес сервера. Проверьте правильность URL и работу DNS",
    ),
    "networkName": MessageLookupByLibrary.simpleMessage("Имя сети"),
    "networkNotFoundError": m57,
    "networkRateLimitedError": MessageLookupByLibrary.simpleMessage(
      "Слишком много запросов (HTTP 429). Подождите немного и повторите попытку",
    ),
    "networkRequestFailed": m58,
    "networkSecret": MessageLookupByLibrary.simpleMessage("Секрет сети"),
    "networkServerError": m59,
    "networkSpeed": MessageLookupByLibrary.simpleMessage("Скорость сети"),
    "networkSubscriptionNeeded": MessageLookupByLibrary.simpleMessage(
      "Для сплит-туннелей нужна подписка с поддержкой «Сети порталов». Такую подписку можно оформить у нас.",
    ),
    "networkTakeover": MessageLookupByLibrary.simpleMessage("Перехват трафика"),
    "networkTimeoutError": MessageLookupByLibrary.simpleMessage(
      "Время ожидания запроса истекло. Проверьте сеть или прокси и повторите попытку",
    ),
    "networkTlsError": MessageLookupByLibrary.simpleMessage(
      "Не удалось установить защищённое соединение. Сертификат сервера может быть недействителен, или соединение перехватывается",
    ),
    "networkType": MessageLookupByLibrary.simpleMessage("Тип сети"),
    "newProxyChain": MessageLookupByLibrary.simpleMessage("Новая цепочка"),
    "nextMatch": MessageLookupByLibrary.simpleMessage("Следующее совпадение"),
    "nextServer": MessageLookupByLibrary.simpleMessage("Следующий сервер"),
    "no": MessageLookupByLibrary.simpleMessage("Нет"),
    "noData": MessageLookupByLibrary.simpleMessage("Нет данных"),
    "noInfo": MessageLookupByLibrary.simpleMessage("Нет информации"),
    "noLogsToday": MessageLookupByLibrary.simpleMessage("За сегодня логов нет"),
    "noNetwork": MessageLookupByLibrary.simpleMessage("Нет сети"),
    "noNetworkApp": MessageLookupByLibrary.simpleMessage("Приложения без сети"),
    "noResolveHostname": MessageLookupByLibrary.simpleMessage(
      "Не резолвить имя хоста",
    ),
    "noSearchResults": MessageLookupByLibrary.simpleMessage(
      "Ничего не найдено",
    ),
    "nodes": MessageLookupByLibrary.simpleMessage("Узлы"),
    "nonTextProviderFile": MessageLookupByLibrary.simpleMessage(
      "Этот внешний ресурс не является текстовым файлом",
    ),
    "none": MessageLookupByLibrary.simpleMessage("Нет"),
    "notSelectedTip": MessageLookupByLibrary.simpleMessage(
      "В этой группе порталов нельзя выбрать вручную",
    ),
    "ntpInterval": MessageLookupByLibrary.simpleMessage(
      "Интервал синхронизации (минуты)",
    ),
    "ntpStatusDesc": MessageLookupByLibrary.simpleMessage(
      "NTP берёт время с NTP-сервера, а не из системных часов.",
    ),
    "nullProfileDesc": MessageLookupByLibrary.simpleMessage(
      "Добавьте подписку, чтобы начать",
    ),
    "nullTip": m60,
    "numberRangeTip": m61,
    "numberTip": m62,
    "obfs": MessageLookupByLibrary.simpleMessage("Обфускация"),
    "obfsHost": MessageLookupByLibrary.simpleMessage("Хост обфускации"),
    "obfsMode": MessageLookupByLibrary.simpleMessage("Режим обфускации"),
    "obfsParam": MessageLookupByLibrary.simpleMessage("Параметр обфускации"),
    "obfsPassword": MessageLookupByLibrary.simpleMessage("Пароль обфускации"),
    "onDemand": MessageLookupByLibrary.simpleMessage("По условию"),
    "onDemandDesc": MessageLookupByLibrary.simpleMessage(
      "«По условию» приостанавливает прокси в исключённых сетях Wi-Fi.",
    ),
    "oneline": MessageLookupByLibrary.simpleMessage("Однострочный"),
    "onlyStatisticsProxy": MessageLookupByLibrary.simpleMessage(
      "Учитывать только трафик прокси",
    ),
    "openLogsFolder": MessageLookupByLibrary.simpleMessage(
      "Открыть папку с логами",
    ),
    "openPortal": MessageLookupByLibrary.simpleMessage("Открыть портал"),
    "openSettings": MessageLookupByLibrary.simpleMessage("Открыть настройки"),
    "openVpnSettings": MessageLookupByLibrary.simpleMessage(
      "Открыть настройки VPN",
    ),
    "optional": MessageLookupByLibrary.simpleMessage("Необязательно"),
    "options": MessageLookupByLibrary.simpleMessage("Опции"),
    "originalRepository": MessageLookupByLibrary.simpleMessage(
      "Оригинальный репозиторий",
    ),
    "other": MessageLookupByLibrary.simpleMessage("Другое"),
    "outbound": MessageLookupByLibrary.simpleMessage("Исходящие"),
    "outboundExit": MessageLookupByLibrary.simpleMessage("Выход"),
    "outboundIp": MessageLookupByLibrary.simpleMessage("Исходящий IP"),
    "outboundMode": MessageLookupByLibrary.simpleMessage(
      "Режим исходящего трафика",
    ),
    "overrideDestination": MessageLookupByLibrary.simpleMessage(
      "Подменять адрес назначения",
    ),
    "overrideDestinationDesc": MessageLookupByLibrary.simpleMessage(
      "«Подменять адрес назначения» подключается к обнаруженному домену вместо исходного адреса.",
    ),
    "overrideEntries": MessageLookupByLibrary.simpleMessage(
      "Переопределяемые параметры",
    ),
    "pairingCountdown": MessageLookupByLibrary.simpleMessage("Новый код через"),
    "pairingExpired": MessageLookupByLibrary.simpleMessage(
      "Срок действия кода истёк. Ждём новый код…",
    ),
    "pairingFailed": MessageLookupByLibrary.simpleMessage(
      "Не удалось передать подписку. Проверьте Wi-Fi и отсканируйте новый код.",
    ),
    "pairingReceive": MessageLookupByLibrary.simpleMessage("Получить подписку"),
    "pairingReceiveHint": MessageLookupByLibrary.simpleMessage(
      "Отсканируйте смартфоном, на котором есть подписка",
    ),
    "pairingReceiveNote": MessageLookupByLibrary.simpleMessage(
      "Подключитесь к одной доверенной сети Wi-Fi. Код обновляется автоматически каждые 5 минут.",
    ),
    "pairingReceived": MessageLookupByLibrary.simpleMessage(
      "Подписка добавлена",
    ),
    "pairingRenew": MessageLookupByLibrary.simpleMessage("Новый QR-код"),
    "pairingScan": MessageLookupByLibrary.simpleMessage("Сканировать QR-код"),
    "pairingScanHint": MessageLookupByLibrary.simpleMessage(
      "Сканируйте QR-код подписки или код спаривания устройства.",
    ),
    "pairingSendHint": m63,
    "pairingSendTitle": MessageLookupByLibrary.simpleMessage(
      "Отправить подписку",
    ),
    "pairingSent": MessageLookupByLibrary.simpleMessage("Подписка отправлена"),
    "parsePureIp": MessageLookupByLibrary.simpleMessage(
      "Анализировать соединения по IP",
    ),
    "parsePureIpDesc": MessageLookupByLibrary.simpleMessage(
      "«Анализировать соединения по IP» разбирает соединения, у которых известен только IP-адрес.",
    ),
    "password": MessageLookupByLibrary.simpleMessage("Пароль"),
    "paste": MessageLookupByLibrary.simpleMessage("Вставить"),
    "peers": MessageLookupByLibrary.simpleMessage("Пиры"),
    "pickFromAlbum": MessageLookupByLibrary.simpleMessage("Выбрать из галереи"),
    "pinWindow": MessageLookupByLibrary.simpleMessage(
      "Закрепить поверх всех окон",
    ),
    "pingAlternativeWarning": MessageLookupByLibrary.simpleMessage(
      "Способ не родной для ядра. Красивые цифры не значат, что интернет будет быстрым: пинг показывает, как быстро возвращается контрольный пакет, а пропускная способность канала — сколько пакетов он пропускает — измеряется только на практике. Часто до более далёкого сервера канал бывает шире.",
    ),
    "pingBeautiful": MessageLookupByLibrary.simpleMessage("Красивый"),
    "pingBeautifulDescription": MessageLookupByLibrary.simpleMessage(
      "В этом режиме замеряется задержка вне туннеля: прямое TCP-соединение и ICMP-эхо. Если ответили оба — показывается среднее (TCP + ICMP) / 2.",
    ),
    "pingNormal": MessageLookupByLibrary.simpleMessage("Обычный"),
    "pingNormalDescription": MessageLookupByLibrary.simpleMessage(
      "Замеряет HTTP-ответ через узел Xray, без TLS к тестовому сайту. Ядро сохраняет транспорт и мультиплексирование узла.",
    ),
    "pingTrue": MessageLookupByLibrary.simpleMessage("Истинный"),
    "pingTrueDescription": MessageLookupByLibrary.simpleMessage(
      "Истинный — родной замер самого ядра: запрос целиком через туннель, так интернет и будет работать при включённом подключении.",
    ),
    "pleaseBindWebDAV": MessageLookupByLibrary.simpleMessage(
      "Привяжите WebDAV",
    ),
    "pleaseEnterScriptName": MessageLookupByLibrary.simpleMessage(
      "Введите название скрипта",
    ),
    "pleaseUploadValidQrcode": MessageLookupByLibrary.simpleMessage(
      "Загрузите корректный QR-код",
    ),
    "plugin": MessageLookupByLibrary.simpleMessage("Плагин"),
    "pluginCipher": MessageLookupByLibrary.simpleMessage("Шифр плагина"),
    "pluginHost": MessageLookupByLibrary.simpleMessage("Хост плагина"),
    "pluginMode": MessageLookupByLibrary.simpleMessage("Режим плагина"),
    "pluginPassword": MessageLookupByLibrary.simpleMessage("Пароль плагина"),
    "pluginPath": MessageLookupByLibrary.simpleMessage("Путь плагина"),
    "pluginUsername": MessageLookupByLibrary.simpleMessage(
      "Имя пользователя плагина",
    ),
    "port": MessageLookupByLibrary.simpleMessage("Порт"),
    "portConflictTip": MessageLookupByLibrary.simpleMessage(
      "Введите другой порт",
    ),
    "portHopping": MessageLookupByLibrary.simpleMessage("Перескок портов"),
    "portTip": m64,
    "portValue": m65,
    "portalAutoExcludeHint": MessageLookupByLibrary.simpleMessage(
      "Исключите сервера из конкурса за первое место. Например, если в вашей подписке есть РФ-сервер, его стоит исключить, чтобы он не выбирался автоматически, даже если у него будет самая низкая задержка.",
    ),
    "portalAutoExcludeOk": MessageLookupByLibrary.simpleMessage("ОК"),
    "portalAutoFastest": MessageLookupByLibrary.simpleMessage(
      "Авто\nбыстрейший",
    ),
    "portalBypassFilter": MessageLookupByLibrary.simpleMessage(
      "Напрямую, мимо портала",
    ),
    "portalCheckIp": MessageLookupByLibrary.simpleMessage("Проверять свой IP"),
    "portalCheckIpDesc": MessageLookupByLibrary.simpleMessage(
      "Запрашивать внешний IP на api.ipify.org и показывать его в записи портала. По умолчанию выключено: это сторонний запрос каждые 30 с.",
    ),
    "portalConnectionsMore": m66,
    "portalDirectHub": MessageLookupByLibrary.simpleMessage("Прямо"),
    "portalDisconnecting": MessageLookupByLibrary.simpleMessage("Отключение…"),
    "portalModeProfileMissing": MessageLookupByLibrary.simpleMessage(
      "Для этого режима не назначен профиль. Перейти к списку подписок?",
    ),
    "portalModeProfileMissingAssign": MessageLookupByLibrary.simpleMessage(
      "назначить",
    ),
    "portalModeProfileMissingCancel": MessageLookupByLibrary.simpleMessage(
      "отмена",
    ),
    "portalModeUnavailable": m67,
    "portalModesUnavailable": m68,
    "portalNoConnectionData": MessageLookupByLibrary.simpleMessage(
      "Данных о подключениях ещё нет",
    ),
    "portalNoCurrentConnections": MessageLookupByLibrary.simpleMessage(
      "Нет текущих подключений",
    ),
    "portalNoNodes": MessageLookupByLibrary.simpleMessage(
      "эта подписка не содержит серверов для простого портала",
    ),
    "portalNoRules": MessageLookupByLibrary.simpleMessage(
      "эта подписка не содержит правил для сети порталов",
    ),
    "portalNotResponding": MessageLookupByLibrary.simpleMessage(
      "Портал не отвечает",
    ),
    "portalOff": MessageLookupByLibrary.simpleMessage("Портал погашен"),
    "portalRestoreFilter": MessageLookupByLibrary.simpleMessage(
      "Вернуть в портал",
    ),
    "portalRules": MessageLookupByLibrary.simpleMessage("Правила"),
    "portalSimpleIntro": MessageLookupByLibrary.simpleMessage(
      "🙋🏼‍♂️ Привет! Ты в Простом режиме.\n\nЗдесь работает X-Ray: он поддерживает больше способов обхода блокировок. Но выбирать отдельную страну для каждого сервиса можно только в «Сети порталов».\n\n⚡️ Удержи молнию — настрой, как часто и каким способом проверять задержку.\n✨ Удержи «Авто быстрейший» — исключи серверы из автоматического выбора. Вручную они останутся доступны.\n\nПопробуй открыть оба меню.",
    ),
    "portalStartFailed": m69,
    "portalStrikes": m70,
    "portalSwitchFailed": m71,
    "portalTelemetry": MessageLookupByLibrary.simpleMessage(
      "Диагностический лог портала",
    ),
    "portalTelemetryDesc": MessageLookupByLibrary.simpleMessage(
      "Писать portal-status.log, portal-transitions.log и xray.log для разбора по adb. По умолчанию выключено: heartbeat статуса просыпается и пишет каждые 5 с.",
    ),
    "ports": MessageLookupByLibrary.simpleMessage("Порты"),
    "preChannelTip": MessageLookupByLibrary.simpleMessage(
      "Это предварительная версия, она стоит отдельным приложением и не видит профили Portal. Чтобы перенести их, сделайте резервную копию в Portal в разделе «Резервное копирование и восстановление» и восстановите её здесь, или добавьте подписки заново по ссылке.",
    ),
    "preChannelTipTitle": MessageLookupByLibrary.simpleMessage("Portal Pre"),
    "preSharedKey": MessageLookupByLibrary.simpleMessage("Общий ключ"),
    "preferred": MessageLookupByLibrary.simpleMessage("Предпочтительный"),
    "prerequisites": MessageLookupByLibrary.simpleMessage(
      "Предварительные условия",
    ),
    "presetRegionChina": MessageLookupByLibrary.simpleMessage("Китай"),
    "presetRegionEu": MessageLookupByLibrary.simpleMessage("ЕС"),
    "presetRegionRussia": MessageLookupByLibrary.simpleMessage("Россия"),
    "presetRegionUs": MessageLookupByLibrary.simpleMessage("США"),
    "pressKeyboard": MessageLookupByLibrary.simpleMessage(
      "Нажмите сочетание клавиш",
    ),
    "preview": MessageLookupByLibrary.simpleMessage("Предпросмотр"),
    "previousMatch": MessageLookupByLibrary.simpleMessage(
      "Предыдущее совпадение",
    ),
    "privateKey": MessageLookupByLibrary.simpleMessage("Закрытый ключ"),
    "privateKeyPassphrase": MessageLookupByLibrary.simpleMessage(
      "Пароль закрытого ключа",
    ),
    "process": MessageLookupByLibrary.simpleMessage("Процесс"),
    "profile": MessageLookupByLibrary.simpleMessage("Подписка"),
    "profileAddedTip": m72,
    "profileAutoUpdateIntervalInvalidValidationDesc":
        MessageLookupByLibrary.simpleMessage("Введите корректный интервал"),
    "profileAutoUpdateIntervalNullValidationDesc":
        MessageLookupByLibrary.simpleMessage("Введите интервал автообновления"),
    "profileDaysFigure": m73,
    "profileDetails": MessageLookupByLibrary.simpleMessage("Подробнее"),
    "profileExpired": MessageLookupByLibrary.simpleMessage("Истекла"),
    "profileHasUpdate": MessageLookupByLibrary.simpleMessage(
      "Подписка изменена. Отключить автообновление?",
    ),
    "profileHoursFigure": m74,
    "profileLeftOfTotal": m75,
    "profileMinutesFigure": m76,
    "profileNameNullValidationDesc": MessageLookupByLibrary.simpleMessage(
      "Введите название подписки",
    ),
    "profileNoExpiry": MessageLookupByLibrary.simpleMessage("Бессрочно"),
    "profileSettingsDesc": MessageLookupByLibrary.simpleMessage(
      "Действует только для этого профиля; не добавленные параметры используют значения по умолчанию.",
    ),
    "profileTrafficUnlimited": MessageLookupByLibrary.simpleMessage("Безлимит"),
    "profileTunSettingsDesc": MessageLookupByLibrary.simpleMessage(
      "Действует только для этого профиля и имеет приоритет над переопределяемыми параметрами TUN в настройках сети.",
    ),
    "profileTypeCustom": MessageLookupByLibrary.simpleMessage("Свой"),
    "profileTypeFile": MessageLookupByLibrary.simpleMessage("Файл"),
    "profileTypeSubscription": MessageLookupByLibrary.simpleMessage("Подписка"),
    "profileUntil": m77,
    "profileUrlInvalidValidationDesc": MessageLookupByLibrary.simpleMessage(
      "Введите корректный URL подписки",
    ),
    "profileUrlNullValidationDesc": MessageLookupByLibrary.simpleMessage(
      "Введите URL подписки",
    ),
    "profiles": MessageLookupByLibrary.simpleMessage("Подписки"),
    "profilesSort": MessageLookupByLibrary.simpleMessage("Сортировка профилей"),
    "project": MessageLookupByLibrary.simpleMessage("Проект"),
    "protocol": MessageLookupByLibrary.simpleMessage("Протокол"),
    "protocolParam": MessageLookupByLibrary.simpleMessage("Параметр протокола"),
    "protocolVersion": MessageLookupByLibrary.simpleMessage("Версия протокола"),
    "providerInUse": m78,
    "providerReplacedTip": MessageLookupByLibrary.simpleMessage(
      "Этот провайдер был заменён, пока вы его редактировали. Откройте его снова, чтобы изменить текущий.",
    ),
    "providerUrlTip": MessageLookupByLibrary.simpleMessage(
      "Поддерживаются только удалённые ресурсы",
    ),
    "providers": MessageLookupByLibrary.simpleMessage("Внешние ресурсы"),
    "proxies": MessageLookupByLibrary.simpleMessage("Порталы"),
    "proxiesCount": m79,
    "proxiesProfileLabel": m80,
    "proxiesRemovedTip": m81,
    "proxiesReplacedTip": m82,
    "proxyChain": MessageLookupByLibrary.simpleMessage("Цепочка"),
    "proxyChainDevice": MessageLookupByLibrary.simpleMessage("Устройство"),
    "proxyChainEntry": MessageLookupByLibrary.simpleMessage("Вход"),
    "proxyChainExit": MessageLookupByLibrary.simpleMessage("Выход"),
    "proxyChainHopsDesc": MessageLookupByLibrary.simpleMessage(
      "Устройство подключается ко входу, а в интернет трафик выходит через выход.",
    ),
    "proxyChainIncomplete": MessageLookupByLibrary.simpleMessage(
      "Укажите имя и выберите все звенья",
    ),
    "proxyChainInternet": MessageLookupByLibrary.simpleMessage("Интернет"),
    "proxyChainIsMatchTarget": m83,
    "proxyChainIsRuleTarget": m84,
    "proxyChainMiddle": MessageLookupByLibrary.simpleMessage("Середина"),
    "proxyChainMissingHop": m85,
    "proxyChainNameTaken": m86,
    "proxyChainProviderHop": m87,
    "proxyChainRepeatedHop": MessageLookupByLibrary.simpleMessage(
      "Одно звено выбрано дважды",
    ),
    "proxyChainUnchainableHop": m88,
    "proxyChainUnreadableFilter": m89,
    "proxyChains": MessageLookupByLibrary.simpleMessage("Цепочка прокси"),
    "proxyChainsDesc": MessageLookupByLibrary.simpleMessage(
      "Трафик проходит звенья по порядку, сайты видят только выход. Цепочки хранятся на этом устройстве и пока не попадают в резервную копию.",
    ),
    "proxyChainsTitle": MessageLookupByLibrary.simpleMessage("Цепочки"),
    "proxyGroup": MessageLookupByLibrary.simpleMessage("Группа прокси"),
    "proxyGroupEmpty": MessageLookupByLibrary.simpleMessage(
      "Группа прокси пуста",
    ),
    "proxyGroupInUse": m90,
    "proxyGroupsAfterStart": MessageLookupByLibrary.simpleMessage(
      "Группы появятся здесь после запуска ядра",
    ),
    "proxyGroupsCount": m91,
    "proxyProviders": MessageLookupByLibrary.simpleMessage("Провайдеры прокси"),
    "proxyType": MessageLookupByLibrary.simpleMessage("Тип прокси"),
    "pruneCache": MessageLookupByLibrary.simpleMessage("Очистить кэш"),
    "publicKey": MessageLookupByLibrary.simpleMessage("Открытый ключ"),
    "pureBlack": MessageLookupByLibrary.simpleMessage("Чисто чёрный"),
    "pureBlackMode": MessageLookupByLibrary.simpleMessage("Чисто чёрный режим"),
    "qrcode": MessageLookupByLibrary.simpleMessage("QR-код"),
    "qrcodeDesc": MessageLookupByLibrary.simpleMessage(
      "Сканируйте QR-код, чтобы получить подписку",
    ),
    "qrcodeTooLongTip": MessageLookupByLibrary.simpleMessage(
      "Ссылка слишком длинная для QR-кода. Используйте «Копировать ссылку».",
    ),
    "quickActions": MessageLookupByLibrary.simpleMessage("Быстрые действия"),
    "quickEdit": MessageLookupByLibrary.simpleMessage("Быстрое редактирование"),
    "quickSettingsGuideAdd": MessageLookupByLibrary.simpleMessage(
      "Перетащите П наверх",
    ),
    "quickSettingsGuideDeviceNote": MessageLookupByLibrary.simpleMessage(
      "Точные шаги зависят от модели телефона.",
    ),
    "quickSettingsGuidePencil": MessageLookupByLibrary.simpleMessage(
      "Нажмите карандаш",
    ),
    "quickSettingsGuidePull": MessageLookupByLibrary.simpleMessage(
      "Откройте шторку",
    ),
    "quickSettingsGuideScroll": MessageLookupByLibrary.simpleMessage(
      "Прокрутите вниз",
    ),
    "recentRequests": MessageLookupByLibrary.simpleMessage("Последние запросы"),
    "recommendedIcons": MessageLookupByLibrary.simpleMessage("Рекомендуемые"),
    "recordType": MessageLookupByLibrary.simpleMessage("Тип записи"),
    "redirPort": MessageLookupByLibrary.simpleMessage("Порт Redir"),
    "redo": MessageLookupByLibrary.simpleMessage("Повторить"),
    "regex": MessageLookupByLibrary.simpleMessage("Регулярное выражение"),
    "releaseMemory": MessageLookupByLibrary.simpleMessage("Освободить память"),
    "releaseMemoryFailed": MessageLookupByLibrary.simpleMessage(
      "Не удалось освободить память",
    ),
    "remote": MessageLookupByLibrary.simpleMessage("Удалённо"),
    "remoteDestination": MessageLookupByLibrary.simpleMessage(
      "Удалённое назначение",
    ),
    "remoteDnsResolve": MessageLookupByLibrary.simpleMessage(
      "Удалённое разрешение DNS",
    ),
    "remove": MessageLookupByLibrary.simpleMessage("Убрать"),
    "rename": MessageLookupByLibrary.simpleMessage("Переименовать"),
    "renew": MessageLookupByLibrary.simpleMessage("Продлить"),
    "replace": MessageLookupByLibrary.simpleMessage("Заменить"),
    "replaceAll": MessageLookupByLibrary.simpleMessage("Заменить все"),
    "request": MessageLookupByLibrary.simpleMessage("Запрос"),
    "requestHeaders": MessageLookupByLibrary.simpleMessage("Заголовки запроса"),
    "requests": MessageLookupByLibrary.simpleMessage("Запросы"),
    "requestsAndUpdates": MessageLookupByLibrary.simpleMessage(
      "Запросы и обновления",
    ),
    "required": MessageLookupByLibrary.simpleMessage("Обязательно"),
    "reset": MessageLookupByLibrary.simpleMessage("Сброс"),
    "resetApp": MessageLookupByLibrary.simpleMessage("Сброс приложения"),
    "resetAppTip": MessageLookupByLibrary.simpleMessage(
      "Будут удалены все подписки, настройки и рабочая папка приложения, после чего приложение закроется. Продолжить?",
    ),
    "resetPageChangesTip": MessageLookupByLibrary.simpleMessage(
      "На этой странице есть изменения. Сбросить их?",
    ),
    "resetTip": MessageLookupByLibrary.simpleMessage("Выполнить сброс?"),
    "resourceUpdateInterval": MessageLookupByLibrary.simpleMessage(
      "Интервал автообновления",
    ),
    "resourceUpdateIntervalTip": MessageLookupByLibrary.simpleMessage(
      "Интервал автообновления должен быть больше 0",
    ),
    "resources": MessageLookupByLibrary.simpleMessage("Ресурсы"),
    "respectRules": MessageLookupByLibrary.simpleMessage("Соблюдать правила"),
    "respectRulesDesc": MessageLookupByLibrary.simpleMessage(
      "«Соблюдать правила» направляет DNS-соединения по правилам; нужен Proxy Server Nameserver.",
    ),
    "responseCode": MessageLookupByLibrary.simpleMessage("Код ответа"),
    "restart": MessageLookupByLibrary.simpleMessage("Перезапустить"),
    "restartCoreTip": MessageLookupByLibrary.simpleMessage(
      "Перезапустить ядро?",
    ),
    "restore": MessageLookupByLibrary.simpleMessage("Восстановить"),
    "restoreAllData": MessageLookupByLibrary.simpleMessage(
      "Восстановить все данные",
    ),
    "restoreOnlyConfig": MessageLookupByLibrary.simpleMessage(
      "Восстановить только профили",
    ),
    "restoreStrategy": MessageLookupByLibrary.simpleMessage(
      "Стратегия восстановления",
    ),
    "restoreStrategyCompatible": MessageLookupByLibrary.simpleMessage(
      "Совместимость",
    ),
    "restoreStrategyOverride": MessageLookupByLibrary.simpleMessage(
      "Перезапись",
    ),
    "restoreSuccess": MessageLookupByLibrary.simpleMessage(
      "Восстановление выполнено",
    ),
    "result": MessageLookupByLibrary.simpleMessage("Результат"),
    "retry": MessageLookupByLibrary.simpleMessage("Повторить"),
    "returnAllToProvider": MessageLookupByLibrary.simpleMessage(
      "Вернуть настройки провайдера",
    ),
    "returnAllToProviderTip": MessageLookupByLibrary.simpleMessage(
      "Все параметры, которые вы меняли сами, снова будут браться из подписки.",
    ),
    "returnToProvider": MessageLookupByLibrary.simpleMessage(
      "Вернуть настройку провайдера",
    ),
    "routeAddress": MessageLookupByLibrary.simpleMessage("Адреса маршрутов"),
    "routeExcludeAddress": MessageLookupByLibrary.simpleMessage(
      "Исключённые адреса маршрутов",
    ),
    "routingMark": MessageLookupByLibrary.simpleMessage("Метка маршрутизации"),
    "ru": MessageLookupByLibrary.simpleMessage("Русский"),
    "rule": MessageLookupByLibrary.simpleMessage("Правило"),
    "ruleActionAndDesc": MessageLookupByLibrary.simpleMessage(
      "Логическое правило AND",
    ),
    "ruleActionDomainDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить полный домен",
    ),
    "ruleActionDomainKeywordDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить ключевое слово в домене",
    ),
    "ruleActionDomainRegexDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить по регулярному выражению домена",
    ),
    "ruleActionDomainSuffixDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить суффикс домена",
    ),
    "ruleActionDomainWildcardDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставление по маске; поддерживаются только * и ?",
    ),
    "ruleActionDscpDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить метку DSCP (только для входящих tproxy UDP)",
    ),
    "ruleActionDstPortDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить диапазон портов назначения",
    ),
    "ruleActionGeoipDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить код страны IP-адреса",
    ),
    "ruleActionGeositeDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить домены из Geosite",
    ),
    "ruleActionInNameDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить имя входящего подключения",
    ),
    "ruleActionInPortDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить входящий порт",
    ),
    "ruleActionInTypeDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить тип входящего подключения",
    ),
    "ruleActionInUserDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить имя пользователя входящего подключения; несколько имён разделяются /",
    ),
    "ruleActionIpAsnDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить ASN, которой принадлежит IP",
    ),
    "ruleActionIpCidr6Desc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить диапазон IP-адресов; IP-CIDR6 — просто псевдоним",
    ),
    "ruleActionIpCidrDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить диапазон IP-адресов",
    ),
    "ruleActionIpSuffixDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить диапазон суффиксов IP",
    ),
    "ruleActionMatchDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставляет все запросы, условия не нужны",
    ),
    "ruleActionNetworkDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить TCP или UDP",
    ),
    "ruleActionNotDesc": MessageLookupByLibrary.simpleMessage(
      "Логическое правило NOT",
    ),
    "ruleActionOrDesc": MessageLookupByLibrary.simpleMessage(
      "Логическое правило OR",
    ),
    "ruleActionProcessNameDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить по имени процесса; на Android соответствует имени пакета",
    ),
    "ruleActionProcessNameRegexDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить по регулярному выражению имени процесса; на Android соответствует имени пакета",
    ),
    "ruleActionProcessNameWildcardDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить по маске имени процесса; поддерживаются только * и ?",
    ),
    "ruleActionProcessPathDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить по полному пути процесса",
    ),
    "ruleActionProcessPathRegexDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить по регулярному выражению пути процесса",
    ),
    "ruleActionProcessPathWildcardDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить по маске пути процесса; поддерживаются только * и ?",
    ),
    "ruleActionRematchNameDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить имя повторного сопоставления; несколько имён разделяются /",
    ),
    "ruleActionRuleSetDesc": MessageLookupByLibrary.simpleMessage(
      "Ссылка на набор правил; требуется настроить rule-providers",
    ),
    "ruleActionSrcGeoipDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить код страны IP источника",
    ),
    "ruleActionSrcIpAsnDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить ASN IP источника",
    ),
    "ruleActionSrcIpCidrDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить диапазон IP-адресов источника",
    ),
    "ruleActionSrcIpSuffixDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить диапазон суффиксов IP источника",
    ),
    "ruleActionSrcPortDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить диапазон портов источника",
    ),
    "ruleActionSubRuleDesc": MessageLookupByLibrary.simpleMessage(
      "Переход к подправилу; обратите внимание на скобки",
    ),
    "ruleActionUidDesc": MessageLookupByLibrary.simpleMessage(
      "Сопоставить Linux USER ID",
    ),
    "ruleEmpty": MessageLookupByLibrary.simpleMessage("Правило пусто"),
    "ruleListInvalid": MessageLookupByLibrary.simpleMessage(
      "Правила должны быть YAML-списком, по одному правилу в элементе, например - DOMAIN,example.com,DIRECT",
    ),
    "rulePresetBittorrentDirect": MessageLookupByLibrary.simpleMessage(
      "BitTorrent напрямую",
    ),
    "rulePresetBlockDot": MessageLookupByLibrary.simpleMessage(
      "Блокировать DNS over TLS",
    ),
    "rulePresetBlockLoopback": MessageLookupByLibrary.simpleMessage(
      "Защита от петли прокси",
    ),
    "rulePresetBlockQuic": MessageLookupByLibrary.simpleMessage(
      "Блокировать QUIC",
    ),
    "rulePresetBlockStun": MessageLookupByLibrary.simpleMessage(
      "Блокировать STUN",
    ),
    "rulePresetLanDirect": MessageLookupByLibrary.simpleMessage(
      "Локальная сеть напрямую",
    ),
    "rulePresetSystemServicesDirect": MessageLookupByLibrary.simpleMessage(
      "Apple и Microsoft напрямую",
    ),
    "ruleProviders": MessageLookupByLibrary.simpleMessage("Провайдеры правил"),
    "ruleSet": MessageLookupByLibrary.simpleMessage("Набор правил"),
    "ruleSetEmptyTip": MessageLookupByLibrary.simpleMessage(
      "В наборе правил нет пригодных записей",
    ),
    "ruleSetInvalidTip": MessageLookupByLibrary.simpleMessage(
      "Не удаётся прочитать этот файл mrs",
    ),
    "ruleSetMixedTip": MessageLookupByLibrary.simpleMessage(
      "Набор правил смешивает домены и диапазоны IP, поэтому его тип не определить",
    ),
    "ruleTarget": MessageLookupByLibrary.simpleMessage("Цель правила"),
    "ruleTextInvalid": MessageLookupByLibrary.simpleMessage(
      "Правило должно начинаться с поддерживаемого типа, например DOMAIN,example.com,DIRECT",
    ),
    "rules": MessageLookupByLibrary.simpleMessage("Сеть порталов"),
    "rulesCount": m92,
    "runtimeConfig": MessageLookupByLibrary.simpleMessage(
      "Рабочая конфигурация",
    ),
    "safeModeAppTitle": m93,
    "saturation": MessageLookupByLibrary.simpleMessage("Насыщенность"),
    "save": MessageLookupByLibrary.simpleMessage("Сохранить"),
    "saveChanges": MessageLookupByLibrary.simpleMessage("Сохранить изменения?"),
    "script": MessageLookupByLibrary.simpleMessage("Скрипт"),
    "scriptModeDesc": MessageLookupByLibrary.simpleMessage(
      "Режим скрипта: переписывает весь профиль скриптом расширения",
    ),
    "scrollToSelected": MessageLookupByLibrary.simpleMessage(
      "Прокрутить к выбранному",
    ),
    "search": MessageLookupByLibrary.simpleMessage("Поиск"),
    "seconds": MessageLookupByLibrary.simpleMessage("с"),
    "secondsCount": m94,
    "secretKey": MessageLookupByLibrary.simpleMessage("Ключ"),
    "sectionsInEffect": m95,
    "select": MessageLookupByLibrary.simpleMessage("Выбрать"),
    "selectAll": MessageLookupByLibrary.simpleMessage("Выбрать всё"),
    "selectRuleSet": MessageLookupByLibrary.simpleMessage(
      "Выберите набор правил",
    ),
    "selectSplitStrategy": MessageLookupByLibrary.simpleMessage(
      "Выберите стратегию распределения",
    ),
    "send": MessageLookupByLibrary.simpleMessage("Отправить"),
    "sendDeviceHeaders": MessageLookupByLibrary.simpleMessage(
      "Отправлять HWID",
    ),
    "sendFromPhone": MessageLookupByLibrary.simpleMessage(
      "Отправить с телефона",
    ),
    "sendFromPhoneConfirmTitle": MessageLookupByLibrary.simpleMessage(
      "Импортировать ссылку с телефона?",
    ),
    "sendFromPhoneNoNetwork": MessageLookupByLibrary.simpleMessage(
      "Это устройство не подключено к локальной сети",
    ),
    "sendFromPhonePageHint": MessageLookupByLibrary.simpleMessage(
      "Ссылка на подписку или ссылка на портал",
    ),
    "sendFromPhonePageSent": MessageLookupByLibrary.simpleMessage(
      "Отправлено. Подтвердите импорт на другом устройстве.",
    ),
    "sendFromPhonePageTitle": MessageLookupByLibrary.simpleMessage(
      "Отправить ссылку в Portal",
    ),
    "sendFromPhonePermissionDenied": MessageLookupByLibrary.simpleMessage(
      "Чтобы получить ссылку с телефона, Portal нужно разрешение «Устройства поблизости» для доступа к локальной сети. Включите его в настройках приложения.",
    ),
    "sendFromPhoneTip": MessageLookupByLibrary.simpleMessage(
      "Отсканируйте код камерой телефона и вставьте ссылку на открывшейся странице. Оба устройства должны быть в одной сети. Если страница не открывается на Android 17 и новее, дайте браузеру на телефоне разрешение «Устройства поблизости».",
    ),
    "server": MessageLookupByLibrary.simpleMessage("Портал"),
    "serviceAbnormalCount": m96,
    "serviceAllAvailable": MessageLookupByLibrary.simpleMessage("Все доступны"),
    "serviceAvailable": MessageLookupByLibrary.simpleMessage("Доступен"),
    "serviceBlocked": MessageLookupByLibrary.simpleMessage("Заблокировано"),
    "serviceCheckAll": MessageLookupByLibrary.simpleMessage("Проверить все"),
    "serviceComingSoon": MessageLookupByLibrary.simpleMessage("Скоро появится"),
    "serviceDisallowedIsp": MessageLookupByLibrary.simpleMessage(
      "Провайдер не допускается",
    ),
    "serviceFailed": MessageLookupByLibrary.simpleMessage("Ошибка проверки"),
    "serviceManage": MessageLookupByLibrary.simpleMessage(
      "Управление сервисами",
    ),
    "serviceOriginalsOnly": MessageLookupByLibrary.simpleMessage(
      "Только оригиналы",
    ),
    "servicePending": MessageLookupByLibrary.simpleMessage("Не проверено"),
    "serviceRestricted": MessageLookupByLibrary.simpleMessage(
      "Доступ ограничен",
    ),
    "serviceShownOnDashboard": MessageLookupByLibrary.simpleMessage(
      "Показан на панели",
    ),
    "serviceStatus": MessageLookupByLibrary.simpleMessage("Состояние сервисов"),
    "serviceUnavailable": MessageLookupByLibrary.simpleMessage("Недоступен"),
    "serviceUnsupportedRegion": MessageLookupByLibrary.simpleMessage(
      "Регион не поддерживается",
    ),
    "settingEntries": MessageLookupByLibrary.simpleMessage("параметры"),
    "settings": MessageLookupByLibrary.simpleMessage("Настройки"),
    "settingsCount": m97,
    "shareLinkUnreadable": m98,
    "shareLinksInvalid": MessageLookupByLibrary.simpleMessage(
      "Не удалось прочитать прокси из ссылок",
    ),
    "shareLogs": MessageLookupByLibrary.simpleMessage("Поделиться логами"),
    "shareQrcodeTip": MessageLookupByLibrary.simpleMessage(
      "Отсканируйте в Portal на другом устройстве, чтобы импортировать этот профиль.",
    ),
    "sharingDisable": MessageLookupByLibrary.simpleMessage("Отключить шаринг"),
    "sharingDisableInfo": MessageLookupByLibrary.simpleMessage(
      "Если отключить шаринг, раздача интернета с этого интерфейса прекратится. Portal не включит её обратно.",
    ),
    "sharingPrompt": m99,
    "sharingRemember": MessageLookupByLibrary.simpleMessage(
      "Больше не спрашивать",
    ),
    "sharingRoutes": MessageLookupByLibrary.simpleMessage("Временные маршруты"),
    "sharingRoutesInfo": MessageLookupByLibrary.simpleMessage(
      "Portal добавит для всех приложений временные маршруты к порталам и DNS и удалит их после остановки туннеля.",
    ),
    "sharingTitle": MessageLookupByLibrary.simpleMessage(
      "Общий доступ к интернету",
    ),
    "show": MessageLookupByLibrary.simpleMessage("Показать"),
    "showLess": MessageLookupByLibrary.simpleMessage("Свернуть"),
    "showMore": MessageLookupByLibrary.simpleMessage("Развернуть"),
    "showNotificationStopAction": MessageLookupByLibrary.simpleMessage(
      "Кнопка остановки в уведомлении",
    ),
    "showPassword": MessageLookupByLibrary.simpleMessage("Показать пароль"),
    "sidebarBlurDesc": MessageLookupByLibrary.simpleMessage(
      "Размытие фона показывает рабочий стол за окном сквозь боковую панель.",
    ),
    "silentLaunch": MessageLookupByLibrary.simpleMessage("Тихий запуск"),
    "silentLaunchDesc": MessageLookupByLibrary.simpleMessage(
      "При тихом запуске окно не показывается.",
    ),
    "singleAdd": MessageLookupByLibrary.simpleMessage("По одному"),
    "singleImport": MessageLookupByLibrary.simpleMessage("По одному"),
    "singleShareLinkOnly": MessageLookupByLibrary.simpleMessage(
      "Здесь укажите одну ссылку, несколько можно задать в быстром редактировании списка",
    ),
    "singleValueTip": m100,
    "site": MessageLookupByLibrary.simpleMessage("Сайт"),
    "size": MessageLookupByLibrary.simpleMessage("Размер"),
    "skipCertVerify": MessageLookupByLibrary.simpleMessage(
      "Пропускать проверку сертификата",
    ),
    "skipDomain": MessageLookupByLibrary.simpleMessage("Пропускаемые домены"),
    "skipDomainDesc": MessageLookupByLibrary.simpleMessage(
      "Обнаруженный домен из пропускаемых доменов не используется.",
    ),
    "skipDstAddress": MessageLookupByLibrary.simpleMessage(
      "Пропускаемые адреса назначения",
    ),
    "skipSrcAddress": MessageLookupByLibrary.simpleMessage(
      "Пропускаемые адреса источника",
    ),
    "slide": MessageLookupByLibrary.simpleMessage("Сдвиг"),
    "sliders": MessageLookupByLibrary.simpleMessage("Ползунки"),
    "sniffProtocols": MessageLookupByLibrary.simpleMessage("Протоколы"),
    "sniffer": MessageLookupByLibrary.simpleMessage("Сниффер"),
    "snifferStatusDesc": MessageLookupByLibrary.simpleMessage(
      "Сниффер определяет домен по трафику TLS, HTTP и QUIC, чтобы правила могли его сопоставить.",
    ),
    "socksPort": MessageLookupByLibrary.simpleMessage("Порт SOCKS"),
    "softStyle": MessageLookupByLibrary.simpleMessage("Мягкий"),
    "sort": MessageLookupByLibrary.simpleMessage("Сортировка"),
    "sortAsSubscription": MessageLookupByLibrary.simpleMessage(
      "Как в подписке",
    ),
    "sortByName": MessageLookupByLibrary.simpleMessage("По имени"),
    "sortByPing": MessageLookupByLibrary.simpleMessage("По пингу"),
    "sortTooltip": m101,
    "source": MessageLookupByLibrary.simpleMessage("Источник"),
    "specialProxy": MessageLookupByLibrary.simpleMessage("Специальный прокси"),
    "specialRules": MessageLookupByLibrary.simpleMessage("Специальные правила"),
    "spectrum": MessageLookupByLibrary.simpleMessage("Спектр"),
    "speedKilobytes": m102,
    "speedStatistics": MessageLookupByLibrary.simpleMessage(
      "Статистика скорости",
    ),
    "splitStrategy": MessageLookupByLibrary.simpleMessage(
      "Стратегия распределения",
    ),
    "splitStrategyNotEmpty": MessageLookupByLibrary.simpleMessage(
      "Стратегия распределения не может быть пустой",
    ),
    "ssidsEmpty": MessageLookupByLibrary.simpleMessage("Список SSID пуст"),
    "stableImportRetry": MessageLookupByLibrary.simpleMessage("Повторить"),
    "stableImportSkip": MessageLookupByLibrary.simpleMessage(
      "Продолжить без них",
    ),
    "stableImportTip": MessageLookupByLibrary.simpleMessage(
      "Portal Pre пока не смог забрать профили и настройки Portal. Если Portal запущен, закройте его и повторите.",
    ),
    "stableImportTitle": MessageLookupByLibrary.simpleMessage(
      "Перенос профилей Portal",
    ),
    "stackMode": MessageLookupByLibrary.simpleMessage("Стек TUN"),
    "stackTrace": MessageLookupByLibrary.simpleMessage("Трассировка стека"),
    "standard": MessageLookupByLibrary.simpleMessage("Стандартный"),
    "standardModeDesc": MessageLookupByLibrary.simpleMessage(
      "Стандартный режим: добавляет правила поверх профиля",
    ),
    "start": MessageLookupByLibrary.simpleMessage("Старт"),
    "startFromScratch": MessageLookupByLibrary.simpleMessage("С нуля"),
    "startVpn": MessageLookupByLibrary.simpleMessage("Запуск VPN…"),
    "startVpnNetwork": MessageLookupByLibrary.simpleMessage(
      "VPN запускается с раздельными туннелями",
    ),
    "startVpnSimple": MessageLookupByLibrary.simpleMessage(
      "VPN запускается в простом режиме",
    ),
    "startupAndBackground": MessageLookupByLibrary.simpleMessage(
      "Запуск и фоновая работа",
    ),
    "status": MessageLookupByLibrary.simpleMessage("Статус"),
    "statusDesc": MessageLookupByLibrary.simpleMessage(
      "При отключённом DNS используется системный DNS.",
    ),
    "stop": MessageLookupByLibrary.simpleMessage("Стоп"),
    "stopVpn": MessageLookupByLibrary.simpleMessage("Остановка VPN…"),
    "strategy": MessageLookupByLibrary.simpleMessage("Стратегия"),
    "strictRoute": MessageLookupByLibrary.simpleMessage(
      "Строгая маршрутизация",
    ),
    "strictRouteDesc": MessageLookupByLibrary.simpleMessage(
      "Строгая маршрутизация не даёт трафику вроде DNS обходить TUN, а при выключенном IPv6 блокирует IPv6-соединения этого устройства.",
    ),
    "style": MessageLookupByLibrary.simpleMessage("Стиль"),
    "submit": MessageLookupByLibrary.simpleMessage("Применить"),
    "subscriptionConnectedSuccessfully": MessageLookupByLibrary.simpleMessage(
      "Подключение успешно",
    ),
    "subscriptionExpired": MessageLookupByLibrary.simpleMessage(
      "Ваша подписка истекла",
    ),
    "subscriptionExpiresInDays": m103,
    "subscriptionExpiresInHours": m104,
    "subscriptionExpiresInMinutes": m105,
    "subscriptionExpiresSoon": MessageLookupByLibrary.simpleMessage(
      "Подписка скоро истекает",
    ),
    "subscriptionExpiresToday": MessageLookupByLibrary.simpleMessage(
      "Ваша подписка истекает сегодня",
    ),
    "subscriptionExpiryPaymentWarning": MessageLookupByLibrary.simpleMessage(
      "Если после истечения подписки у вас не будет другого VPN, сайт оплаты может стать недоступен и продлить подписку не получится.",
    ),
    "subscriptionFormatCached": MessageLookupByLibrary.simpleMessage(
      "Запуск ядра с этой версией пока не подтверждён.",
    ),
    "subscriptionFormatCount": m106,
    "subscriptionFormatInvalid": MessageLookupByLibrary.simpleMessage(
      "В сохранённом файле неполный или неподдерживаемый конфиг узла.",
    ),
    "subscriptionFormatLaunched": MessageLookupByLibrary.simpleMessage(
      "Ядро приняло эту версию файла.",
    ),
    "subscriptionFormatMissing": MessageLookupByLibrary.simpleMessage(
      "Сохранённого формата нет.",
    ),
    "subscriptionFormatNoNodes": MessageLookupByLibrary.simpleMessage(
      "В сохранённом файле нет пригодных узлов.",
    ),
    "subscriptionFormatNoRules": MessageLookupByLibrary.simpleMessage(
      "В файле есть серверы, но нет правил для «Сети порталов».",
    ),
    "subscriptionFormatPlaceholder": MessageLookupByLibrary.simpleMessage(
      "Провайдер вернул заглушку App not supported.",
    ),
    "subscriptionFormatStartFailed": MessageLookupByLibrary.simpleMessage(
      "Ядро не запустилось с этой версией. Подробности в журнале.",
    ),
    "subscriptionFormatUnavailable": m107,
    "subscriptionFormatUnsupported": MessageLookupByLibrary.simpleMessage(
      "В файле ссылки на узлы, но нет конфигурации X-Ray, которую клиент умеет запускать.",
    ),
    "subscriptionFormatUnusable": MessageLookupByLibrary.simpleMessage(
      "В сохранённом формате нет рабочих серверов.",
    ),
    "subscriptionInfo": MessageLookupByLibrary.simpleMessage(
      "Информация о подписке",
    ),
    "subscriptionLastConnected": MessageLookupByLibrary.simpleMessage(
      "последнее время подключения",
    ),
    "subscriptionMihomoAbsent": MessageLookupByLibrary.simpleMessage(
      "Mihomo / призрак: формат не отдаётся",
    ),
    "subscriptionMihomoPresent": MessageLookupByLibrary.simpleMessage(
      "Mihomo / призрак: формат есть",
    ),
    "subscriptionNodeConversionWarning": MessageLookupByLibrary.simpleMessage(
      "Конвертируются только серверы. Маршруты, резерв и проверки Xray остаются в Простом режиме — перенести их в Mihomo нельзя.",
    ),
    "subscriptionRestoreFailed": MessageLookupByLibrary.simpleMessage(
      "Не удалось восстановить предыдущую рабочую подписку.",
    ),
    "subscriptionRestoreQuestion": MessageLookupByLibrary.simpleMessage(
      "Восстановить предыдущую рабочую подписку?",
    ),
    "subscriptionRestoreUnavailable": MessageLookupByLibrary.simpleMessage(
      "Нет предыдущей рабочей подписки для восстановления.",
    ),
    "subscriptionRollback": MessageLookupByLibrary.simpleMessage("Откатить"),
    "subscriptionTicketNodes": m108,
    "subscriptionUpdateFailed": MessageLookupByLibrary.simpleMessage(
      "Не удалось обновить подписку. Сохранена последняя принятая конфигурация.",
    ),
    "subscriptionUsageModes": MessageLookupByLibrary.simpleMessage(
      "Использовать подписку для:",
    ),
    "subscriptionXrayAbsent": MessageLookupByLibrary.simpleMessage(
      "Xray: формат не отдаётся",
    ),
    "subscriptionXrayPresent": MessageLookupByLibrary.simpleMessage(
      "Xray: формат есть",
    ),
    "sudoPasswordTitle": MessageLookupByLibrary.simpleMessage(
      "Введите пароль для sudo",
    ),
    "support": MessageLookupByLibrary.simpleMessage("Поддержка"),
    "suspended": MessageLookupByLibrary.simpleMessage("Приостановлено…"),
    "switchProfile": MessageLookupByLibrary.simpleMessage("Сменить профиль"),
    "sync": MessageLookupByLibrary.simpleMessage("Обновить"),
    "system": MessageLookupByLibrary.simpleMessage("Система"),
    "systemApp": MessageLookupByLibrary.simpleMessage("Системные приложения"),
    "systemProxy": MessageLookupByLibrary.simpleMessage("Системный прокси"),
    "tab": MessageLookupByLibrary.simpleMessage("Вкладки"),
    "tabAnimation": MessageLookupByLibrary.simpleMessage("Анимация вкладок"),
    "takeOver": MessageLookupByLibrary.simpleMessage("Изменить"),
    "tapIconToRetry": MessageLookupByLibrary.simpleMessage(
      "Нажмите на значок, чтобы повторить",
    ),
    "tapToAuthorize": MessageLookupByLibrary.simpleMessage(
      "Нажмите, чтобы разрешить",
    ),
    "target": MessageLookupByLibrary.simpleMessage("Цель"),
    "tcpConcurrent": MessageLookupByLibrary.simpleMessage(
      "Параллельные TCP-подключения",
    ),
    "testInterval": MessageLookupByLibrary.simpleMessage(
      "Интервал тестирования",
    ),
    "testShort": MessageLookupByLibrary.simpleMessage("Тест"),
    "testUrl": MessageLookupByLibrary.simpleMessage("URL для теста"),
    "testWhenUsed": MessageLookupByLibrary.simpleMessage(
      "Тестировать при использовании",
    ),
    "textScale": MessageLookupByLibrary.simpleMessage("Масштаб текста"),
    "textScalePreview": MessageLookupByLibrary.simpleMessage(
      "Так будет выглядеть текст в приложении",
    ),
    "theme": MessageLookupByLibrary.simpleMessage("Тема"),
    "themeColor": MessageLookupByLibrary.simpleMessage("Цвет темы"),
    "themeMode": MessageLookupByLibrary.simpleMessage("Оформление"),
    "themeStyle": MessageLookupByLibrary.simpleMessage("Режим темы"),
    "themeStyleDesc": MessageLookupByLibrary.simpleMessage(
      "В FLClashX на главном экране расположена сетка виджетов. В Portal Classic портал круглый, а в Portal Space у него светящаяся рамка и неоновые цвета.",
    ),
    "themeStyleEnhanced": MessageLookupByLibrary.simpleMessage(
      "Portal Classic",
    ),
    "themeStyleOriginal": MessageLookupByLibrary.simpleMessage("FLClashX"),
    "themeStyleSpace": MessageLookupByLibrary.simpleMessage("Portal Space"),
    "ticketBackupHint": MessageLookupByLibrary.simpleMessage(
      "Подключитесь один раз с выбранным конфигом, чтобы система сделала бэкап",
    ),
    "ticketCreated": MessageLookupByLibrary.simpleMessage("Дата создания"),
    "ticketDeviceLimit": MessageLookupByLibrary.simpleMessage(
      "Лимит устройств",
    ),
    "ticketDevices": MessageLookupByLibrary.simpleMessage("Устройства"),
    "ticketEmail": MessageLookupByLibrary.simpleMessage("Электронная почта"),
    "ticketLastBackup": MessageLookupByLibrary.simpleMessage(
      "Последний бэкап:",
    ),
    "ticketLastReset": MessageLookupByLibrary.simpleMessage(
      "Последний сброс трафика",
    ),
    "ticketLifetimeTraffic": MessageLookupByLibrary.simpleMessage(
      "Трафик за всё время",
    ),
    "ticketNoBackup": MessageLookupByLibrary.simpleMessage(
      "Нет доступной копии",
    ),
    "ticketPlan": MessageLookupByLibrary.simpleMessage("Тариф"),
    "ticketProvider": MessageLookupByLibrary.simpleMessage("Провайдер"),
    "ticketUpdated": MessageLookupByLibrary.simpleMessage("Обновлено"),
    "tight": MessageLookupByLibrary.simpleMessage("Плотный"),
    "tilePortal": MessageLookupByLibrary.simpleMessage("Портал"),
    "time": MessageLookupByLibrary.simpleMessage("Время"),
    "timeout": MessageLookupByLibrary.simpleMessage("Тайм-аут"),
    "timeoutLabel": MessageLookupByLibrary.simpleMessage("таймаут"),
    "tintedStyle": MessageLookupByLibrary.simpleMessage("Тонированный"),
    "tip": MessageLookupByLibrary.simpleMessage("Подсказка"),
    "toggle": MessageLookupByLibrary.simpleMessage("Переключить"),
    "tolerance": MessageLookupByLibrary.simpleMessage("Допуск"),
    "tools": MessageLookupByLibrary.simpleMessage("Настройки"),
    "torch": MessageLookupByLibrary.simpleMessage("Фонарик"),
    "total": MessageLookupByLibrary.simpleMessage("Всего"),
    "totalDownload": MessageLookupByLibrary.simpleMessage("Загружено"),
    "totalTraffic": MessageLookupByLibrary.simpleMessage("Общий трафик"),
    "totalUpload": MessageLookupByLibrary.simpleMessage("Отдано"),
    "tproxyPort": MessageLookupByLibrary.simpleMessage("Порт TProxy"),
    "traffic": MessageLookupByLibrary.simpleMessage("Трафик"),
    "trafficLine": m109,
    "trafficPeak": m110,
    "trafficTotal": m111,
    "trafficUsage": MessageLookupByLibrary.simpleMessage("Статистика трафика"),
    "transport": MessageLookupByLibrary.simpleMessage("Транспорт"),
    "transportHeaders": m112,
    "tun": MessageLookupByLibrary.simpleMessage("TUN"),
    "tunAuthorizationFailed": MessageLookupByLibrary.simpleMessage(
      "Не удалось получить права для TUN, поэтому он выключен.",
    ),
    "tunDesc": MessageLookupByLibrary.simpleMessage(
      "TUN требует прав администратора.",
    ),
    "tunOverrideDesc": MessageLookupByLibrary.simpleMessage(
      "Добавленные здесь параметры заменяют настройки TUN всех профилей; остальные остаются такими, как в профиле. Параметры, добавленные в самом пользовательском профиле, имеют приоритет.",
    ),
    "tunStartFailed": MessageLookupByLibrary.simpleMessage(
      "Не удалось запустить TUN, поэтому он выключен.",
    ),
    "turnOff": MessageLookupByLibrary.simpleMessage("Выключить"),
    "turnOn": MessageLookupByLibrary.simpleMessage("Включить"),
    "tutorialAccessHint": MessageLookupByLibrary.simpleMessage(
      "При необходимости добавьте исключения: сервисы Китая и России можно отметить ниже через «Умный выбор» или выбрать приложения в списке.\nЗапретить — выбранные приложения НЕ идут через VPN.\nРазрешить — через VPN идут ТОЛЬКО выбранные приложения.",
    ),
    "tutorialBody1": MessageLookupByLibrary.simpleMessage(
      "Приложение Portal даёт возможность взять ЛУЧШЕЕ от ДВУХ миров.\n\nПростой режим (X-Ray) - поддерживает более современные методы обхода блокировок.\nСеть Порталов (Mihomo/Prizrak) - даёт возможность разделять трафик, туннелируя разные приложения через разные страны. Это называется \"динамическое сплит-туннелирование\".\n\nПодписка portal поддерживает оба режима. Другие подписки могут поддерживать только один.",
    ),
    "tutorialBody10": MessageLookupByLibrary.simpleMessage(
      "Удержание кнопки молнии открывает параметры, которые настраивают, как измеряется задержка до серверов.\n\nНекоторые приложения не работают через туннель. Откройте список приложений: там можно добавить исключения, отметить сервисы Китая или России через «Умный выбор» или выбрать приложения вручную. Внизу «Разрешить» отправляет через VPN ТОЛЬКО выбранные приложения.",
    ),
    "tutorialBody1Active": MessageLookupByLibrary.simpleMessage(
      "Режим «Сеть порталов» уже включён. Подтвердите, чтобы перейти к фильтрам.",
    ),
    "tutorialBody1Chips": MessageLookupByLibrary.simpleMessage(
      "Это фильтры, которые делят трафик разных приложений. Каждому фильтру можно задать свой сервер или оставить «авто». Листайте влево-вправо и посмотрите на список фильтров.",
    ),
    "tutorialBody2": MessageLookupByLibrary.simpleMessage(
      "Удерживайте глобус. В «Порталах» карточки свернутся, и появятся переключатели. Потяните за значок слева, чтобы изменить порядок. После обучения включать и выключать этот режим можно кнопкой с глазом.",
    ),
    "tutorialBody2Off": MessageLookupByLibrary.simpleMessage(
      "Попробуйте скрыть последний фильтр. Его плитка и список порталов исчезнут, но маршрут трафика не изменится.",
    ),
    "tutorialBody3": MessageLookupByLibrary.simpleMessage(
      "Эти плитки включаются касанием и выключаются удержанием — на компьютере так же, как на телефоне. Нажмите на плитку, чтобы включить фильтр. Удерживайте её, чтобы выключить. На TV они переключаются клавишей выбора, без удержания, — если вы захотите установить это приложение и на свой телек.\n\nНапример, можно включить туннель ТОЛЬКО для Телеграма, Ютуба и Инстаграма.",
    ),
    "tutorialBody4": MessageLookupByLibrary.simpleMessage(
      "Двойным тапом на плитку переключается внешний вид плиток.",
    ),
    "tutorialBody5": MessageLookupByLibrary.simpleMessage(
      "Теперь нажмите на глобус, чтобы открыть «Порталы». Включите первый фильтр кнопкой питания.",
    ),
    "tutorialBody6": MessageLookupByLibrary.simpleMessage(
      "Нажмите на портал, чтобы начать подключение.\n\nЕсли приложение запросит разрешение на поиск устройств рядом, оно нужно для автоматической паузы подключения при входе в выбранную сеть Wi-Fi.\n\nPortal можно использовать и на поддерживаемых роутерах. Ссылки на проект — в разделе «О программе».",
    ),
    "tutorialBody6Desktop": MessageLookupByLibrary.simpleMessage(
      "Нажмите на портал, чтобы начать подключение.\n\nPortal можно использовать и на поддерживаемых роутерах. Ссылки на проект — в разделе «О программе».",
    ),
    "tutorialBody7": MessageLookupByLibrary.simpleMessage(
      "Нажмите на молнию: приложение замерит задержку до всех серверов этого режима. Вместо прочерков у строк появятся часики, затем цифры.",
    ),
    "tutorialBody7Hold": MessageLookupByLibrary.simpleMessage(
      "Теперь удерживайте кнопку молнии: откроются параметры, которые настраивают, как измеряется задержка до серверов. Посмотрите их и закройте окно, чтобы продолжить.",
    ),
    "tutorialBody8": MessageLookupByLibrary.simpleMessage(
      "Цифра у сервера — это реальная задержка через тоннель. Держите палец на строке, чтобы замерить только её.",
    ),
    "tutorialBody9": MessageLookupByLibrary.simpleMessage(
      "Плитка запускает портал из любого экрана: откройте шторку, нажмите карандаш, прокрутите вниз до доступных плиток, затем перетащите «П» наверх.",
    ),
    "tutorialChipOff": MessageLookupByLibrary.simpleMessage(
      "Фильтр выключен. Нажмите на плитку, чтобы включить.",
    ),
    "tutorialChipOn": MessageLookupByLibrary.simpleMessage(
      "Фильтр включён. Удержите, чтобы выключить.",
    ),
    "tutorialNext": MessageLookupByLibrary.simpleMessage("Далее"),
    "tutorialOk": MessageLookupByLibrary.simpleMessage("ОК"),
    "tutorialServerListHint": MessageLookupByLibrary.simpleMessage(
      "Включите первый фильтр кнопкой питания. После первого нажатия появится «ОК» — можно вернуться к порталу, оставив фильтр включённым.\n\nЗдесь представлены все правила маршрутизации вашей подписки сразу. Заходите в плитки, выбирайте сервера.\n🔌 — управляет состоянием фильтра: туннелировать через какую-то страну или не надо.\n§ OFF (Выкл.) реализовано через Direct — напрямую, мимо туннеля.\n⚡️ — проверяет задержку, обычно чем ниже, тем лучше.\n§ Ширина канала в условиях блокировок больше зависит от вашего провайдера. Сервер может быть рядом, но канал до него может быть порезан.",
    ),
    "tutorialSkip": MessageLookupByLibrary.simpleMessage("Пропустить"),
    "tutorialStart": MessageLookupByLibrary.simpleMessage("Туториал"),
    "tutorialStepOf": m113,
    "tutorialTitle1": MessageLookupByLibrary.simpleMessage("Сеть порталов"),
    "tutorialTitle10": MessageLookupByLibrary.simpleMessage(
      "Добавление исключений",
    ),
    "tutorialTitle2": MessageLookupByLibrary.simpleMessage(
      "Видимость фильтров",
    ),
    "tutorialTitle3": MessageLookupByLibrary.simpleMessage(
      "Нажмите, чтобы включить фильтр",
    ),
    "tutorialTitle4": MessageLookupByLibrary.simpleMessage("Вид плиток"),
    "tutorialTitle5": MessageLookupByLibrary.simpleMessage("Все фильтры сразу"),
    "tutorialTitle6": MessageLookupByLibrary.simpleMessage("Запуск"),
    "tutorialTitle7": MessageLookupByLibrary.simpleMessage("Замер задержки"),
    "tutorialTitle8": MessageLookupByLibrary.simpleMessage(
      "Задержка на строке",
    ),
    "tutorialTitle9": MessageLookupByLibrary.simpleMessage("Плитка в шторке"),
    "tutorialUnavailableSplitTunnel": MessageLookupByLibrary.simpleMessage(
      "Ваша подписка не поддерживает режим сплит-туннелей, вам этот режим недоступен и потому этот туториал вам не нужен.",
    ),
    "udpRelayMode": MessageLookupByLibrary.simpleMessage(
      "Режим ретрансляции UDP",
    ),
    "udpTimeout": MessageLookupByLibrary.simpleMessage("Тайм-аут UDP"),
    "udpTimeoutDesc": MessageLookupByLibrary.simpleMessage(
      "Тайм-аут UDP задаётся в секундах и действует только со стеками gvisor, system и mixed.",
    ),
    "ultra": MessageLookupByLibrary.simpleMessage("Максимум"),
    "undo": MessageLookupByLibrary.simpleMessage("Отменить"),
    "unfoldAllGroups": MessageLookupByLibrary.simpleMessage(
      "Развернуть все группы",
    ),
    "unifiedDelay": MessageLookupByLibrary.simpleMessage("Чистая задержка"),
    "unknown": MessageLookupByLibrary.simpleMessage("Неизвестно"),
    "unknownNetworkError": MessageLookupByLibrary.simpleMessage(
      "Неизвестная сетевая ошибка",
    ),
    "unmaximize": MessageLookupByLibrary.simpleMessage("Свернуть в окно"),
    "unnamed": MessageLookupByLibrary.simpleMessage("Без названия"),
    "unpinWindow": MessageLookupByLibrary.simpleMessage("Открепить окно"),
    "update": MessageLookupByLibrary.simpleMessage("Обновить"),
    "updateErrorBusy": MessageLookupByLibrary.simpleMessage(
      "Дождитесь, пока подключение запустится или остановится.",
    ),
    "updateErrorChecksum": MessageLookupByLibrary.simpleMessage(
      "Загрузка не совпала с контрольной суммой релиза и удалена.",
    ),
    "updateErrorIdentity": MessageLookupByLibrary.simpleMessage(
      "Загрузка подписана не так, как это приложение, и удалена.",
    ),
    "updateErrorIncomplete": MessageLookupByLibrary.simpleMessage(
      "Загрузка оборвалась.",
    ),
    "updateErrorInstall": MessageLookupByLibrary.simpleMessage(
      "Не удалось установить обновление.",
    ),
    "updateErrorNetwork": MessageLookupByLibrary.simpleMessage(
      "Не удалось загрузить. Проверьте соединение и повторите.",
    ),
    "updateErrorNoAsset": MessageLookupByLibrary.simpleMessage(
      "В этом релизе нет сборки для этого устройства.",
    ),
    "updateErrorNoChecksum": MessageLookupByLibrary.simpleMessage(
      "Релиз не публикует контрольную сумму, поэтому загрузку нельзя проверить.",
    ),
    "updateErrorNotNewer": MessageLookupByLibrary.simpleMessage(
      "Загруженная версия не новее установленной.",
    ),
    "updateErrorPermission": MessageLookupByLibrary.simpleMessage(
      "Разрешите установку приложений из этого источника и снова нажмите «Установить».",
    ),
    "updateErrorSafeMode": MessageLookupByLibrary.simpleMessage(
      "В безопасном режиме обновления не устанавливаются.",
    ),
    "updateErrorTooLarge": MessageLookupByLibrary.simpleMessage(
      "Загрузка больше, чем указано в релизе.",
    ),
    "updateErrorUntrustedHost": MessageLookupByLibrary.simpleMessage(
      "Загрузку перенаправили на адрес вне GitHub.",
    ),
    "updateExiting": MessageLookupByLibrary.simpleMessage(
      "Закрываемся, чтобы завершить обновление…",
    ),
    "updateFailedOffline": m114,
    "updateHandedOff": MessageLookupByLibrary.simpleMessage(
      "Завершите обновление в открывшемся установщике.",
    ),
    "updateHide": MessageLookupByLibrary.simpleMessage("Скрыть"),
    "updateInstall": MessageLookupByLibrary.simpleMessage("Установить"),
    "updateInstalling": MessageLookupByLibrary.simpleMessage(
      "Запускаем установщик…",
    ),
    "updateOpenedImage": MessageLookupByLibrary.simpleMessage(
      "Эту копию нельзя заменить на месте. Перетащите приложение из открытого образа в «Программы».",
    ),
    "updatePackageManager": MessageLookupByLibrary.simpleMessage(
      "Эта копия установлена менеджером пакетов. Обновите её через него.",
    ),
    "updateReady": MessageLookupByLibrary.simpleMessage(
      "Загружено и проверено.",
    ),
    "updateUnsupported": MessageLookupByLibrary.simpleMessage(
      "Эта копия не может обновиться сама. Скачайте новую версию на GitHub.",
    ),
    "updateVerifying": MessageLookupByLibrary.simpleMessage(
      "Проверяем загрузку…",
    ),
    "updateViewOnGitHub": MessageLookupByLibrary.simpleMessage(
      "Открыть на GitHub",
    ),
    "upload": MessageLookupByLibrary.simpleMessage("Отдача"),
    "uploadBandwidth": MessageLookupByLibrary.simpleMessage("Скорость отдачи"),
    "url": MessageLookupByLibrary.simpleMessage("URL"),
    "urlTip": m115,
    "useHosts": MessageLookupByLibrary.simpleMessage("Использовать hosts"),
    "useSystemHosts": MessageLookupByLibrary.simpleMessage(
      "Использовать системный hosts",
    ),
    "usedTraffic": MessageLookupByLibrary.simpleMessage(
      "Использованный трафик",
    ),
    "username": MessageLookupByLibrary.simpleMessage("Имя пользователя"),
    "value": MessageLookupByLibrary.simpleMessage("Значение"),
    "vibration": MessageLookupByLibrary.simpleMessage("Вибрация"),
    "vibrationDesc": MessageLookupByLibrary.simpleMessage(
      "Отклик на касания, вибрация при удержании кнопки и при запуске.",
    ),
    "view": MessageLookupByLibrary.simpleMessage("Просмотр"),
    "virtualIpv4": MessageLookupByLibrary.simpleMessage("Виртуальный IPv4"),
    "vividStyle": MessageLookupByLibrary.simpleMessage("Яркий"),
    "vpnBlockedByAnotherApp": MessageLookupByLibrary.simpleMessage(
      "VPN блокирует другое приложение",
    ),
    "vpnBlockedByAnotherAppTip": MessageLookupByLibrary.simpleMessage(
      "У другого VPN-приложения включена «Постоянная VPN». Отключите её для этого приложения в настройках VPN и запустите снова.",
    ),
    "vpnConfigChangeDetected": MessageLookupByLibrary.simpleMessage(
      "Обнаружено изменение настроек VPN",
    ),
    "vpnEnableDesc": MessageLookupByLibrary.simpleMessage(
      "VPN автоматически направляет весь системный трафик через VpnService.",
    ),
    "vpnPermissionNotGranted": m116,
    "vpnRestrictedByAdministrator": MessageLookupByLibrary.simpleMessage(
      "VPN на этом устройстве ограничен администратором",
    ),
    "webDAVConfiguration": MessageLookupByLibrary.simpleMessage(
      "Настройка WebDAV",
    ),
    "website": MessageLookupByLibrary.simpleMessage("Сайт"),
    "whitelistMode": MessageLookupByLibrary.simpleMessage(
      "Режим белого списка",
    ),
    "writeToSystem": MessageLookupByLibrary.simpleMessage(
      "Записывать в систему",
    ),
    "writeToSystemDesc": MessageLookupByLibrary.simpleMessage(
      "«Записывать в систему» также устанавливает системные часы; Android это игнорирует.",
    ),
    "yearsAgo": m117,
    "yearsAgoShort": m118,
    "yes": MessageLookupByLibrary.simpleMessage("Да"),
    "zhCN": MessageLookupByLibrary.simpleMessage("Упрощённый китайский"),
  };
}
