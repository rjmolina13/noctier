// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct MenuBarTrayAutomationStrings {
    let cardTitle: String
    let autoExpandWideTitle: String
    let autoExpandWideCaption: String
    let wideThresholdTitle: String
    let autoIceBarNotchTitle: String
    let autoIceBarNotchCaption: String
    let suppressFullscreenTitle: String
    let suppressFullscreenCaption: String
    let expandBatteryTitle: String
    let expandBatteryCaption: String
    let hideFocusTitle: String
    let hideFocusCaption: String
    let perDisplayProfilesTitle: String
    let perDisplayProfilesCaption: String
    let saveCurrentDisplayButton: String
    let noDisplayProfiles: String
    let appRulesTitle: String
    let appRulesCaption: String
    let addAppRuleButton: String
    let noAppRules: String
    let noRunningApps: String
    let removeRuleButton: String
    let actionDefaultBehavior: String
    let actionForceExpanded: String
    let actionForceHidden: String
    let actionPreferIceBar: String
    let pointsFormat: String

    func points(_ value: Double, locale: Locale) -> String {
        String(format: pointsFormat, locale: locale, value)
    }
}

extension FeatureStrings {
    static func menuBarTrayAutomation(_ language: AppLanguage) -> MenuBarTrayAutomationStrings {
        switch language {
        case .enUS: return .enUS
        case .nl: return .nl
        case .ptBR: return .ptBR
        case .tr: return .tr
        case .ru: return .ru
        case .es: return .es
        case .ca: return .ca
        case .sk: return .sk
        case .cs: return .cs
        case .de: return .de
        case .fr: return .fr
        case .it: return .it
        case .ja: return .ja
        case .ko: return .ko
        case .zhHans: return .zhHans
        case .zhTW: return .zhTW
        case .zhHK: return .zhHK
        case .uk: return .uk
        }
    }
}

extension MenuBarTrayAutomationStrings {
    static let enUS = MenuBarTrayAutomationStrings(
        cardTitle: "Automation & Display Rules",
        autoExpandWideTitle: "Auto-expand on wide displays",
        autoExpandWideCaption: "Keep hidden menu bar items expanded inline whenever the active display meets the minimum width.",
        wideThresholdTitle: "Minimum display width",
        autoIceBarNotchTitle: "Prefer Ice Bar on notched displays",
        autoIceBarNotchCaption: "Automatically route hidden items to the floating Ice Bar on screens with a camera notch.",
        suppressFullscreenTitle: "Suppress triggers in full screen",
        suppressFullscreenCaption: "Ignore hover, scroll, and click triggers while a full-screen app or space owns the screen.",
        expandBatteryTitle: "Expand on battery power",
        expandBatteryCaption: "Keep menu bar items visible while running on battery so power indicators stay within reach.",
        hideFocusTitle: "Keep hidden during Focus",
        hideFocusCaption: "Keep hidden menu bar items collapsed while Focus or Do Not Disturb is active.",
        perDisplayProfilesTitle: "Per-display profiles",
        perDisplayProfilesCaption: "Apply a saved visibility rule automatically when the menu bar moves to a matching display.",
        saveCurrentDisplayButton: "Save Current Display",
        noDisplayProfiles: "No display profiles saved yet.",
        appRulesTitle: "Frontmost app rules",
        appRulesCaption: "Override menu bar visibility or Ice Bar behavior whenever a chosen app is in front.",
        addAppRuleButton: "Add App",
        noAppRules: "No app rules configured yet.",
        noRunningApps: "No additional running apps available.",
        removeRuleButton: "Remove rule",
        actionDefaultBehavior: "Default behavior",
        actionForceExpanded: "Force Expanded",
        actionForceHidden: "Force Hidden",
        actionPreferIceBar: "Prefer Ice Bar",
        pointsFormat: "%.0f pt"
    )

    static let nl = MenuBarTrayAutomationStrings(
        cardTitle: "Automatisering en beeldschermregels",
        autoExpandWideTitle: "Automatisch uitklappen op brede schermen",
        autoExpandWideCaption: "Houd verborgen menubalkitems uitgeklapt zolang het actieve scherm de minimale breedte haalt.",
        wideThresholdTitle: "Minimale schermbreedte",
        autoIceBarNotchTitle: "Ice Bar gebruiken op schermen met inkeping",
        autoIceBarNotchCaption: "Toon verborgen items automatisch in de zwevende Ice Bar op schermen met een camera-inkeping.",
        suppressFullscreenTitle: "Triggers onderdrukken in schermvullende weergave",
        suppressFullscreenCaption: "Negeer aanwijs-, scrol- en kliktriggers zolang een app schermvullend actief is.",
        expandBatteryTitle: "Uitklappen op batterijvoeding",
        expandBatteryCaption: "Houd menubalkitems zichtbaar op batterij zodat stroomindicatoren direct zichtbaar blijven.",
        hideFocusTitle: "Verborgen houden tijdens Focus",
        hideFocusCaption: "Houd verborgen menubalkitems ingeklapt zolang Focus of Niet storen actief is.",
        perDisplayProfilesTitle: "Profielen per beeldscherm",
        perDisplayProfilesCaption: "Pas automatisch een opgeslagen zichtbaarheidsregel toe zodra de menubalk op een bekend scherm staat.",
        saveCurrentDisplayButton: "Huidig scherm opslaan",
        noDisplayProfiles: "Nog geen schermprofielen opgeslagen.",
        appRulesTitle: "Regels voor actieve app",
        appRulesCaption: "Overschrijf de zichtbaarheid van de menubalk of de Ice Bar zodra een gekozen app op de voorgrond staat.",
        addAppRuleButton: "App toevoegen",
        noAppRules: "Nog geen app-regels ingesteld.",
        noRunningApps: "Geen extra geopende apps beschikbaar.",
        removeRuleButton: "Regel verwijderen",
        actionDefaultBehavior: "Standaardgedrag",
        actionForceExpanded: "Altijd uitgeklapt",
        actionForceHidden: "Altijd verborgen",
        actionPreferIceBar: "Voorkeur voor Ice Bar",
        pointsFormat: "%.0f pt"
    )

    static let ptBR = MenuBarTrayAutomationStrings(
        cardTitle: "Automação e regras de tela",
        autoExpandWideTitle: "Expandir automaticamente em telas largas",
        autoExpandWideCaption: "Mantém os itens ocultos expandidos na barra de menus quando a tela ativa atinge a largura mínima.",
        wideThresholdTitle: "Largura mínima da tela",
        autoIceBarNotchTitle: "Preferir Ice Bar em telas com recorte",
        autoIceBarNotchCaption: "Exibe automaticamente os itens ocultos na Ice Bar flutuante em telas com recorte de câmera.",
        suppressFullscreenTitle: "Suprimir gatilhos em tela cheia",
        suppressFullscreenCaption: "Ignora gatilhos de cursor, rolagem e clique enquanto um aplicativo ocupa a tela cheia.",
        expandBatteryTitle: "Expandir na bateria",
        expandBatteryCaption: "Mantém os itens da barra de menus visíveis na bateria para acompanhar energia rapidamente.",
        hideFocusTitle: "Manter oculto durante o Foco",
        hideFocusCaption: "Mantém os itens ocultos recolhidos enquanto o modo Foco ou Não Perturbe estiver ativo.",
        perDisplayProfilesTitle: "Perfis por tela",
        perDisplayProfilesCaption: "Aplica automaticamente uma regra salva quando a barra de menus muda para uma tela correspondente.",
        saveCurrentDisplayButton: "Salvar tela atual",
        noDisplayProfiles: "Nenhum perfil de tela salvo ainda.",
        appRulesTitle: "Regras por aplicativo ativo",
        appRulesCaption: "Substitui a visibilidade da barra de menus ou o uso da Ice Bar quando o aplicativo escolhido está em primeiro plano.",
        addAppRuleButton: "Adicionar app",
        noAppRules: "Nenhuma regra de aplicativo configurada.",
        noRunningApps: "Nenhum outro aplicativo aberto disponível.",
        removeRuleButton: "Remover regra",
        actionDefaultBehavior: "Comportamento padrão",
        actionForceExpanded: "Forçar expandido",
        actionForceHidden: "Forçar oculto",
        actionPreferIceBar: "Preferir Ice Bar",
        pointsFormat: "%.0f pt"
    )

    static let tr = MenuBarTrayAutomationStrings(
        cardTitle: "Otomasyon ve ekran kuralları",
        autoExpandWideTitle: "Geniş ekranlarda otomatik genişlet",
        autoExpandWideCaption: "Etkin ekran en düşük genişliğe ulaştığında gizli menü çubuğu öğelerini satır içinde açık tutar.",
        wideThresholdTitle: "En düşük ekran genişliği",
        autoIceBarNotchTitle: "Çentikli ekranlarda Ice Bar tercih et",
        autoIceBarNotchCaption: "Kamera çentikli ekranlarda gizli öğeleri otomatik olarak yüzer Ice Bar üzerinde gösterir.",
        suppressFullscreenTitle: "Tam ekranda tetikleyicileri bastır",
        suppressFullscreenCaption: "Tam ekran bir uygulama veya alan etkinken üzerine gelme, kaydırma ve tıklama tetikleyicilerini yoksayar.",
        expandBatteryTitle: "Pil gücünde genişlet",
        expandBatteryCaption: "Pil üzerinde çalışırken güç göstergelerinin görünür kalması için menü çubuğu öğelerini açık tutar.",
        hideFocusTitle: "Odak sırasında gizli tut",
        hideFocusCaption: "Odak veya Rahatsız Etme etkinken gizli menü çubuğu öğelerini daraltılmış tutar.",
        perDisplayProfilesTitle: "Ekran başına profiller",
        perDisplayProfilesCaption: "Menü çubuğu eşleşen bir ekrana geçtiğinde kayıtlı görünürlük kuralını otomatik uygular.",
        saveCurrentDisplayButton: "Geçerli Ekranı Kaydet",
        noDisplayProfiles: "Henüz kayıtlı ekran profili yok.",
        appRulesTitle: "Ön plandaki uygulama kuralları",
        appRulesCaption: "Seçilen bir uygulama ön plandayken menü çubuğu görünürlüğünü veya Ice Bar davranışını geçersiz kılar.",
        addAppRuleButton: "Uygulama Ekle",
        noAppRules: "Henüz uygulama kuralı eklenmedi.",
        noRunningApps: "Eklenebilecek başka çalışan uygulama yok.",
        removeRuleButton: "Kuralı kaldır",
        actionDefaultBehavior: "Varsayılan davranış",
        actionForceExpanded: "Genişletmeye zorla",
        actionForceHidden: "Gizlemeye zorla",
        actionPreferIceBar: "Ice Bar tercih et",
        pointsFormat: "%.0f pt"
    )

    static let ru = MenuBarTrayAutomationStrings(
        cardTitle: "Автоматизация и правила дисплеев",
        autoExpandWideTitle: "Автораскрытие на широких дисплеях",
        autoExpandWideCaption: "Держит скрытые значки строки меню раскрытыми, когда ширина активного дисплея не ниже порога.",
        wideThresholdTitle: "Минимальная ширина дисплея",
        autoIceBarNotchTitle: "Предпочитать Ice Bar на дисплеях с вырезом",
        autoIceBarNotchCaption: "Автоматически открывает скрытые значки в плавающей панели Ice Bar на экранах с вырезом камеры.",
        suppressFullscreenTitle: "Подавлять триггеры в полноэкранном режиме",
        suppressFullscreenCaption: "Игнорирует наведение, прокрутку и нажатия, пока экран занят полноэкранным приложением.",
        expandBatteryTitle: "Раскрывать при работе от аккумулятора",
        expandBatteryCaption: "Оставляет значки строки меню видимыми на батарее, чтобы индикаторы питания были под рукой.",
        hideFocusTitle: "Скрывать во время Фокусирования",
        hideFocusCaption: "Оставляет скрытые значки свернутыми, пока включен режим Фокусирования или Не беспокоить.",
        perDisplayProfilesTitle: "Профили для каждого дисплея",
        perDisplayProfilesCaption: "Автоматически применяет сохраненное правило при переходе строки меню на нужный дисплей.",
        saveCurrentDisplayButton: "Сохранить текущий дисплей",
        noDisplayProfiles: "Профили дисплеев еще не сохранены.",
        appRulesTitle: "Правила для активного приложения",
        appRulesCaption: "Переопределяет видимость строки меню или режим Ice Bar, когда выбранное приложение находится на переднем плане.",
        addAppRuleButton: "Добавить приложение",
        noAppRules: "Правила для приложений еще не настроены.",
        noRunningApps: "Нет других запущенных приложений.",
        removeRuleButton: "Удалить правило",
        actionDefaultBehavior: "Поведение по умолчанию",
        actionForceExpanded: "Всегда раскрыто",
        actionForceHidden: "Всегда скрыто",
        actionPreferIceBar: "Предпочитать Ice Bar",
        pointsFormat: "%.0f пт"
    )

    static let es = MenuBarTrayAutomationStrings(
        cardTitle: "Automatización y reglas de pantalla",
        autoExpandWideTitle: "Expandir automáticamente en pantallas anchas",
        autoExpandWideCaption: "Mantiene visibles los elementos ocultos cuando la pantalla activa alcanza el ancho mínimo.",
        wideThresholdTitle: "Ancho mínimo de pantalla",
        autoIceBarNotchTitle: "Preferir Ice Bar en pantallas con muesca",
        autoIceBarNotchCaption: "Muestra automáticamente los elementos ocultos en la Ice Bar flotante en pantallas con muesca de cámara.",
        suppressFullscreenTitle: "Desactivar disparadores en pantalla completa",
        suppressFullscreenCaption: "Ignora los gestos de puntero, desplazamiento y clic cuando una app ocupa la pantalla completa.",
        expandBatteryTitle: "Expandir con batería",
        expandBatteryCaption: "Mantiene visibles los elementos de la barra de menús al usar batería para ver el estado de energía.",
        hideFocusTitle: "Mantener oculto durante Concentración",
        hideFocusCaption: "Mantiene contraídos los elementos ocultos mientras Concentración o No molestar está activo.",
        perDisplayProfilesTitle: "Perfiles por pantalla",
        perDisplayProfilesCaption: "Aplica automáticamente una regla guardada cuando la barra de menús pasa a una pantalla coincidente.",
        saveCurrentDisplayButton: "Guardar pantalla actual",
        noDisplayProfiles: "Todavía no hay perfiles de pantalla guardados.",
        appRulesTitle: "Reglas por app en primer plano",
        appRulesCaption: "Anula la visibilidad de la barra de menús o el comportamiento de Ice Bar cuando una app elegida está activa.",
        addAppRuleButton: "Añadir app",
        noAppRules: "Todavía no hay reglas de apps configuradas.",
        noRunningApps: "No hay más apps abiertas disponibles.",
        removeRuleButton: "Eliminar regla",
        actionDefaultBehavior: "Comportamiento predeterminado",
        actionForceExpanded: "Forzar expandido",
        actionForceHidden: "Forzar oculto",
        actionPreferIceBar: "Preferir Ice Bar",
        pointsFormat: "%.0f pt"
    )

    static let ca = MenuBarTrayAutomationStrings(
        cardTitle: "Automatització i regles de pantalla",
        autoExpandWideTitle: "Expandir automàticament en pantalles amples",
        autoExpandWideCaption: "Manté expandits els elements ocults de la barra de menús quan la pantalla activa arriba a l’amplada mínima.",
        wideThresholdTitle: "Amplada mínima de pantalla",
        autoIceBarNotchTitle: "Preferir Ice Bar en pantalles amb osca",
        autoIceBarNotchCaption: "Mostra automàticament els elements ocults a la Ice Bar flotant en pantalles amb osca de càmera.",
        suppressFullscreenTitle: "Suprimir activadors en pantalla completa",
        suppressFullscreenCaption: "Ignora els activadors de pas del punter, desplaçament i clic mentre una app ocupa la pantalla completa.",
        expandBatteryTitle: "Expandir amb bateria",
        expandBatteryCaption: "Manté visibles els elements de la barra de menús en bateria per tenir els indicadors d’energia a mà.",
        hideFocusTitle: "Mantenir ocult durant Concentració",
        hideFocusCaption: "Manté plegats els elements ocults mentre Concentració o No molestar està actiu.",
        perDisplayProfilesTitle: "Perfils per pantalla",
        perDisplayProfilesCaption: "Aplica automàticament una regla desada quan la barra de menús passa a una pantalla coincident.",
        saveCurrentDisplayButton: "Desar pantalla actual",
        noDisplayProfiles: "Encara no hi ha cap perfil de pantalla desat.",
        appRulesTitle: "Regles d’app en primer pla",
        appRulesCaption: "Substitueix la visibilitat de la barra de menús o el comportament d’Ice Bar quan una app triada és al davant.",
        addAppRuleButton: "Afegir app",
        noAppRules: "Encara no hi ha cap regla d’app configurada.",
        noRunningApps: "No hi ha més apps en execució disponibles.",
        removeRuleButton: "Eliminar regla",
        actionDefaultBehavior: "Comportament per defecte",
        actionForceExpanded: "Forçar expandit",
        actionForceHidden: "Forçar ocult",
        actionPreferIceBar: "Preferir Ice Bar",
        pointsFormat: "%.0f pt"
    )

    static let sk = MenuBarTrayAutomationStrings(
        cardTitle: "Automatizácia a pravidlá displejov",
        autoExpandWideTitle: "Automaticky rozbaliť na širokých displejoch",
        autoExpandWideCaption: "Ponechá skryté položky lišty rozbalené vždy, keď aktívny displej dosiahne minimálnu šírku.",
        wideThresholdTitle: "Minimálna šírka displeja",
        autoIceBarNotchTitle: "Uprednostniť Ice Bar na displejoch s výrezom",
        autoIceBarNotchCaption: "Automaticky zobrazí skryté položky v plávajúcej lište Ice Bar na obrazovkách s výrezom kamery.",
        suppressFullscreenTitle: "Potlačiť spúšťače na celej obrazovke",
        suppressFullscreenCaption: "Ignoruje ukázanie kurzorom, rolovanie a kliknutia, keď obrazovku zaberá aplikácia na celú obrazovku.",
        expandBatteryTitle: "Rozbaliť pri napájaní z batérie",
        expandBatteryCaption: "Ponechá položky lišty viditeľné pri prevádzke na batériu, aby boli indikátory napájania poruke.",
        hideFocusTitle: "Ponechať skryté počas režimu Sústredenie",
        hideFocusCaption: "Ponechá skryté položky zbalené, kým je aktívny režim Sústredenie alebo Nerušiť.",
        perDisplayProfilesTitle: "Profily pre jednotlivé displeje",
        perDisplayProfilesCaption: "Automaticky použije uložené pravidlo viditeľnosti pri presune lišty na zhodný displej.",
        saveCurrentDisplayButton: "Uložiť aktuálny displej",
        noDisplayProfiles: "Zatiaľ nie sú uložené žiadne profily displejov.",
        appRulesTitle: "Pravidlá pre aktívnu aplikáciu",
        appRulesCaption: "Prepíše viditeľnosť lišty alebo správanie Ice Bar, keď je vybraná aplikácia v popredí.",
        addAppRuleButton: "Pridať aplikáciu",
        noAppRules: "Zatiaľ nie sú nastavené žiadne pravidlá aplikácií.",
        noRunningApps: "Žiadne ďalšie spustené aplikácie nie sú dostupné.",
        removeRuleButton: "Odstrániť pravidlo",
        actionDefaultBehavior: "Predvolené správanie",
        actionForceExpanded: "Vynútiť rozbalenie",
        actionForceHidden: "Vynútiť skrytie",
        actionPreferIceBar: "Uprednostniť Ice Bar",
        pointsFormat: "%.0f pt"
    )

    static let cs = MenuBarTrayAutomationStrings(
        cardTitle: "Automatizace a pravidla displejů",
        autoExpandWideTitle: "Automaticky rozbalit na širokých displejích",
        autoExpandWideCaption: "Ponechá skryté položky řádku nabídek rozbalené vždy, když aktivní displej dosáhne minimální šířky.",
        wideThresholdTitle: "Minimální šířka displeje",
        autoIceBarNotchTitle: "Upřednostnit Ice Bar na displejích s výřezem",
        autoIceBarNotchCaption: "Automaticky směruje skryté položky do plovoucí lišty Ice Bar na obrazovkách s výřezem kamery.",
        suppressFullscreenTitle: "Potlačit spouštěče v režimu celé obrazovky",
        suppressFullscreenCaption: "Ignoruje najetí kurzorem, rolování a kliknutí, dokud obrazovku zabírá aplikace přes celou obrazovku.",
        expandBatteryTitle: "Rozbalit při napájení z baterie",
        expandBatteryCaption: "Ponechá položky řádku nabídek viditelné při běhu na baterii, aby indikátory napájení zůstaly po ruce.",
        hideFocusTitle: "Ponechat skryté během Soustředění",
        hideFocusCaption: "Ponechá skryté položky sbalené, dokud je aktivní Soustředění nebo režim Nerušit.",
        perDisplayProfilesTitle: "Profily podle displeje",
        perDisplayProfilesCaption: "Automaticky použije uložené pravidlo viditelnosti, když se řádek nabídek přesune na odpovídající displej.",
        saveCurrentDisplayButton: "Uložit aktuální displej",
        noDisplayProfiles: "Zatím nejsou uložené žádné profily displejů.",
        appRulesTitle: "Pravidla pro aktivní aplikaci",
        appRulesCaption: "Přepíše viditelnost řádku nabídek nebo chování Ice Bar, kdykoli je vybraná aplikace v popředí.",
        addAppRuleButton: "Přidat aplikaci",
        noAppRules: "Zatím nejsou nastavená žádná pravidla aplikací.",
        noRunningApps: "Žádné další spuštěné aplikace nejsou k dispozici.",
        removeRuleButton: "Odebrat pravidlo",
        actionDefaultBehavior: "Výchozí chování",
        actionForceExpanded: "Vynutit rozbalení",
        actionForceHidden: "Vynutit skrytí",
        actionPreferIceBar: "Upřednostnit Ice Bar",
        pointsFormat: "%.0f pt"
    )

    static let de = MenuBarTrayAutomationStrings(
        cardTitle: "Automation und Display-Regeln",
        autoExpandWideTitle: "Auf breiten Displays automatisch ausklappen",
        autoExpandWideCaption: "Hält ausgeblendete Menüleistenobjekte sichtbar, sobald das aktive Display die Mindestbreite erreicht.",
        wideThresholdTitle: "Minimale Displaybreite",
        autoIceBarNotchTitle: "Ice Bar auf Displays mit Notch bevorzugen",
        autoIceBarNotchCaption: "Zeigt ausgeblendete Objekte auf Bildschirmen mit Kameraaussparung automatisch in der schwebenden Ice Bar.",
        suppressFullscreenTitle: "Auslöser im Vollbild unterdrücken",
        suppressFullscreenCaption: "Ignoriert Zeiger-, Scroll- und Klick-Auslöser, solange eine App im Vollbildmodus läuft.",
        expandBatteryTitle: "Im Batteriebetrieb ausklappen",
        expandBatteryCaption: "Hält Menüleistenobjekte im Akkubetrieb sichtbar, damit Energieanzeigen direkt erreichbar bleiben.",
        hideFocusTitle: "Während Fokus ausgeblendet lassen",
        hideFocusCaption: "Lässt ausgeblendete Menüleistenobjekte eingeklappt, solange Fokus oder Nicht stören aktiv ist.",
        perDisplayProfilesTitle: "Profile pro Display",
        perDisplayProfilesCaption: "Wendet automatisch eine gespeicherte Regel an, sobald die Menüleiste auf ein passendes Display wechselt.",
        saveCurrentDisplayButton: "Aktuelles Display sichern",
        noDisplayProfiles: "Noch keine Display-Profile gespeichert.",
        appRulesTitle: "Regeln für aktive App",
        appRulesCaption: "Überschreibt die Sichtbarkeit der Menüleiste oder das Ice-Bar-Verhalten, wenn eine gewählte App im Vordergrund ist.",
        addAppRuleButton: "App hinzufügen",
        noAppRules: "Noch keine App-Regeln eingerichtet.",
        noRunningApps: "Keine weiteren geöffneten Apps verfügbar.",
        removeRuleButton: "Regel entfernen",
        actionDefaultBehavior: "Standardverhalten",
        actionForceExpanded: "Immer ausklappen",
        actionForceHidden: "Immer ausblenden",
        actionPreferIceBar: "Ice Bar bevorzugen",
        pointsFormat: "%.0f pt"
    )

    static let fr = MenuBarTrayAutomationStrings(
        cardTitle: "Automatisation et règles d’affichage",
        autoExpandWideTitle: "Déplier automatiquement sur grand écran",
        autoExpandWideCaption: "Garde les éléments masqués visibles en ligne dès que l’écran actif atteint la largeur minimale.",
        wideThresholdTitle: "Largeur minimale de l’écran",
        autoIceBarNotchTitle: "Préférer l’Ice Bar sur écran avec encoche",
        autoIceBarNotchCaption: "Affiche automatiquement les éléments masqués dans l’Ice Bar flottante sur les écrans dotés d’une encoche.",
        suppressFullscreenTitle: "Désactiver les déclencheurs en plein écran",
        suppressFullscreenCaption: "Ignore le survol, le défilement et les clics lorsqu’une app ou un espace plein écran occupe l’écran.",
        expandBatteryTitle: "Déplier sur batterie",
        expandBatteryCaption: "Garde les éléments de la barre des menus visibles sur batterie afin de garder l’état d’alimentation à portée.",
        hideFocusTitle: "Garder masqué pendant Concentration",
        hideFocusCaption: "Garde les éléments masqués repliés tant que Concentration ou Ne pas déranger est actif.",
        perDisplayProfilesTitle: "Profils par écran",
        perDisplayProfilesCaption: "Applique automatiquement une règle enregistrée lorsque la barre des menus passe sur un écran correspondant.",
        saveCurrentDisplayButton: "Enregistrer l’écran actuel",
        noDisplayProfiles: "Aucun profil d’écran enregistré pour le moment.",
        appRulesTitle: "Règles par app au premier plan",
        appRulesCaption: "Remplace la visibilité de la barre des menus ou le comportement de l’Ice Bar dès qu’une app choisie est active.",
        addAppRuleButton: "Ajouter une app",
        noAppRules: "Aucune règle d’app configurée pour le moment.",
        noRunningApps: "Aucune autre app ouverte disponible.",
        removeRuleButton: "Supprimer la règle",
        actionDefaultBehavior: "Comportement par défaut",
        actionForceExpanded: "Forcer déplié",
        actionForceHidden: "Forcer masqué",
        actionPreferIceBar: "Préférer l’Ice Bar",
        pointsFormat: "%.0f\u{00A0}pt"
    )

    static let it = MenuBarTrayAutomationStrings(
        cardTitle: "Automazione e regole schermo",
        autoExpandWideTitle: "Espandi automaticamente su schermi larghi",
        autoExpandWideCaption: "Mantiene espansi nella barra dei menu gli elementi nascosti quando lo schermo attivo raggiunge la larghezza minima.",
        wideThresholdTitle: "Larghezza minima dello schermo",
        autoIceBarNotchTitle: "Preferisci Ice Bar su schermi con notch",
        autoIceBarNotchCaption: "Mostra automaticamente gli elementi nascosti nella Ice Bar mobile sugli schermi con notch della fotocamera.",
        suppressFullscreenTitle: "Disattiva attivazioni a tutto schermo",
        suppressFullscreenCaption: "Ignora passaggio del puntatore, scorrimento e clic mentre un’app occupa tutto lo schermo.",
        expandBatteryTitle: "Espandi a batteria",
        expandBatteryCaption: "Mantiene visibili gli elementi della barra dei menu a batteria per tenere a portata gli indicatori energetici.",
        hideFocusTitle: "Mantieni nascosto durante Full immersion",
        hideFocusCaption: "Mantiene compressi gli elementi nascosti mentre Full immersion o Non disturbare è attivo.",
        perDisplayProfilesTitle: "Profili per schermo",
        perDisplayProfilesCaption: "Applica automaticamente una regola salvata quando la barra dei menu passa a uno schermo corrispondente.",
        saveCurrentDisplayButton: "Salva schermo attuale",
        noDisplayProfiles: "Nessun profilo schermo salvato.",
        appRulesTitle: "Regole per app in primo piano",
        appRulesCaption: "Sostituisce la visibilità della barra dei menu o il comportamento di Ice Bar quando un’app scelta è attiva.",
        addAppRuleButton: "Aggiungi app",
        noAppRules: "Nessuna regola app configurata.",
        noRunningApps: "Nessun’altra app aperta disponibile.",
        removeRuleButton: "Rimuovi regola",
        actionDefaultBehavior: "Comportamento predefinito",
        actionForceExpanded: "Forza espansione",
        actionForceHidden: "Forza nascondimento",
        actionPreferIceBar: "Preferisci Ice Bar",
        pointsFormat: "%.0f pt"
    )

    static let ja = MenuBarTrayAutomationStrings(
        cardTitle: "自動化とディスプレイのルール",
        autoExpandWideTitle: "ワイドディスプレイで自動展開",
        autoExpandWideCaption: "アクティブなディスプレイが最小幅以上のとき、非表示のメニューバー項目を自動で展開します。",
        wideThresholdTitle: "最小ディスプレイ幅",
        autoIceBarNotchTitle: "ノッチ付きディスプレイで Ice Bar を優先",
        autoIceBarNotchCaption: "カメラノッチのある画面では、非表示項目をフローティングの Ice Bar に自動で表示します。",
        suppressFullscreenTitle: "フルスクリーン時にトリガーを無効化",
        suppressFullscreenCaption: "フルスクリーンアプリまたは操作スペースの表示中は、ホバー・スクロール・クリックのトリガーを無視します。",
        expandBatteryTitle: "バッテリー駆動時に展開",
        expandBatteryCaption: "バッテリー使用中に電源インジケータを確認しやすいよう、メニューバー項目を表示したままにします。",
        hideFocusTitle: "集中モード中は非表示を維持",
        hideFocusCaption: "集中モードやおやすみモードが有効な間は、非表示のメニューバー項目を折りたたんだままにします。",
        perDisplayProfilesTitle: "ディスプレイ別プロファイル",
        perDisplayProfilesCaption: "メニューバーが一致するディスプレイに移動したとき、保存済みの表示ルールを自動適用します。",
        saveCurrentDisplayButton: "現在のディスプレイを保存",
        noDisplayProfiles: "保存されたディスプレイプロファイルはありません。",
        appRulesTitle: "最前面アプリのルール",
        appRulesCaption: "指定したアプリが最前面にあるとき、メニューバーの表示状態や Ice Bar の動作を上書きします。",
        addAppRuleButton: "アプリを追加",
        noAppRules: "アプリルールはまだ設定されていません。",
        noRunningApps: "追加できる起動中のアプリはありません。",
        removeRuleButton: "ルールを削除",
        actionDefaultBehavior: "デフォルト動作",
        actionForceExpanded: "常に展開",
        actionForceHidden: "常に非表示",
        actionPreferIceBar: "Ice Bar を優先",
        pointsFormat: "%.0f pt"
    )

    static let ko = MenuBarTrayAutomationStrings(
        cardTitle: "자동화 및 디스플레이 규칙",
        autoExpandWideTitle: "와이드 디스플레이에서 자동 펼치기",
        autoExpandWideCaption: "활성 디스플레이가 최소 너비 이상이면 숨겨진 메뉴 막대 항목을 인라인으로 펼쳐 둡니다.",
        wideThresholdTitle: "최소 디스플레이 너비",
        autoIceBarNotchTitle: "노치 디스플레이에서 Ice Bar 우선 사용",
        autoIceBarNotchCaption: "카메라 노치가 있는 화면에서는 숨겨진 항목을 플로팅 Ice Bar로 자동 표시합니다.",
        suppressFullscreenTitle: "전체 화면에서 트리거 억제",
        suppressFullscreenCaption: "전체 화면 앱이나 스페이스가 화면을 차지할 때 마우스 올리기, 스크롤 및 클릭 트리거를 무시합니다.",
        expandBatteryTitle: "배터리 전원에서 펼치기",
        expandBatteryCaption: "배터리 사용 중 전원 표시기를 바로 확인할 수 있도록 메뉴 막대 항목을 표시 상태로 유지합니다.",
        hideFocusTitle: "집중 모드 중 숨김 유지",
        hideFocusCaption: "집중 모드 또는 방해 금지 모드가 켜져 있는 동안 숨겨진 메뉴 막대 항목을 접힌 상태로 유지합니다.",
        perDisplayProfilesTitle: "디스플레이별 프로필",
        perDisplayProfilesCaption: "메뉴 막대가 일치하는 디스플레이로 이동하면 저장된 표시 규칙을 자동으로 적용합니다.",
        saveCurrentDisplayButton: "현재 디스플레이 저장",
        noDisplayProfiles: "저장된 디스플레이 프로필이 아직 없습니다.",
        appRulesTitle: "전면 앱 규칙",
        appRulesCaption: "선택한 앱이 맨 앞에 있을 때 메뉴 막대 표시 상태 또는 Ice Bar 동작을 재정의합니다.",
        addAppRuleButton: "앱 추가",
        noAppRules: "설정된 앱 규칙이 아직 없습니다.",
        noRunningApps: "추가할 수 있는 실행 중인 앱이 없습니다.",
        removeRuleButton: "규칙 제거",
        actionDefaultBehavior: "기본 동작",
        actionForceExpanded: "항상 펼치기",
        actionForceHidden: "항상 숨기기",
        actionPreferIceBar: "Ice Bar 우선",
        pointsFormat: "%.0f pt"
    )

    static let zhHans = MenuBarTrayAutomationStrings(
        cardTitle: "自动化与显示器规则",
        autoExpandWideTitle: "在宽屏显示器上自动展开",
        autoExpandWideCaption: "当活动显示器达到最小宽度时，自动保持隐藏的菜单栏项目内联展开。",
        wideThresholdTitle: "最小显示器宽度",
        autoIceBarNotchTitle: "在刘海屏上优先使用 Ice Bar",
        autoIceBarNotchCaption: "在带摄像头刘海的屏幕上，自动将隐藏项目路由至悬浮 Ice Bar。",
        suppressFullscreenTitle: "全屏时抑制触发器",
        suppressFullscreenCaption: "当全屏应用或空间占用屏幕时，忽略悬停、滚动和点击触发器。",
        expandBatteryTitle: "使用电池时展开",
        expandBatteryCaption: "使用电池供电时保持菜单栏项目可见，便于随时查看电源指示。",
        hideFocusTitle: "专注模式期间保持隐藏",
        hideFocusCaption: "开启专注模式或勿扰模式时，保持隐藏的菜单栏项目处于折叠状态。",
        perDisplayProfilesTitle: "按显示器配置规则",
        perDisplayProfilesCaption: "菜单栏切换到匹配的显示器时，自动应用已保存的显示规则。",
        saveCurrentDisplayButton: "保存当前显示器",
        noDisplayProfiles: "尚未保存任何显示器配置。",
        appRulesTitle: "前台应用规则",
        appRulesCaption: "当所选应用位于前台时，覆盖菜单栏可见性或 Ice Bar 行为。",
        addAppRuleButton: "添加应用",
        noAppRules: "尚未配置任何应用规则。",
        noRunningApps: "没有其他正在运行的应用可供添加。",
        removeRuleButton: "移除规则",
        actionDefaultBehavior: "默认行为",
        actionForceExpanded: "强制展开",
        actionForceHidden: "强制隐藏",
        actionPreferIceBar: "优先 Ice Bar",
        pointsFormat: "%.0f pt"
    )

    static let zhTW = MenuBarTrayAutomationStrings(
        cardTitle: "自動化與顯示器規則",
        autoExpandWideTitle: "在寬螢幕顯示器上自動展開",
        autoExpandWideCaption: "當作用中顯示器達到最小寬度時，自動保持隱藏的選單列項目內嵌展開。",
        wideThresholdTitle: "最小顯示器寬度",
        autoIceBarNotchTitle: "在瀏海螢幕上優先使用 Ice Bar",
        autoIceBarNotchCaption: "在配有相機瀏海的螢幕上，自動將隱藏項目導向懸浮 Ice Bar。",
        suppressFullscreenTitle: "全螢幕時抑制觸發器",
        suppressFullscreenCaption: "當全螢幕 App 或空間佔用螢幕時，忽略懸停、捲動與點按觸發器。",
        expandBatteryTitle: "使用電池時展開",
        expandBatteryCaption: "以電池供電時保持選單列項目可見，方便隨時查看電源狀態。",
        hideFocusTitle: "專注模式期間保持隱藏",
        hideFocusCaption: "開啟專注模式或勿擾模式時，保持隱藏的選單列項目處於收合狀態。",
        perDisplayProfilesTitle: "依顯示器設定檔",
        perDisplayProfilesCaption: "當選單列移至相符的顯示器時，自動套用已儲存的顯示規則。",
        saveCurrentDisplayButton: "儲存目前顯示器",
        noDisplayProfiles: "尚未儲存任何顯示器設定檔。",
        appRulesTitle: "前景 App 規則",
        appRulesCaption: "當所選 App 位於前景時，覆寫選單列可見度或 Ice Bar 行為。",
        addAppRuleButton: "加入 App",
        noAppRules: "尚未設定任何 App 規則。",
        noRunningApps: "沒有其他執行中的 App 可供加入。",
        removeRuleButton: "移除規則",
        actionDefaultBehavior: "預設行為",
        actionForceExpanded: "強制展開",
        actionForceHidden: "強制隱藏",
        actionPreferIceBar: "優先 Ice Bar",
        pointsFormat: "%.0f pt"
    )

    static let zhHK = MenuBarTrayAutomationStrings(
        cardTitle: "自動化同顯示器規則",
        autoExpandWideTitle: "喺闊螢幕顯示器自動展開",
        autoExpandWideCaption: "當使用中顯示器達到最小闊度時，自動保持隱藏嘅選單列項目展開。",
        wideThresholdTitle: "最小顯示器闊度",
        autoIceBarNotchTitle: "喺瀏海螢幕優先使用 Ice Bar",
        autoIceBarNotchCaption: "喺設有相機瀏海嘅螢幕上，自動將隱藏項目顯示喺懸浮 Ice Bar。",
        suppressFullscreenTitle: "全螢幕時停用觸發器",
        suppressFullscreenCaption: "當全螢幕 App 或空間佔用螢幕時，忽略游標懸停、捲動同點按觸發。",
        expandBatteryTitle: "用電池時展開",
        expandBatteryCaption: "用電池供電時保持選單列項目可見，方便隨時睇到電量指示。",
        hideFocusTitle: "專注模式期間保持隱藏",
        hideFocusCaption: "開啟專注模式或請勿打擾時，保持隱藏嘅選單列項目收埋。",
        perDisplayProfilesTitle: "逐個顯示器設定檔",
        perDisplayProfilesCaption: "當選單列切換到相符顯示器時，自動套用已儲存嘅顯示規則。",
        saveCurrentDisplayButton: "儲存目前顯示器",
        noDisplayProfiles: "仲未儲存任何顯示器設定檔。",
        appRulesTitle: "前景 App 規則",
        appRulesCaption: "當揀選嘅 App 處於前景時，覆蓋選單列顯示狀態或者 Ice Bar 行為。",
        addAppRuleButton: "加入 App",
        noAppRules: "仲未設定任何 App 規則。",
        noRunningApps: "冇其他執行緊嘅 App 可以加入。",
        removeRuleButton: "移除規則",
        actionDefaultBehavior: "預設行為",
        actionForceExpanded: "強制展開",
        actionForceHidden: "強制隱藏",
        actionPreferIceBar: "優先 Ice Bar",
        pointsFormat: "%.0f pt"
    )

    static let uk = MenuBarTrayAutomationStrings(
        cardTitle: "Автоматизація та правила дисплеїв",
        autoExpandWideTitle: "Авторозгортання на широких дисплеях",
        autoExpandWideCaption: "Тримає приховані елементи смуги меню розгорнутими, коли ширина активного дисплея досягає мінімального порогу.",
        wideThresholdTitle: "Мінімальна ширина дисплея",
        autoIceBarNotchTitle: "Надавати перевагу Ice Bar на дисплеях із вирізом",
        autoIceBarNotchCaption: "Автоматично показує приховані елементи у плаваючій панелі Ice Bar на екранах із вирізом камери.",
        suppressFullscreenTitle: "Пригнічувати тригери в повноекранному режимі",
        suppressFullscreenCaption: "Ігнорує наведення, прокручування та натискання, доки екран займає повноекранна програма.",
        expandBatteryTitle: "Розгортати при роботі від батареї",
        expandBatteryCaption: "Залишає елементи смуги меню видимими від батареї, щоб індикатори живлення були під рукою.",
        hideFocusTitle: "Залишати прихованим під час Зосередження",
        hideFocusCaption: "Залишає приховані елементи згорнутими, доки активний режим Зосередження або Не турбувати.",
        perDisplayProfilesTitle: "Профілі для кожного дисплея",
        perDisplayProfilesCaption: "Автоматично застосовує збережене правило видимості, коли смуга меню переходить на відповідний дисплей.",
        saveCurrentDisplayButton: "Зберегти поточний дисплей",
        noDisplayProfiles: "Профілі дисплеїв ще не збережено.",
        appRulesTitle: "Правила для активної програми",
        appRulesCaption: "Перевизначає видимість смуги меню або поведінку Ice Bar, коли вибрана програма на передньому плані.",
        addAppRuleButton: "Додати програму",
        noAppRules: "Правила для програм ще не налаштовано.",
        noRunningApps: "Немає інших запущених програм.",
        removeRuleButton: "Вилучити правило",
        actionDefaultBehavior: "Поведінка за замовчуванням",
        actionForceExpanded: "Завжди розгорнуто",
        actionForceHidden: "Завжди приховано",
        actionPreferIceBar: "Перевага Ice Bar",
        pointsFormat: "%.0f пт"
    )
}
