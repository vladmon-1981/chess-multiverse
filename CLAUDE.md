# Chess Multiverse 3D — правила проекта

## Запреты владельца
- **Чужие бренды не использовать** (23.10.2026): ни названий, ни имён персонажей, ни логотипов, номеров и надписей
  на моделях и текстурах, ни реплик из чужих произведений. Темы называются «Гонки» / Racing, «Ветклиника» /
  Vet Clinic, «Хоккей» / Hockey (вымышленные «Ледяные Лисы» и «Полярные Ястребы»). Новые имена, команды и эмблемы
  придумывать свои. Дизайн (цвета, модели, анимации, звуки) при этом сохранять.
- Внутренние ключи тем `cars`, `hospital`, `hockey`, `magic` не переименовывать: по ним хранится выбор пользователя.
- Команда подписи — платная `646ZQ353UC` (решение владельца 28.10.2026, в `project.yml`). Bundle id
  `com.chessmultiverse.app` без решения владельца не менять. В симуляторе — по одной сборке и одному симулятору.

## Где что лежит
- Веб: `index.html`, `js/`, `css/`; iOS-обёртка `ios/ChessMultiverse3D` (WKWebView, веб копируется в бандл).
- App Store: `ios/ChessMultiverse3D/AppStore/README.md` (риски, чек-лист), `check_metadata.py`, `shoot.sh`.
- Тексты вселенных: `js/themes.js` (ru) и `js/i18n-en.js` (en); имена фигур — в `js/three/{cars,hospital,hockey,magic}.js`.

## Открытые вопросы
- Решение владельца (23.10.2026): молния на машинке-короле и иконке заменена гоночной полосой (сделано); глаза на лобовом стекле оставить, маски вратарей не трогать.
- Прочие узнаваемые детали, ждущие решения: см. раздел 5.2.1 в `AppStore/README.md`.

## Мониторинг App Store
`python3 tools/asc_monitor.py [--notify]` — новые отзывы/краши по ключу ASC API (секреты в `.secrets.local/`, состояние в `.state/`). Ключ не перевыпускать и не коммитить; `.p8` скачивается один раз.

## Сетевая игра (с 17.11.2026 — свой сервер-ретранслятор; Game Center — только вход и доска почёта)
- Решение владельца 17.11.2026: Game Center не соединяет телефоны напрямую (зависание на «Подключение»,
  `FastSyncTransportError`, у Vlad/Гера/Алена/iPad), поэтому подбор и ходы идут через свой сервер на AEZA.
  Режим `online` в `js/chess-app.js`, транспорт `js/online.js` (объект `Relay`, WebSocket `wss://cdn-se.birdhot.ru/chessgm-ws`).
  Game Center остаётся для входа/имени/доски почёта (`ios/.../GameCenter.swift`, мост WKWebView `gc`, право
  `com.apple.developer.game-center`); его `find/send/leave` из JS больше не вызываются.
- Сервер: `server/relay.py` (Python, `websockets==12.0`) на AEZA 213.165.34.60 в `/opt/chessgm-relay`, юнит
  `chessgm-relay.service` (127.0.0.1:8787, пользователь `chessgm`, MemoryMax 300M), nginx `/etc/nginx/sites-available/cdn-se.birdhot.ru`
  (443, только Cloudflare, Origin-сертификат от cdn, CF в режиме Full), путь `/chessgm-ws`. Протокол — в шапке `relay.py`
  (`find{group,name,id}`, `room`/`join` по коду, `data{msg}`, `leave`, `cancel`; в ответ `match`, `data`, `left`, `cancelled`, `error`).
  Нет вызова из приложения для комнат по коду — сервер умеет, интерфейса пока нет. Обновить: `scp relay.py` + `systemctl restart chessgm-relay`.
- Партия на двоих: ходы/сдача/время/реванш — JSON (`hello`, `move`, `resign`, `timeout`, `flag`, `rematch`) поверх ретранслятора.
  Цвет — жребий в `hello`. Подбор только с тем же временем на ход (`playerGroup` = 30/60/120/300).
- Время на ход: своё вышло — сам признаёт поражение (`timeout`); у соперника вышло + 5 с запаса — `flag`.
  Если у победителя нечем матовать — ничья.
- Доска почёта: таблицы Game Center `chessgm.rating` и `chessgm.wins` (Classic, «Most Recent Score»).
  Рейтинг Эло считается на устройстве (`localStorage` `chess-online`), на новом устройстве подтягивается из таблиц.
- Проверка с настоящим сервером в браузере: `index.html?relay=1&cid=aaa` и вторая вкладка `...&cid=bbb` (разные `cid` обязательны —
  сервер не сводит клиентов с одним id). Проверка без сети: `index.html?gcmock=1&gcname=A` и вторая вкладка `...&gcname=B` в том же браузере —
  вкладки играют друг с другом через BroadcastChannel. В обычном браузере кнопка «Играть онлайн» скрыта.
- Симулятор на этой машине годится только для «собирается и не падает»; партию вдвоём проверять на двух
  устройствах с разными Apple ID (Sandbox).
- Грабля (11.11.2026): Game Center при начале партии перенастраивает звуковую сессию (под голосовой чат) —
  эффекты пропадали или звучали с опозданием (Web Audio на паузе, играл при следующем касании), диктор молчал.
  Лечение: `AudioKeeper` в `ContentView.swift` возвращает `.playback` после смены категории, прерываний,
  закрытия окон Game Center и шлёт игре событие `audio`; `SoundManager.play` будит контекст и не играет
  звук, если тот не проснулся за 350 мс.

## Apple TV (tvOS, с 17.11.2026)
- В tvOS SDK нет WebKit: веб-оболочка iOS не работает, поэтому цель tvOS — нативная (SceneKit + SwiftUI).
  Спецификация `ios/ChessMultiverse3D/project-tvos.yml` (генерация `xcodegen generate --spec project-tvos.yml` → `ChessGM-tvOS.xcodeproj`;
  iOS-проект правится руками и xcodegen'ом не пересоздаётся). Исходники интерфейса — `ios/ChessMultiverse3D/tvOS/`,
  общий с iOS код — `Models`, `Theme`, `Sound`, `ViewModels`, `Scene3D` (в `ChessSceneView.swift` жесты под `#if os(iOS)`, курсор пульта — `cursor`).
- Состояние на 17.11.2026: собирается и запускается в симуляторе (`xcrun simctl`, устройство «CM TV»; runtime tvOS 27.2 стоит).
  Меню, игра с компьютером, вдвоём на одном пульте, **по сети** (быстрая игра по времени на ход 30/60/120/300 с, комната с кодом, вход по коду, реванш).
- Сеть tvOS: `tvOS/TVOnline.swift` — клиент ретранслятора (`URLSessionWebSocketTask`, тот же протокол, что `js/online.js`: hello/nonce → цвет, move/resign/timeout/flag/rematch),
  значит Apple TV играет с iPhone/iPad. В `ChessGameViewModel` режим `.online` (`startOnlineGame`, `receiveMove`, `endOnline`, часы на ход, `netSend`).
  Проверка без пульта: Debug-аргумент запуска `-autoOnline find|room`, бот `scratchpad/tvbot.py` (подбор, hello, ход, сдача — всё сошлось).
- Иконка с параллаксом и Top Shelf: `tvOS/Assets.xcassets` (генератор `scripts/make_tv_brand_assets.py` из иконки iOS, нужен Pillow; скрипты держать вне `tvOS/`,
  иначе xcodegen кладёт их в бандл приложения). Кадры для App Store 1920×1080: `AppStore/screenshots-tvos/` (Debug-аргументы запуска
  `-autoGame classic|cars|hospital|hockey -autoMoves "e2e4 e7e5 …"`).
- Установка на Apple TV: `scripts/tv_install.sh` (телевизор сначала спарить в Xcode → Devices; VPN на Маке выключить). Архив для App Store: `scripts/tv_archive.sh`
  (профиль `ChessGM tvOS AppStore` создаёт `scripts/asc_tv_profile.py`, действует до 2027-10-31); архив и IPA лежат в `~/Projects/ios-release-tmp/`. Внутренняя группа TestFlight «Владелец» (vladmon1981kz@gmail.com).
- Выгрузка iOS (с 01.12.2026): архив `xcodebuild … -scheme ChessMultiverse3D -destination generic/platform=iOS archive CODE_SIGN_STYLE=Manual
  CODE_SIGN_IDENTITY="Apple Distribution" PROVISIONING_PROFILE_SPECIFIER="ChessGM iOS AppStore" DEVELOPMENT_TEAM=646ZQ353UC`, затем
  `-exportArchive` с `~/Projects/ios-release-tmp/ExportUpload-ios.plist` и ключом ASC. Старый профиль iOS не содержал текущий сертификат —
  профиль «ChessGM iOS AppStore» сделан через API функциями `scripts/asc_tv_profile.py`. Вывод выгрузки не пускать в `head`: обрывает выгрузку.
- Нет: Pro/StoreKit (онлайн на tvOS пока без лимита), карточка tvOS в App Store Connect (тот же bundle id `com.chessmultiverse.app`;
  нужна версия платформы tvOS и тексты/кадры), проверка на живом Apple TV и пультом (свайпы).
- Подсказка внизу игрового экрана налезает на край доски — поправить после проверки пультом.

## ChessGM Pro (с 12.11.2026)
- Решение владельца (12.11.2026): «Pro-версия, цена 199 рублей, ограничение для бесплатной версии одно
  единственное – 5 партий в день». Разовая покупка без подписки, `com.chessmultiverse.app.pro`
  (NON_CONSUMABLE, ASC id 6833811176, базовая страна RUS 199 ₽, остальные пересчитывает Apple).
- Считается каждая начатая партия любого режима (`allowGame` в `startGame`; «Заново» — тоже партия).
  Онлайн проверяется до поиска и до реванша, сама сетевая партия не блокируется. Счётчик —
  `localStorage` `chess-daily` (по местной дате), статус — `chess-pro` (кэш до ответа StoreKit).
- Натив `Store.swift` (StoreKit 2, мост `store`), веб `js/pro.js` (`CMPro`), экран `#proModal`.
  В обычном браузере покупки и ограничения нет; проверка в браузере — `index.html?promock=1`.

## Значки фигур (с 12.11.2026)
- В вселенных кроме классики над каждой фигурой — кружок с шахматным символом (`makeBadge` в
  `js/three/board3d.js`). В нашей сборке three.js нет `Sprite`: значок — плоскость, которую
  `onBeforeRender` поворачивает к камере; эффекты взятия пропускают объекты с `name === 'badge'`.
- Значок висит над верхушкой фигуры (не закрывает голову и крышу — просьба владельца 12.11), рисуется
  поверх всего (depthTest off). «Не по центру» было из-за глифа внутри круга, а не из-за высоты.
- Ракурс по умолчанию — по фото владельца 12.11: `presetElevation` normal = база−22° (гонки 28°), в альбоме `presetZoom` 0.93.
- Глиф в кружке центрировать по `measureText().actualBoundingBox*`: в Apple Symbols на iOS он смещён вниз-вправо, в Chrome не видно.

## Язык интерфейса (с 01.12.2026)
- По умолчанию — язык системы (решение владельца 01.12.2026: «по умолчанию так и оставить»). В настройках «🌐 Язык»
  (Русский / English) выбор сохраняется в `chess-lang` и сильнее системного; смена перезагружает страницу,
  посреди партии сначала спрашивает. Порядок в `js/i18n.js`: `?lang=` → `chess-lang` → система.

## Диктор: записанный нейроголос (с 12.11.2026)
- Реплики диктора записаны бесплатным Piper (без интернета): ru — Ирина (женский) и Руслан (мужской),
  en — hfc_female / hfc_male. Файлы `voice/<lang>-<f|m>/<ключ>.m4a`, список — `voice/manifest.js`.
  Ключ — `Voice.key(Voice.clean(текст))` в `js/sounds.js`. Выбор «Диктор: Женский / Мужской» в настройках
  (`chess-voice-kind`, по умолчанию мужской). Нет записи фразы — говорит системный синтезатор.
- **Поменял или добавил реплику в `themes.js`/`i18n-en.js` — перезапиши:** в браузере подключить
  `tools/voice_phrases.js`, `voicePhrases()` → `phrases_<lang>.json`, затем `tools/gen_voice.py` (докладывает
  только новые). Иначе новая фраза пропадёт из записанного голоса (`speak` берёт только записанные варианты).
- Имя игрока не записывается: в pvp записанный диктор говорит `win` вместо `pvpWin`.
- Модели Piper лежат в `~/Models/piper-voices` (4 голоса), пакет — `pip install piper-tts` в отдельном venv на python3.11.
  Фразы из браузера проще всего забрать POST-запросом на маленький локальный приёмник (fetch `mode:'no-cors'`).
- Лицензия русских голосов Piper не выяснена до конца (часть обучена на данных «только некоммерческое»).

## Доска почёта (с 12.11.2026)
- Локальная, без сети: `recordHonor` в `finishGame` (кроме онлайна), хранение `chess-honor` в localStorage, окно `#honorModal`.
  Очки: победа над компьютером 1/2/3 по уровню, победа вдвоём 2, ничья 1.

## Открытые хвосты
- **1.2.0 (сборка 20261202) отправлена на проверку 01.12.2026 — и iOS, и Apple TV** (20261201 отозвана: в ней звук глушился переключателем, кнопки под доской на Apple TV, конь без копья) (WAITING_FOR_REVIEW). С 01.12.2026 по просьбе владельца выпуск автоматический (AFTER_APPROVAL): выйдут сами сразу после одобрения. Политика privacy/ (редакция 01.12.2026, PR #5) слита и опубликована.
- Конфиденциальность в ASC: объявлен «ID пользователя — функциональность, связан с личностью, не для отслеживания». Поле «Политика конфиденциальности Apple TV»
  (текст, `appInfoLocalizations.privacyPolicyText`) обязательно для отправки любой платформы, раз tvOS добавлен; заполнено на 11 языках.
- Страница Apple TV: тексты — `AppStore/tv_texts.py` (на Apple TV нет покупки Pro, Game Center и лимита 5 партий — в текстах их не упоминать),
  кадры 1920×1080 — `AppStore/screenshots-tvos/ru|en/` (ru и uk — русские, остальные — английские), заливка — `scripts/asc_push_tv.py <версия> [build texts notes shots]`.
  Кадры снимаются аргументами `-chess-lang ru|en -autoGame <тема> -autoMoves "…"` и `xcrun simctl io <udid> screenshot`; 66 кадров грузятся дольше 10 минут — запускать в фоне.
- **1.1.1 (сборка 20261115) в продаже (READY_FOR_SALE)**: новые названия («ChessGM: 3D шахматы онлайн» / «ChessGM: 3D Chess Game» и т. д.), страница на 11 языках.
  Выпуск ручной (MANUAL). В названии, подзаголовке, описании и на кадрах не писать «для детей / for kids» — формулировка зарезервирована за категорией «Дети»
  (App Review 1.3/2.3.8); «для всей семьи» можно. Тексты страницы правятся в `AppStore/aso_texts.py`, заливка — `scripts/asc_push_aso.py` заходами по 3–4 языка.
- Версия 1.1 подготовлена 12.11.2026: сборка **20261113** привязана, метаданные и скриншоты (7 шт. ru/en, iPhone 6.9" = тип API `APP_IPHONE_67`, iPad 13") обновлены,
  версия в неотправленном черновике (`READY_FOR_REVIEW`). **На проверку не отправлена.** Осталось владельцу: отметить покупку ChessGM Pro
  (`com.chessmultiverse.app.pro`) в разделе «Встроенные покупки» страницы версии (через API отправка покупки не делалась), проверить соглашение Paid Apps
  (Business; через API не проверить), в разделе Game Center убедиться, что обе таблицы отмечены, нажать «Отправить». Партия на двух устройствах не проверена.
  Анкета возрастного рейтинга: после появления покупки перепроверить ответы про покупки.
- Правка скриншотов/сборки в версии, лежащей в неотправленном черновике, заблокирована (409 «Ready For Review»): вынуть элемент `DELETE /v1/reviewSubmissionItems/<id>`,
  править, вернуть `POST /v1/reviewSubmissionItems` (reviewSubmission + appStoreVersion). Кадры 1320×2868 принимает только `APP_IPHONE_67`.
- Установка на телефоны (с 01.12.2026): профиль разработки «ChessGM Dev iOS» (uuid a8fc7f8e-…, сертификат «Apple Development: Created via API»
  до 2027-11-22; iPhone Vlad, Gera, Alena, iPad), создаётся через API. Сборка Debug в `build/dev` с `CODE_SIGN_STYLE=Manual
  PROVISIONING_PROFILE_SPECIFIER=<uuid> CODE_SIGN_IDENTITY="Apple Development" DEVELOPMENT_TEAM=646ZQ353UC`, ставить `xcrun devicectl device install app`.
  Старый «ChessGM Dev GameCenter» не содержит текущий сертификат. Apple TV в аккаунте не зарегистрирован — сначала спарить в Xcode (см. tv_install.sh).
  Без кабеля и Xcode обе сборки 1.2.0 ставятся из TestFlight (группа «Владелец», доступ ко всем сборкам).

## Подпись и выгрузка (грабли)
- Xcode часто теряет вход («No Accounts»). Архив без владельца: `xcodebuild archive -allowProvisioningUpdates`
  с `-authenticationKeyPath/-authenticationKeyID/-authenticationKeyIssuerID` (ключ из `.secrets.local/asc.env`).
- Выгрузка ключом API: облачная подпись недоступна (роль App Manager → «Cloud signing permission error»).
  Работает ручная подпись: локальный «Apple Distribution (646ZQ353UC)» + профиль App Store
  «ChessGM AppStore GameCenter» (создан через API 10.11.2026, до 31.10.2027), ExportOptions `signingStyle manual`.

## Видео для App Store (App Preview, с 13.11.2026)
- Симулятор для видео не годится: 3D идёт ~1,7 к/с, нагрузка Mac до 90. Пишем с iPhone Vlad по Wi‑Fi:
  `AppStore/record_preview.sh <UDID> <ru|en> <сырое.mov> 125` (DEBUG-хуки `CM_SCRIPT` + `CM_RECORD`: приложение само
  пишет экран через ReplayKit, iOS один раз спрашивает «Записать экран» на телефоне), монтаж — `AppStore/cut_preview.sh`.
- Звука в записи нет: ReplayKit пишет звук процесса приложения, а WKWebView играет звук в отдельном процессе WebKit.
  Эффекты синтезируются Web Audio, файлов нет — дорожку при монтаже не собрать. Со звуком — только запись экрана iOS
  из Пункта управления (руками владельца). Владелец согласился на превью без звука (13.11.2026).
- ReplayKit `stopRecording(withOutput:)` в Documents → ошибка −5835 (права): писать во временную папку и переносить.
- В кадре меню видно поле «Как тебя зовут?» с именем на телефоне.

## tvOS: устройство игрового экрана (17.11.2026)
- Фокус в `TVGameView`: `enum Field { board, bar(i), overlay(i) }`; при открытом оверлее доска и панель `.disabled`. Кнопка Play/Pause = меню паузы, Menu («Назад») = сразу в главное меню (18.11.2026).
- Голос: клипы `voice/ru-m|ru-f|en-m|en-f` в ресурсах, ключ как в `js/sounds.js`. Тексты — `node tools/gen_tv_themes.js` →
  `tvOS/Resources/themes.json` (ru), `themes_en.json`, `strings_en.json` (словарь I18N.en веба). Перезапускать после правок `themes.js`/`i18n-en.js`.
- Язык (с 01.12.2026): как в вебе — по умолчанию система, «🌐 Язык» в настройках (только вне партии), ключ `chess-lang` в UserDefaults.
  Перевод — `L("русский текст")` / `L("… {name} …", ["name": x])` (`Theme/ThemeData.swift`), словарь = strings_en.json + `TVLang.extra`
  (надписи только Apple TV). Новую русскую надпись на tvOS оборачивать в `L()` и, если её нет в вебе, добавлять в `TVLang.extra`.
  Шрифт заголовка «Магов» — Cinzel (без кириллицы), по-русски Playfair Display.
- Вселенные из веба на tvOS: модели — `tools/export_tv_scene.html?only=<тема>` (сервер `tools/tv_scene_server.py`, порт 8010) → `Resources/webscene/<тема>.scene`
  (у magic там же сова `owl`); фон меню/игры — `ONLY="magic:magic:game" tools/tv_backdrops.sh`. Движения (`float`, `fxSmash`, `flyOwl`) переписаны
  вручную в `Scene3D/ChessScene.swift`, звуки — в `Sound/SoundEngine.swift` (рецепты `magic`). `UIColor(hex: UInt32)` живёт в ChessScene.swift: его компилирует и iOS-цель.
- Проверка без пульта (DEBUG): `xcrun simctl launch <udid> com.chessmultiverse.app -chess-lang en|ru -autoGame <тема> -autoMoves "e2e4 d7d5 e4d5"`, `-autoSettings`, `-autoScreen pve|pvp`.
- Грабля (01.12.2026): после взятия доска засвечивалась золотом до конца партии — вспышка `flashNode` (4000) иногда оставалась включённой.
  Теперь `impactFlair` гасит её ещё и таймером. Если засветка вернётся — смотреть свет, а не материалы.
- Грабля: частицы SceneKit без `particleImage` рисуются квадратами — для пыли брать `softDot`.
- Управление tvOS (с 01.12.2026, жалоба владельца): стрелки и свайпы на доске двигают ТОЛЬКО курсор. Плиток-кнопок под доской нет,
  вместо них подсказка; все действия — в меню паузы (⏯). Не возвращать фокусируемые кнопки рядом с доской: фокус пульта уходит на них.
- Звук iOS/tvOS: категория `.playback` + `mixWithOthers`. С `.ambient` переключатель «Без звука» на iPhone глушил всю игру.
- «Маги», взятие конём: всадник приземляется перед жертвой, встаёт на дыбы и бьёт копьём (`webMotion`, ветка `float && knight`),
  жертву опрокидывает (`impactEffects(lance:)`). Веб (`js/three/`) этого пока не умеет.
- Грабля: среду симулятора tvOS могут удалить при чистке диска — «CM TV» становится unavailable; лечится `xcodebuild -downloadPlatform tvOS`.
- Грабля выгрузки: `-authenticationKeyPath` должен быть абсолютным путём (в `asc.env` путь к ключу относительный).
- Не проверено на живом пульте: свайпы, фокус панели, режим камеры, звук. Номер сборки поднимать в `project-tvos.yml` перед каждой выгрузкой.

## Сеть: лобби (17.11.2026)
- Сервер держит список `lobby` (pid → клиент). Клиент встаёт `{"t":"lobby"}`, получает `players`, зовёт `invite{to,tc}`, ответ `accept/decline`. Сокет ожидающего может умереть — клиенты (веб и tvOS) переподключаются сами; без этого «ждать соперника» не работает.
- В `online.js` `open()` вызывает `close()`, которая сбрасывает `inLobby` — флаг выставлять после `open()`.

## Вселенная «Маги и чародеи» (с 01.12.2026, веб и Apple TV)
- Название — решение владельца 01.12.2026: «Маги и чародеи». Стиль «как Гарри Поттер», но без чужих названий, школ, факультетов, персонажей и цитат.
  Образец фигур — `docs/magic-reference.png`. Конь — всадник с копьём на коне (так сказал владелец).
- С 01.12.2026 (просьба владельца «ближе к шахматам из первого фильма»): фигуры — тёсаный камень (известняк / тёмный сланец, общая текстура `stoneMaps`), пешки — воины в глухих шлемах со щитом и копьём, король с мечом, у коня налобник и всадник в глухом шлеме; доска — каменные плиты со сколами. Точную копию фильмовых фигур не делать — стиль, не копия.
- Модели `js/three/magic.js` (там же `makeOwl`), доска `magicTop`/`magicDecor` в `boards.js`, сова `flyOwl` в `board3d.js`. Ходы: `motion: 'float'` — фигура скользит по полу с пылью и звуком `grind`, конь прыгает; взятие `fxSmash` — удар, жертва отъезжает и разлетается каменными обломками (`smash`).
  `portraitYaw` у темы может быть функцией `(type, color)` — коню нужен профиль на снимках меню.
- На Apple TV — с 01.12.2026 (модели из веб-выгрузки, скольжение с пылью, каменные обломки, сова, свечи на фоне).
