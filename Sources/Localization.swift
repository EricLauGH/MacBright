// Localization for Extra Brightness — six languages, no
// third-party libraries, just a string table.
//
// Languages, in chip order: English (default), Chinese
// (Simplified), Japanese, German, Russian, Portuguese.
// The language chips sit at the top of the popover (v2.4: native
// name + ISO code, no flags — language is not a country); tapping a
// chip switches every string in the UI immediately. The choice is
// persisted in UserDefaults under "EB.language".
//
// The developer name and email in the footer are NOT translated —
// only the "Developed by" prefix is. Numbers keep the "1.0×" dot
// format in every language so they always match the slider readout.

import Foundation

enum AppLanguage: String, CaseIterable {
    case en, zh, ja, de, ru, pt

    /// ISO 639-1 code (kept for VoiceOver/debug use).
    var isoCode: String { rawValue.uppercased() }

    /// Symbol shown inside the round badge on the language chip
    /// (owner decision, v2.4): each language's own symbol — a letter
    /// or character of its own script, never a country flag.
    var chipSymbol: String {
        switch self {
        case .en: return "EN"
        case .zh: return "中"
        case .ja: return "あ"
        case .de: return "DE"
        case .ru: return "Ру"
        case .pt: return "PT"
        }
    }

    var nativeName: String {
        switch self {
        case .en: return "English"
        case .zh: return "简体中文"
        case .ja: return "日本語"
        case .de: return "Deutsch"
        case .ru: return "Русский"
        case .pt: return "Português"
        }
    }
}

enum Localization {
    /// Looks up `key` in the chosen language, falling back to English,
    /// then to the key itself (so a missing string is visible, never blank).
    static func text(_ language: AppLanguage, _ key: String) -> String {
        tables[language]?[key] ?? tables[.en]?[key] ?? key
    }

    private static let tables: [AppLanguage: [String: String]] = [
        .en: en, .zh: zh, .ja: ja, .de: de, .ru: ru, .pt: pt,
    ]

    // MARK: English (default)

    private static let en: [String: String] = [
        "appTitle": "Extra Brightness",
        "language": "Language",
        "toggleOnHint": "ON — tap to turn off",
        "toggleOffHint": "OFF — tap to turn on",
        "toggleHintA11y": "Toggles extra brightness on or off",
        "on": "On",
        "off": "Off",
        "displayCheck": "Display check",
        "chip": "Chip",
        "builtInXDRFormat": "Built-in XDR · SDR ≈%d nit",
        "currentHeadroom": "Current headroom (technical)",
        "supportedYes": "Extra brightness is available on this display",
        "supportedNo": "Extra brightness is not available on this display. It needs a built-in Liquid Retina XDR panel with EDR headroom — non-XDR panels and ordinary SDR monitors have no brightness reserve to unlock.",
        "brightnessLevel": "Brightness level",
        "brightnessValueFormat": "%.2f× · ≈%d nit",
        "brightnessA11yFormat": "Brightness %.2f times, about %d nit",
        "normal": "Normal",
        "max": "Max",
        "dragTip": "Drag to fine-tune — any level between 1.0× and 3.0×. Tip: set your Mac's normal brightness to maximum first.",
        "peakFormat": "Peak ≈ %d nit",
        "peakA11yFormat": "Peak about %d nit",
        "cautionHigh": "Above 2.0×: sustained brightness can mean more heat, faster battery drain and reduced colour accuracy.",
        "noticesTitle": "Good to know",
        "noticeHDR": "While extra brightness is ON, HDR content is clipped at SDR white — turn it off before watching HDR video or photos.",
        "noticeHeat": "Higher output means more heat and faster battery drain; macOS may throttle sustained brightness to protect the panel.",
        "noticeCrush": "Too high a level can crush near-white detail; back off if whites look blown out.",
        "developedBy": "Developed by",
        "about": "About",
        "quit": "Quit",
        "quitA11y": "Quit Extra Brightness",
        "supportTitle": "Support this Project",
        "supportSub": "Love this tool? Support the creator",
        "supportButton": "Support development ↗",
        "supportA11y": "Support development — opens ko-fi.com in your browser",
        "settings": "Settings",
        "launchAtLogin": "Launch at Login",
        "restoreLastState": "Restore last state on launch",
        "loginItemsError": "Couldn't enable. Open Login Items →",
        "openLoginItems": "Open Login Items",
        "version": "Version",
        "build": "Build",
        "recommendedJumpFormat": "Jump to Recommended · 1.5× · ≈%d nit",
        "recommendedSub": "The level most people keep",
        "recommendedDone": "You're at the recommended level",
        "recommendedA11yFormat": "Jump to the recommended brightness, 1.5 times, about %d nit",
    ]

    // MARK: Chinese (Simplified)

    private static let zh: [String: String] = [
        "appTitle": "额外亮度",
        "language": "语言",
        "toggleOnHint": "已开启 — 点按关闭",
        "toggleOffHint": "已关闭 — 点按开启",
        "toggleHintA11y": "开启或关闭额外亮度",
        "on": "开",
        "off": "关",
        "displayCheck": "显示屏检测",
        "chip": "芯片",
        "builtInXDRFormat": "内置 XDR · SDR ≈%d 尼特",
        "currentHeadroom": "当前余量（技术参数）",
        "supportedYes": "此显示屏可以使用额外亮度",
        "supportedNo": "此显示屏无法使用额外亮度。它需要带有 EDR 余量的内置 Liquid Retina XDR 面板——非 XDR 面板和普通 SDR 显示器没有可释放的亮度储备。",
        "brightnessLevel": "亮度级别",
        "brightnessValueFormat": "%.2f× · ≈%d 尼特",
        "brightnessA11yFormat": "亮度 %.2f 倍，约 %d 尼特",
        "normal": "正常",
        "max": "最高",
        "dragTip": "拖动滑块精细调节——可在 1.0× 到 3.0× 之间任意选择。提示：先把 Mac 的普通亮度调到最高。",
        "peakFormat": "峰值 ≈ %d 尼特",
        "peakA11yFormat": "峰值约 %d 尼特",
        "cautionHigh": "超过 2.0×：长时间高亮可能带来更多发热、更快耗电，并降低色彩准确度。",
        "noticesTitle": "注意事项",
        "noticeHDR": "开启额外亮度时，HDR 内容会被截断在 SDR 白色电平——观看 HDR 视频或照片前请先关闭。",
        "noticeHeat": "输出越高，发热和耗电越快；macOS 可能会限制持续亮度以保护面板。",
        "noticeCrush": "级别过高会压碎近白色细节；如果白色看起来过曝，请调低一些。",
        "developedBy": "开发者",
        "about": "关于",
        "quit": "退出",
        "quitA11y": "退出 Extra Brightness",
        "supportTitle": "支持这个项目",
        "supportSub": "喜欢这个工具？支持一下创作者",
        "supportButton": "支持开发 ↗",
        "supportA11y": "支持开发 — 在浏览器中打开 ko-fi.com",
        "settings": "设置",
        "launchAtLogin": "登录时启动",
        "restoreLastState": "启动时恢复上次状态",
        "loginItemsError": "无法启用。打开“登录项” →",
        "openLoginItems": "打开登录项",
        "version": "版本",
        "build": "构建",
        "recommendedJumpFormat": "跳到推荐级别 · 1.5× · ≈%d 尼特",
        "recommendedSub": "大多数人一直用的级别",
        "recommendedDone": "你已在推荐级别",
        "recommendedA11yFormat": "跳到推荐亮度，1.5 倍，约 %d 尼特",
    ]

    // MARK: Japanese

    private static let ja: [String: String] = [
        "appTitle": "エクストラ輝度",
        "language": "言語",
        "toggleOnHint": "オン — タップでオフ",
        "toggleOffHint": "オフ — タップでオン",
        "toggleHintA11y": "追加輝度のオン・オフを切り替えます",
        "on": "オン",
        "off": "オフ",
        "displayCheck": "ディスプレイチェック",
        "chip": "チップ",
        "builtInXDRFormat": "内蔵 XDR · SDR ≈%d ニト",
        "currentHeadroom": "現在のヘッドルーム（技術情報）",
        "supportedYes": "このディスプレイでは追加輝度を使用できます",
        "supportedNo": "このディスプレイでは追加輝度を使用できません。EDR ヘッドルームのある内蔵 Liquid Retina XDR パネルが必要です。XDR 以外のパネルや通常の SDR モニターには解放できる輝度の余裕がありません。",
        "brightnessLevel": "明るさレベル",
        "brightnessValueFormat": "%.2f× · ≈%d ニト",
        "brightnessA11yFormat": "明るさ %.2f 倍、約 %d ニト",
        "normal": "通常",
        "max": "最大",
        "dragTip": "ドラッグで微調整 — 1.0× から 3.0× まで自由に選べます。ヒント：まず Mac の通常の明るさを最大にしてください。",
        "peakFormat": "ピーク ≈ %d ニト",
        "peakA11yFormat": "ピーク約 %d ニト",
        "cautionHigh": "2.0× を超えると：高輝度の継続により発熱が増え、バッテリー消費が早くなり、色の正確さが下がることがあります。",
        "noticesTitle": "ご注意",
        "noticeHDR": "追加輝度がオンの間、HDR コンテンツは SDR ホワイトでクリッピングされます — HDR 動画や写真を見る前にオフにしてください。",
        "noticeHeat": "出力が高いほど発熱とバッテリー消費が増えます。macOS がパネル保護のために継続輝度を抑えることがあります。",
        "noticeCrush": "レベルが高すぎると白に近い階調がつぶれます。白が飛んで見えたら下げてください。",
        "developedBy": "開発者",
        "about": "情報",
        "quit": "終了",
        "quitA11y": "Extra Brightness を終了",
        "supportTitle": "このプロジェクトを応援",
        "supportSub": "このツールが気に入ったら、作者を応援してください",
        "supportButton": "開発を応援する ↗",
        "supportA11y": "開発を応援 — ブラウザで ko-fi.com を開きます",
        "settings": "設定",
        "launchAtLogin": "ログイン時に起動",
        "restoreLastState": "起動時に前回の状態を復元",
        "loginItemsError": "有効にできませんでした。ログイン項目を開く →",
        "openLoginItems": "ログイン項目を開く",
        "version": "バージョン",
        "build": "ビルド",
        "recommendedJumpFormat": "おすすめへジャンプ · 1.5× · ≈%d ニト",
        "recommendedSub": "ほとんどの人が使い続けるレベル",
        "recommendedDone": "おすすめレベルになっています",
        "recommendedA11yFormat": "おすすめの明るさへジャンプ、1.5倍、約 %d ニト",
    ]

    // MARK: German

    private static let de: [String: String] = [
        "appTitle": "Extra Helligkeit",
        "language": "Sprache",
        "toggleOnHint": "EIN — Tippen zum Ausschalten",
        "toggleOffHint": "AUS — Tippen zum Einschalten",
        "toggleHintA11y": "Schaltet Extra Helligkeit ein oder aus",
        "on": "Ein",
        "off": "Aus",
        "displayCheck": "Display-Prüfung",
        "chip": "Chip",
        "builtInXDRFormat": "Integriertes XDR · SDR ≈ %d Nit",
        "currentHeadroom": "Aktuelle Reserve (technisch)",
        "supportedYes": "Extra Helligkeit ist auf diesem Display verfügbar",
        "supportedNo": "Extra Helligkeit ist auf diesem Display nicht verfügbar. Erforderlich ist ein integriertes Liquid Retina XDR Panel mit EDR-Reserve — Nicht-XDR-Panels und normale SDR-Monitore haben keine Helligkeitsreserve zum Freischalten.",
        "brightnessLevel": "Helligkeitsstufe",
        "brightnessValueFormat": "%.2f× · ≈ %d Nit",
        "brightnessA11yFormat": "Helligkeit %.2f-fach, etwa %d Nit",
        "normal": "Normal",
        "max": "Max",
        "dragTip": "Zum Feineinstellen ziehen — jede Stufe zwischen 1.0× und 3.0×. Tipp: Stellen Sie zuerst die normale Helligkeit Ihres Mac auf Maximum.",
        "peakFormat": "Spitze ≈ %d Nit",
        "peakA11yFormat": "Spitze etwa %d Nit",
        "cautionHigh": "Über 2.0×: Dauerhaft hohe Helligkeit kann mehr Wärme, schnelleren Akkuverbrauch und geringere Farbgenauigkeit bedeuten.",
        "noticesTitle": "Gut zu wissen",
        "noticeHDR": "Während Extra Helligkeit EIN ist, wird HDR-Inhalt bei SDR-Weiß abgeschnitten — vor HDR-Videos oder -Fotos ausschalten.",
        "noticeHeat": "Höhere Leistung bedeutet mehr Wärme und schnelleren Akkuverbrauch; macOS kann die Dauerhelligkeit zum Schutz des Panels drosseln.",
        "noticeCrush": "Eine zu hohe Stufe kann Details in fast weißen Bereichen verlieren; wenn Weiß ausgefressen wirkt, Stufe senken.",
        "developedBy": "Entwickelt von",
        "about": "Info",
        "quit": "Beenden",
        "quitA11y": "Extra Brightness beenden",
        "supportTitle": "Dieses Projekt unterstützen",
        "supportSub": "Gefällt Ihnen dieses Tool? Unterstützen Sie den Entwickler",
        "supportButton": "Entwicklung unterstützen ↗",
        "supportA11y": "Entwicklung unterstützen — öffnet ko-fi.com in Ihrem Browser",
        "settings": "Einstellungen",
        "launchAtLogin": "Beim Anmelden öffnen",
        "restoreLastState": "Letzten Zustand beim Start wiederherstellen",
        "loginItemsError": "Konnte nicht aktiviert werden. Anmeldeobjekte öffnen →",
        "openLoginItems": "Anmeldeobjekte öffnen",
        "version": "Version",
        "build": "Build",
        "recommendedJumpFormat": "Zur Empfehlung springen · 1.5× · ≈ %d Nit",
        "recommendedSub": "Die Stufe, die die meisten behalten",
        "recommendedDone": "Sie sind auf der empfohlenen Stufe",
        "recommendedA11yFormat": "Zur empfohlenen Helligkeit springen, 1.5-fach, etwa %d Nit",
    ]

    // MARK: Russian

    private static let ru: [String: String] = [
        "appTitle": "Дополнительная яркость",
        "language": "Язык",
        "toggleOnHint": "ВКЛ — нажмите, чтобы выключить",
        "toggleOffHint": "ВЫКЛ — нажмите, чтобы включить",
        "toggleHintA11y": "Включает или выключает дополнительную яркость",
        "on": "Вкл",
        "off": "Выкл",
        "displayCheck": "Проверка дисплея",
        "chip": "Чип",
        "builtInXDRFormat": "Встроенный XDR · SDR ≈ %d нит",
        "currentHeadroom": "Текущий запас (технич.)",
        "supportedYes": "Дополнительная яркость доступна на этом дисплее",
        "supportedNo": "Дополнительная яркость недоступна на этом дисплее. Нужна встроенная панель Liquid Retina XDR с запасом EDR — у панелей без XDR и обычных SDR-мониторов нет резерва яркости.",
        "brightnessLevel": "Уровень яркости",
        "brightnessValueFormat": "%.2f× · ≈ %d нит",
        "brightnessA11yFormat": "Яркость %.2f раза, около %d нит",
        "normal": "Обычная",
        "max": "Макс.",
        "dragTip": "Перетаскивайте для точной настройки — любой уровень от 1.0× до 3.0×. Совет: сначала установите обычную яркость Mac на максимум.",
        "peakFormat": "Пик ≈ %d нит",
        "peakA11yFormat": "Пик около %d нит",
        "cautionHigh": "Выше 2.0×: длительная высокая яркость может означать больший нагрев, более быстрый разряд батареи и меньшую точность цвета.",
        "noticesTitle": "Полезно знать",
        "noticeHDR": "Пока дополнительная яркость ВКЛЮЧЕНА, HDR-контент обрезается на уровне SDR-белого — выключайте её перед просмотром HDR-видео или фото.",
        "noticeHeat": "Чем выше мощность, тем больше нагрев и расход батареи; macOS может ограничивать длительную яркость для защиты панели.",
        "noticeCrush": "Слишком высокий уровень может сминать детали почти белого цвета; если белый выглядит засвеченным, уменьшите уровень.",
        "developedBy": "Разработчик",
        "about": "О программе",
        "quit": "Выйти",
        "quitA11y": "Выйти из Extra Brightness",
        "supportTitle": "Поддержать проект",
        "supportSub": "Нравится инструмент? Поддержите автора",
        "supportButton": "Поддержать разработку ↗",
        "supportA11y": "Поддержать разработку — открывает ko-fi.com в вашем браузере",
        "settings": "Настройки",
        "launchAtLogin": "Запускать при входе",
        "restoreLastState": "Восстанавливать последнее состояние при запуске",
        "loginItemsError": "Не удалось включить. Открыть «Объекты входа» →",
        "openLoginItems": "Открыть объекты входа",
        "version": "Версия",
        "build": "Сборка",
        "recommendedJumpFormat": "Перейти к рекомендации · 1.5× · ≈ %d нит",
        "recommendedSub": "Уровень, который оставляют большинство",
        "recommendedDone": "Вы на рекомендуемом уровне",
        "recommendedA11yFormat": "Перейти к рекомендуемой яркости, 1.5 раза, около %d нит",
    ]

    // MARK: Portuguese

    private static let pt: [String: String] = [
        "appTitle": "Brilho Extra",
        "language": "Idioma",
        "toggleOnHint": "LIGADO — toque para desligar",
        "toggleOffHint": "DESLIGADO — toque para ligar",
        "toggleHintA11y": "Liga ou desliga o brilho extra",
        "on": "Ligado",
        "off": "Desligado",
        "displayCheck": "Verificação da tela",
        "chip": "Chip",
        "builtInXDRFormat": "XDR integrado · SDR ≈ %d nits",
        "currentHeadroom": "Margem atual (técnico)",
        "supportedYes": "O brilho extra está disponível nesta tela",
        "supportedNo": "O brilho extra não está disponível nesta tela. É necessário um painel Liquid Retina XDR integrado com margem EDR — painéis sem XDR e monitores SDR comuns não têm reserva de brilho para desbloquear.",
        "brightnessLevel": "Nível de brilho",
        "brightnessValueFormat": "%.2f× · ≈ %d nits",
        "brightnessA11yFormat": "Brilho %.2f vezes, cerca de %d nits",
        "normal": "Normal",
        "max": "Máx.",
        "dragTip": "Arraste para ajustar com precisão — qualquer nível entre 1.0× e 3.0×. Dica: primeiro coloque o brilho normal do Mac no máximo.",
        "peakFormat": "Pico ≈ %d nits",
        "peakA11yFormat": "Pico de cerca de %d nits",
        "cautionHigh": "Acima de 2.0×: brilho alto contínuo pode significar mais calor, bateria descarregando mais rápido e menor precisão de cores.",
        "noticesTitle": "Bom saber",
        "noticeHDR": "Enquanto o brilho extra estiver LIGADO, o conteúdo HDR é cortado no branco SDR — desligue-o antes de assistir a vídeos ou fotos HDR.",
        "noticeHeat": "Maior potência significa mais calor e bateria descarregando mais rápido; o macOS pode limitar o brilho contínuo para proteger o painel.",
        "noticeCrush": "Um nível alto demais pode esmagar detalhes quase brancos; reduza se os brancos parecerem estourados.",
        "developedBy": "Desenvolvido por",
        "about": "Sobre",
        "quit": "Sair",
        "quitA11y": "Sair do Extra Brightness",
        "supportTitle": "Apoie este Projeto",
        "supportSub": "Gostou desta ferramenta? Apoie o criador",
        "supportButton": "Apoiar o desenvolvimento ↗",
        "supportA11y": "Apoiar o desenvolvimento — abre ko-fi.com no seu navegador",
        "settings": "Ajustes",
        "launchAtLogin": "Abrir ao iniciar sessão",
        "restoreLastState": "Restaurar o último estado ao abrir",
        "loginItemsError": "Não foi possível ativar. Abrir Itens de Início de Sessão →",
        "openLoginItems": "Abrir Itens de Início de Sessão",
        "version": "Versão",
        "build": "Compilação",
        "recommendedJumpFormat": "Ir para o Recomendado · 1.5× · ≈ %d nits",
        "recommendedSub": "O nível que a maioria mantém",
        "recommendedDone": "Você está no nível recomendado",
        "recommendedA11yFormat": "Ir para o brilho recomendado, 1.5 vezes, cerca de %d nits",
    ]
}
