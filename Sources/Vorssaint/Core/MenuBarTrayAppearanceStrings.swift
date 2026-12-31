// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct MenuBarTrayAppearanceStrings {
    let cardTitle: String
    let previewLabel: String
    let enableToggle: String
    let enableCaption: String

    let shapeLabel: String
    let shapeNone: String
    let shapeFullRounded: String
    let shapeSplit: String
    let cornerRadiusLabel: String

    let tintEnableToggle: String
    let tintEnableCaption: String
    let tintKindLabel: String
    let tintKindSolid: String
    let tintKindGradient: String
    let tintColorLabel: String
    let tintStartColorLabel: String
    let tintEndColorLabel: String
    let tintOpacityLabel: String

    let borderEnableToggle: String
    let borderEnableCaption: String
    let borderColorLabel: String
    let borderWidthLabel: String

    let shadowEnableToggle: String
    let shadowEnableCaption: String

    let screenCornersToggle: String
    let screenCornersCaption: String
    let screenCornerRadiusLabel: String

    let rightClickToggle: String
    let rightClickCaption: String

    let percentFormat: String
    let pointsIntFormat: String
    let pointsDecimalFormat: String

    func percent(_ value: Int, locale: Locale) -> String {
        String(format: percentFormat, locale: locale, value)
    }

    func points(_ value: Int, locale: Locale) -> String {
        String(format: pointsIntFormat, locale: locale, value)
    }

    func points(_ value: Double, locale: Locale) -> String {
        String(format: pointsDecimalFormat, locale: locale, value)
    }
}

extension FeatureStrings {
    static func menuBarTrayAppearance(_ language: AppLanguage) -> MenuBarTrayAppearanceStrings {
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

extension MenuBarTrayAppearanceStrings {
    static let enUS = MenuBarTrayAppearanceStrings(
        cardTitle: "Menu bar appearance",
        previewLabel: "Preview",
        enableToggle: "Enable appearance overlay",
        enableCaption: "Style the menu bar with a non-interactive overlay that hides automatically in full screen.",
        shapeLabel: "Shape",
        shapeNone: "None",
        shapeFullRounded: "Rounded",
        shapeSplit: "Split",
        cornerRadiusLabel: "Corner radius",
        tintEnableToggle: "Tint",
        tintEnableCaption: "Fill the menu bar with a solid color or horizontal gradient.",
        tintKindLabel: "Tint style",
        tintKindSolid: "Solid",
        tintKindGradient: "Gradient",
        tintColorLabel: "Tint color",
        tintStartColorLabel: "Start color",
        tintEndColorLabel: "End color",
        tintOpacityLabel: "Opacity",
        borderEnableToggle: "Border",
        borderEnableCaption: "Draw a crisp outline along the menu bar or capsule edge.",
        borderColorLabel: "Border color",
        borderWidthLabel: "Border width",
        shadowEnableToggle: "Shadow",
        shadowEnableCaption: "Add a subtle drop shadow below the menu bar.",
        screenCornersToggle: "Round bottom screen corners",
        screenCornersCaption: "Mask the lower display corners to match a rounded screen profile.",
        screenCornerRadiusLabel: "Bottom corner radius",
        rightClickToggle: "Right-click empty menu bar to toggle",
        rightClickCaption: "Right-click an empty spot in the menu bar to turn the appearance overlay on or off.",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let nl = MenuBarTrayAppearanceStrings(
        cardTitle: "Weergave van menubalk",
        previewLabel: "Voorbeeld",
        enableToggle: "Weergave-overlay inschakelen",
        enableCaption: "Geef de menubalk stijl met een niet-interactieve overlay die automatisch verbergt op volledig scherm.",
        shapeLabel: "Vorm",
        shapeNone: "Geen",
        shapeFullRounded: "Afgerond",
        shapeSplit: "Gesplitst",
        cornerRadiusLabel: "Hoekradius",
        tintEnableToggle: "Tint",
        tintEnableCaption: "Vul de menubalk met een effen kleur of een horizontaal verloop.",
        tintKindLabel: "Tintstijl",
        tintKindSolid: "Effen",
        tintKindGradient: "Verloop",
        tintColorLabel: "Tintkleur",
        tintStartColorLabel: "Beginkleur",
        tintEndColorLabel: "Eindkleur",
        tintOpacityLabel: "Dekking",
        borderEnableToggle: "Rand",
        borderEnableCaption: "Teken een scherpe rand langs de menubalk of de capsulevorm.",
        borderColorLabel: "Randkleur",
        borderWidthLabel: "Randdikte",
        shadowEnableToggle: "Schaduw",
        shadowEnableCaption: "Voeg een subtiele slagschaduw onder de menubalk toe.",
        screenCornersToggle: "Onderste schermhoeken afronden",
        screenCornersCaption: "Maskeer de onderste schermhoeken zodat ze aansluiten bij een afgerond schermprofiel.",
        screenCornerRadiusLabel: "Radius onderste hoeken",
        rightClickToggle: "Rechtsklikken op lege menubalk om te schakelen",
        rightClickCaption: "Klik met rechts op een lege plek in de menubalk om de weergave-overlay aan of uit te zetten.",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let ptBR = MenuBarTrayAppearanceStrings(
        cardTitle: "Aparência da barra de menus",
        previewLabel: "Pré-visualização",
        enableToggle: "Ativar sobreposição de aparência",
        enableCaption: "Personalize a barra de menus com uma sobreposição não interativa que se oculta automaticamente em tela cheia.",
        shapeLabel: "Formato",
        shapeNone: "Nenhum",
        shapeFullRounded: "Arredondado",
        shapeSplit: "Dividido",
        cornerRadiusLabel: "Raio dos cantos",
        tintEnableToggle: "Coloração",
        tintEnableCaption: "Preencha a barra de menus com uma cor sólida ou um gradiente horizontal.",
        tintKindLabel: "Estilo da coloração",
        tintKindSolid: "Sólido",
        tintKindGradient: "Gradiente",
        tintColorLabel: "Cor da coloração",
        tintStartColorLabel: "Cor inicial",
        tintEndColorLabel: "Cor final",
        tintOpacityLabel: "Opacidade",
        borderEnableToggle: "Borda",
        borderEnableCaption: "Desenhe um contorno nítido ao longo da barra de menus ou da cápsula.",
        borderColorLabel: "Cor da borda",
        borderWidthLabel: "Espessura da borda",
        shadowEnableToggle: "Sombra",
        shadowEnableCaption: "Adicione uma sombra sutil abaixo da barra de menus.",
        screenCornersToggle: "Arredondar cantos inferiores da tela",
        screenCornersCaption: "Mascare os cantos inferiores do monitor para combinar com um perfil de tela arredondado.",
        screenCornerRadiusLabel: "Raio dos cantos inferiores",
        rightClickToggle: "Clique direito na área vazia para alternar",
        rightClickCaption: "Clique com o botão direito em um espaço vazio da barra de menus para ativar ou desativar a sobreposição.",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let tr = MenuBarTrayAppearanceStrings(
        cardTitle: "Menü çubuğu görünümü",
        previewLabel: "Önizleme",
        enableToggle: "Görünüm katmanını etkinleştir",
        enableCaption: "Tam ekranda otomatik olarak gizlenen etkileşimsiz bir katmanla menü çubuğunu biçimlendirin.",
        shapeLabel: "Şekil",
        shapeNone: "Yok",
        shapeFullRounded: "Yuvarlatılmış",
        shapeSplit: "Bölünmüş",
        cornerRadiusLabel: "Köşe yarıçapı",
        tintEnableToggle: "Renk tonu",
        tintEnableCaption: "Menü çubuğunu düz bir renk veya yatay geçiş ile doldurun.",
        tintKindLabel: "Ton stili",
        tintKindSolid: "Düz",
        tintKindGradient: "Geçiş",
        tintColorLabel: "Ton rengi",
        tintStartColorLabel: "Başlangıç rengi",
        tintEndColorLabel: "Bitiş rengi",
        tintOpacityLabel: "Opaklık",
        borderEnableToggle: "Kenarlık",
        borderEnableCaption: "Menü çubuğu veya kapsül kenarı boyunca net bir çizgi çizin.",
        borderColorLabel: "Kenarlık rengi",
        borderWidthLabel: "Kenarlık kalınlığı",
        shadowEnableToggle: "Gölge",
        shadowEnableCaption: "Menü çubuğunun altına hafif bir gölge ekleyin.",
        screenCornersToggle: "Alt ekran köşelerini yuvarlat",
        screenCornersCaption: "Yuvarlatılmış ekran profiline uyması için alt ekran köşelerini maskeleyin.",
        screenCornerRadiusLabel: "Alt köşe yarıçapı",
        rightClickToggle: "Boş menü çubuğuna sağ tıklayarak değiştir",
        rightClickCaption: "Görünüm katmanını açmak veya kapatmak için menü çubuğundaki boş bir alana sağ tıklayın.",
        percentFormat: "%%%d",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let ru = MenuBarTrayAppearanceStrings(
        cardTitle: "Оформление строки меню",
        previewLabel: "Предпросмотр",
        enableToggle: "Включить слой оформления",
        enableCaption: "Оформляйте строку меню с помощью неинтерактивного слоя, который автоматически скрывается в полноэкранном режиме.",
        shapeLabel: "Форма",
        shapeNone: "Нет",
        shapeFullRounded: "Скруглённая",
        shapeSplit: "Разделённая",
        cornerRadiusLabel: "Радиус скругления",
        tintEnableToggle: "Оттенок",
        tintEnableCaption: "Залейте строку меню сплошным цветом или горизонтальным градиентом.",
        tintKindLabel: "Тип заливки",
        tintKindSolid: "Сплошная",
        tintKindGradient: "Градиент",
        tintColorLabel: "Цвет заливки",
        tintStartColorLabel: "Начальный цвет",
        tintEndColorLabel: "Конечный цвет",
        tintOpacityLabel: "Непрозрачность",
        borderEnableToggle: "Рамка",
        borderEnableCaption: "Нарисуйте чёткий контур вдоль строки меню или капсулы.",
        borderColorLabel: "Цвет рамки",
        borderWidthLabel: "Толщина рамки",
        shadowEnableToggle: "Тень",
        shadowEnableCaption: "Добавьте мягкую тень под строкой меню.",
        screenCornersToggle: "Скруглять нижние углы экрана",
        screenCornersCaption: "Маскируйте нижние углы дисплея под скруглённый профиль экрана.",
        screenCornerRadiusLabel: "Радиус нижних углов",
        rightClickToggle: "Переключать правым кликом по пустой области",
        rightClickCaption: "Нажмите правой кнопкой мыши по пустому месту строки меню, чтобы включить или выключить слой оформления.",
        percentFormat: "%d%%",
        pointsIntFormat: "%d пт",
        pointsDecimalFormat: "%.1f пт"
    )

    static let es = MenuBarTrayAppearanceStrings(
        cardTitle: "Apariencia de la barra de menús",
        previewLabel: "Vista previa",
        enableToggle: "Activar capa de apariencia",
        enableCaption: "Personaliza la barra de menús con una capa no interactiva que se oculta automáticamente en pantalla completa.",
        shapeLabel: "Forma",
        shapeNone: "Ninguna",
        shapeFullRounded: "Redondeada",
        shapeSplit: "Dividida",
        cornerRadiusLabel: "Radio de esquina",
        tintEnableToggle: "Tinte",
        tintEnableCaption: "Rellena la barra de menús con un color sólido o un degradado horizontal.",
        tintKindLabel: "Estilo de tinte",
        tintKindSolid: "Sólido",
        tintKindGradient: "Degradado",
        tintColorLabel: "Color del tinte",
        tintStartColorLabel: "Color inicial",
        tintEndColorLabel: "Color final",
        tintOpacityLabel: "Opacidad",
        borderEnableToggle: "Borde",
        borderEnableCaption: "Dibuja un contorno definido a lo largo de la barra de menús o de la cápsula.",
        borderColorLabel: "Color del borde",
        borderWidthLabel: "Grosor del borde",
        shadowEnableToggle: "Sombra",
        shadowEnableCaption: "Añade una sombra sutil debajo de la barra de menús.",
        screenCornersToggle: "Redondear esquinas inferiores de la pantalla",
        screenCornersCaption: "Enmascara las esquinas inferiores de la pantalla para igualar un perfil redondeado.",
        screenCornerRadiusLabel: "Radio de esquinas inferiores",
        rightClickToggle: "Clic derecho en zona vacía para alternar",
        rightClickCaption: "Haz clic derecho en un espacio vacío de la barra de menús para activar o desactivar la capa de apariencia.",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let ca = MenuBarTrayAppearanceStrings(
        cardTitle: "Aparença de la barra de menús",
        previewLabel: "Previsualització",
        enableToggle: "Activa la capa d’aparença",
        enableCaption: "Dona estil a la barra de menús amb una capa no interactiva que s’amaga automàticament a pantalla completa.",
        shapeLabel: "Forma",
        shapeNone: "Cap",
        shapeFullRounded: "Arrodonida",
        shapeSplit: "Dividida",
        cornerRadiusLabel: "Radi de les cantonades",
        tintEnableToggle: "Tint",
        tintEnableCaption: "Omple la barra de menús amb un color sòlid o un degradat horitzontal.",
        tintKindLabel: "Estil de tint",
        tintKindSolid: "Sòlid",
        tintKindGradient: "Degradat",
        tintColorLabel: "Color del tint",
        tintStartColorLabel: "Color inicial",
        tintEndColorLabel: "Color final",
        tintOpacityLabel: "Opacitat",
        borderEnableToggle: "Vora",
        borderEnableCaption: "Dibuixa un contorn nítid al llarg de la barra de menús o de la càpsula.",
        borderColorLabel: "Color de la vora",
        borderWidthLabel: "Gruix de la vora",
        shadowEnableToggle: "Ombra",
        shadowEnableCaption: "Afegeix una ombra subtil sota la barra de menús.",
        screenCornersToggle: "Arrodoneix les cantonades inferiors de la pantalla",
        screenCornersCaption: "Emmascara les cantonades inferiors de la pantalla perquè encaixin amb un perfil arrodonit.",
        screenCornerRadiusLabel: "Radi de les cantonades inferiors",
        rightClickToggle: "Clic dret a l’espai buit per commutar",
        rightClickCaption: "Fes clic dret en un espai buit de la barra de menús per activar o desactivar la capa d’aparença.",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let sk = MenuBarTrayAppearanceStrings(
        cardTitle: "Vzhľad lišty ponúk",
        previewLabel: "Náhľad",
        enableToggle: "Povoliť prekrytie vzhľadu",
        enableCaption: "Upravte lištu ponúk neinteraktívnym prekrytím, ktoré sa automaticky skryje na celej obrazovke.",
        shapeLabel: "Tvar",
        shapeNone: "Žiadny",
        shapeFullRounded: "Zaoblený",
        shapeSplit: "Rozdelený",
        cornerRadiusLabel: "Polomer rohov",
        tintEnableToggle: "Odtieň",
        tintEnableCaption: "Vyplňte lištu ponúk plnou farbou alebo vodorovným prechodom.",
        tintKindLabel: "Štýl odtieňa",
        tintKindSolid: "Plný",
        tintKindGradient: "Prechod",
        tintColorLabel: "Farba odtieňa",
        tintStartColorLabel: "Počiatočná farba",
        tintEndColorLabel: "Koncová farba",
        tintOpacityLabel: "Krytie",
        borderEnableToggle: "Orámovanie",
        borderEnableCaption: "Nakreslite ostrý obrys pozdĺž lišty ponúk alebo kapsuly.",
        borderColorLabel: "Farba orámovania",
        borderWidthLabel: "Hrúbka orámovania",
        shadowEnableToggle: "Tieň",
        shadowEnableCaption: "Pridajte jemný tieň pod lištu ponúk.",
        screenCornersToggle: "Zaobliť spodné rohy obrazovky",
        screenCornersCaption: "Zamaskujte spodné rohy displeja tak, aby ladili so zaobleným profilom obrazovky.",
        screenCornerRadiusLabel: "Polomer spodných rohov",
        rightClickToggle: "Prepnúť pravým kliknutím na prázdne miesto",
        rightClickCaption: "Kliknutím pravým tlačidlom na prázdne miesto v lište ponúk zapnete alebo vypnete prekrytie vzhľadu.",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let cs = MenuBarTrayAppearanceStrings(
        cardTitle: "Vzhled řádku nabídek",
        previewLabel: "Náhled",
        enableToggle: "Povolit překrytí vzhledu",
        enableCaption: "Upravte řádek nabídek neinteraktivním překrytím, které se automaticky skryje na celé obrazovce.",
        shapeLabel: "Tvar",
        shapeNone: "Žádný",
        shapeFullRounded: "Zaoblený",
        shapeSplit: "Rozdělený",
        cornerRadiusLabel: "Poloměr rohů",
        tintEnableToggle: "Odstín",
        tintEnableCaption: "Vyplňte řádek nabídek plnou barvou nebo vodorovným přechodem.",
        tintKindLabel: "Styl odstínu",
        tintKindSolid: "Plný",
        tintKindGradient: "Přechod",
        tintColorLabel: "Barva odstínu",
        tintStartColorLabel: "Počáteční barva",
        tintEndColorLabel: "Koncová barva",
        tintOpacityLabel: "Krytí",
        borderEnableToggle: "Ohraničení",
        borderEnableCaption: "Nakreslete ostrý obrys podél řádku nabídek nebo kapsle.",
        borderColorLabel: "Barva ohraničení",
        borderWidthLabel: "Šířka ohraničení",
        shadowEnableToggle: "Stín",
        shadowEnableCaption: "Přidejte jemný stín pod řádek nabídek.",
        screenCornersToggle: "Zaoblit spodní rohy obrazovky",
        screenCornersCaption: "Zamaskujte spodní rohy displeje tak, aby ladily se zaobleným profilem obrazovky.",
        screenCornerRadiusLabel: "Poloměr spodních rohů",
        rightClickToggle: "Přepnout pravým kliknutím na prázdné místo",
        rightClickCaption: "Kliknutím pravým tlačítkem na prázdné místo v řádku nabídek zapnete nebo vypnete překrytí vzhledu.",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let de = MenuBarTrayAppearanceStrings(
        cardTitle: "Erscheinungsbild der Menüleiste",
        previewLabel: "Vorschau",
        enableToggle: "Design-Overlay aktivieren",
        enableCaption: "Gestalten Sie die Menüleiste mit einem nicht interaktiven Overlay, das im Vollbild automatisch ausgeblendet wird.",
        shapeLabel: "Form",
        shapeNone: "Keine",
        shapeFullRounded: "Abgerundet",
        shapeSplit: "Geteilt",
        cornerRadiusLabel: "Eckenradius",
        tintEnableToggle: "Färbung",
        tintEnableCaption: "Füllen Sie die Menüleiste mit einer Volltonfarbe oder einem horizontalen Verlauf.",
        tintKindLabel: "Färbungsstil",
        tintKindSolid: "Vollton",
        tintKindGradient: "Verlauf",
        tintColorLabel: "Färbungsfarbe",
        tintStartColorLabel: "Startfarbe",
        tintEndColorLabel: "Endfarbe",
        tintOpacityLabel: "Deckkraft",
        borderEnableToggle: "Rahmen",
        borderEnableCaption: "Zeichnen Sie eine klare Kontur entlang der Menüleiste oder der Kapsel.",
        borderColorLabel: "Rahmenfarbe",
        borderWidthLabel: "Rahmenbreite",
        shadowEnableToggle: "Schatten",
        shadowEnableCaption: "Fügen Sie einen dezenten Schatten unterhalb der Menüleiste hinzu.",
        screenCornersToggle: "Untere Bildschirmecken abrunden",
        screenCornersCaption: "Maskieren Sie die unteren Bildschirmecken passend zu einem abgerundeten Displayprofil.",
        screenCornerRadiusLabel: "Radius der unteren Ecken",
        rightClickToggle: "Rechtsklick auf leere Menüleiste zum Umschalten",
        rightClickCaption: "Klicken Sie mit der rechten Maustaste auf eine freie Stelle in der Menüleiste, um das Design-Overlay umzuschalten.",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let fr = MenuBarTrayAppearanceStrings(
        cardTitle: "Apparence de la barre des menus",
        previewLabel: "Aperçu",
        enableToggle: "Activer la superposition d’apparence",
        enableCaption: "Personnalisez la barre des menus avec une superposition non interactive masquée automatiquement en plein écran.",
        shapeLabel: "Forme",
        shapeNone: "Aucune",
        shapeFullRounded: "Arrondie",
        shapeSplit: "Scindée",
        cornerRadiusLabel: "Rayon des coins",
        tintEnableToggle: "Teinte",
        tintEnableCaption: "Remplissez la barre des menus avec une couleur unie ou un dégradé horizontal.",
        tintKindLabel: "Style de teinte",
        tintKindSolid: "Unie",
        tintKindGradient: "Dégradé",
        tintColorLabel: "Couleur de teinte",
        tintStartColorLabel: "Couleur de début",
        tintEndColorLabel: "Couleur de fin",
        tintOpacityLabel: "Opacité",
        borderEnableToggle: "Bordure",
        borderEnableCaption: "Tracez un contour net le long de la barre des menus ou de la capsule.",
        borderColorLabel: "Couleur de bordure",
        borderWidthLabel: "Épaisseur de bordure",
        shadowEnableToggle: "Ombre",
        shadowEnableCaption: "Ajoutez une ombre subtile sous la barre des menus.",
        screenCornersToggle: "Arrondir les coins inférieurs de l’écran",
        screenCornersCaption: "Masquez les coins inférieurs de l’écran pour correspondre à un profil arrondi.",
        screenCornerRadiusLabel: "Rayon des coins inférieurs",
        rightClickToggle: "Clic droit sur une zone vide pour basculer",
        rightClickCaption: "Effectuez un clic droit sur un espace vide de la barre des menus pour activer ou désactiver la superposition.",
        percentFormat: "%d\u{00A0}%%",
        pointsIntFormat: "%d\u{00A0}pt",
        pointsDecimalFormat: "%.1f\u{00A0}pt"
    )

    static let it = MenuBarTrayAppearanceStrings(
        cardTitle: "Aspetto della barra dei menu",
        previewLabel: "Anteprima",
        enableToggle: "Abilita overlay di aspetto",
        enableCaption: "Personalizza la barra dei menu con un overlay non interattivo che si nasconde automaticamente a tutto schermo.",
        shapeLabel: "Forma",
        shapeNone: "Nessuna",
        shapeFullRounded: "Arrotondata",
        shapeSplit: "Divisa",
        cornerRadiusLabel: "Raggio angoli",
        tintEnableToggle: "Tinta",
        tintEnableCaption: "Riempi la barra dei menu con un colore pieno o una sfumatura orizzontale.",
        tintKindLabel: "Stile tinta",
        tintKindSolid: "Piena",
        tintKindGradient: "Sfumatura",
        tintColorLabel: "Colore tinta",
        tintStartColorLabel: "Colore iniziale",
        tintEndColorLabel: "Colore finale",
        tintOpacityLabel: "Opacità",
        borderEnableToggle: "Bordo",
        borderEnableCaption: "Disegna un contorno nitido lungo la barra dei menu o il profilo a capsula.",
        borderColorLabel: "Colore bordo",
        borderWidthLabel: "Spessore bordo",
        shadowEnableToggle: "Ombra",
        shadowEnableCaption: "Aggiungi una leggera ombra sotto la barra dei menu.",
        screenCornersToggle: "Arrotonda gli angoli inferiori dello schermo",
        screenCornersCaption: "Maschera gli angoli inferiori del display per abbinarli a uno schermo arrotondato.",
        screenCornerRadiusLabel: "Raggio angoli inferiori",
        rightClickToggle: "Clic destro sull’area vuota per attivare o disattivare",
        rightClickCaption: "Fai clic con il tasto destro su uno spazio vuoto della barra dei menu per attivare o disattivare l’overlay.",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let ja = MenuBarTrayAppearanceStrings(
        cardTitle: "メニューバーの外観",
        previewLabel: "プレビュー",
        enableToggle: "外観オーバーレイを有効にする",
        enableCaption: "フルスクリーン時に自動で非表示になる非操作オーバーレイでメニューバーを装飾します。",
        shapeLabel: "形状",
        shapeNone: "なし",
        shapeFullRounded: "角丸",
        shapeSplit: "分割",
        cornerRadiusLabel: "角の半径",
        tintEnableToggle: "ティント",
        tintEnableCaption: "メニューバーを単色または水平グラデーションで塗りつぶします。",
        tintKindLabel: "ティントスタイル",
        tintKindSolid: "単色",
        tintKindGradient: "グラデーション",
        tintColorLabel: "ティントカラー",
        tintStartColorLabel: "開始色",
        tintEndColorLabel: "終了色",
        tintOpacityLabel: "不透明度",
        borderEnableToggle: "枠線",
        borderEnableCaption: "メニューバーまたはカプセルの輪郭に沿って細い線を描画します。",
        borderColorLabel: "枠線の色",
        borderWidthLabel: "枠線の太さ",
        shadowEnableToggle: "シャドウ",
        shadowEnableCaption: "メニューバーの下に控えめなドロップシャドウを追加します。",
        screenCornersToggle: "画面下部の角を丸くする",
        screenCornersCaption: "角丸ディスプレイに合わせて画面下部の四隅をマスクします。",
        screenCornerRadiusLabel: "下部の角の半径",
        rightClickToggle: "メニューバーの空き領域を右クリックで切り替え",
        rightClickCaption: "メニューバーの空いている場所を右クリックして外観オーバーレイを切り替えます。",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let ko = MenuBarTrayAppearanceStrings(
        cardTitle: "메뉴 막대 모양",
        previewLabel: "미리 보기",
        enableToggle: "모양 오버레이 활성화",
        enableCaption: "전체 화면에서 자동으로 숨겨지는 비대화형 오버레이로 메뉴 막대를 꾸밉니다.",
        shapeLabel: "모양",
        shapeNone: "없음",
        shapeFullRounded: "둥근 모서리",
        shapeSplit: "분할",
        cornerRadiusLabel: "모서리 반경",
        tintEnableToggle: "색조",
        tintEnableCaption: "메뉴 막대를 단색 또는 가로 그라데이션으로 채웁니다.",
        tintKindLabel: "색조 스타일",
        tintKindSolid: "단색",
        tintKindGradient: "그라데이션",
        tintColorLabel: "색조 색상",
        tintStartColorLabel: "시작 색상",
        tintEndColorLabel: "끝 색상",
        tintOpacityLabel: "불투명도",
        borderEnableToggle: "테두리",
        borderEnableCaption: "메뉴 막대 또는 캡슐 가장자리를 따라 선명한 윤곽선을 그립니다.",
        borderColorLabel: "테두리 색상",
        borderWidthLabel: "테두리 두께",
        shadowEnableToggle: "그림자",
        shadowEnableCaption: "메뉴 막대 아래에 은은한 그림자를 추가합니다.",
        screenCornersToggle: "화면 하단 모서리 둥글게",
        screenCornersCaption: "둥근 디스플레이 프로필에 맞게 화면 하단 모서리를 마스킹합니다.",
        screenCornerRadiusLabel: "하단 모서리 반경",
        rightClickToggle: "빈 메뉴 막대 오른쪽 클릭으로 전환",
        rightClickCaption: "메뉴 막대의 빈 공간을 오른쪽 클릭해 모양 오버레이를 켜거나 끕니다.",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let zhHans = MenuBarTrayAppearanceStrings(
        cardTitle: "菜单栏外观",
        previewLabel: "预览",
        enableToggle: "启用外观叠层",
        enableCaption: "使用全屏时自动隐藏的非交互式叠层为菜单栏添加样式。",
        shapeLabel: "形状",
        shapeNone: "无",
        shapeFullRounded: "圆角",
        shapeSplit: "分段",
        cornerRadiusLabel: "圆角半径",
        tintEnableToggle: "着色",
        tintEnableCaption: "使用纯色或水平渐变填充菜单栏。",
        tintKindLabel: "着色样式",
        tintKindSolid: "纯色",
        tintKindGradient: "渐变",
        tintColorLabel: "着色颜色",
        tintStartColorLabel: "起始颜色",
        tintEndColorLabel: "结束颜色",
        tintOpacityLabel: "不透明度",
        borderEnableToggle: "边框",
        borderEnableCaption: "沿菜单栏或胶囊边缘绘制清晰轮廓。",
        borderColorLabel: "边框颜色",
        borderWidthLabel: "边框宽度",
        shadowEnableToggle: "阴影",
        shadowEnableCaption: "在菜单栏下方添加柔和投影。",
        screenCornersToggle: "圆角化屏幕底角",
        screenCornersCaption: "遮罩显示器底部两角以匹配圆角屏幕外观。",
        screenCornerRadiusLabel: "底角半径",
        rightClickToggle: "右键空白菜单栏切换开关",
        rightClickCaption: "右键点击菜单栏空白区域即可开启或关闭外观叠层。",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let zhTW = MenuBarTrayAppearanceStrings(
        cardTitle: "選單列外觀",
        previewLabel: "預覽",
        enableToggle: "啟用外觀疊層",
        enableCaption: "使用全螢幕時自動隱藏的非互動疊層來美化選單列。",
        shapeLabel: "形狀",
        shapeNone: "無",
        shapeFullRounded: "圓角",
        shapeSplit: "分段",
        cornerRadiusLabel: "圓角半徑",
        tintEnableToggle: "著色",
        tintEnableCaption: "以純色或水平漸層填滿選單列。",
        tintKindLabel: "著色樣式",
        tintKindSolid: "純色",
        tintKindGradient: "漸層",
        tintColorLabel: "著色顏色",
        tintStartColorLabel: "起始顏色",
        tintEndColorLabel: "結束顏色",
        tintOpacityLabel: "不透明度",
        borderEnableToggle: "邊框",
        borderEnableCaption: "沿著選單列或膠囊邊緣繪製清晰外框。",
        borderColorLabel: "邊框顏色",
        borderWidthLabel: "邊框寬度",
        shadowEnableToggle: "陰影",
        shadowEnableCaption: "在選單列下方加入柔和陰影。",
        screenCornersToggle: "圓角化螢幕底角",
        screenCornersCaption: "遮罩顯示器底部兩角以搭配圓角螢幕外觀。",
        screenCornerRadiusLabel: "底角半徑",
        rightClickToggle: "右鍵點選空白選單列以切換",
        rightClickCaption: "在選單列空白處按右鍵即可開啟或關閉外觀疊層。",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let zhHK = MenuBarTrayAppearanceStrings(
        cardTitle: "選單列外觀",
        previewLabel: "預覽",
        enableToggle: "啟用外觀疊層",
        enableCaption: "以全螢幕時會自動隱藏的非互動疊層為選單列加上樣式。",
        shapeLabel: "形狀",
        shapeNone: "無",
        shapeFullRounded: "圓角",
        shapeSplit: "分段",
        cornerRadiusLabel: "圓角半徑",
        tintEnableToggle: "著色",
        tintEnableCaption: "以純色或橫向漸變填滿選單列。",
        tintKindLabel: "著色樣式",
        tintKindSolid: "純色",
        tintKindGradient: "漸變",
        tintColorLabel: "著色顏色",
        tintStartColorLabel: "起始顏色",
        tintEndColorLabel: "結束顏色",
        tintOpacityLabel: "不透明度",
        borderEnableToggle: "邊框",
        borderEnableCaption: "沿著選單列或膠囊邊緣繪製清晰外框。",
        borderColorLabel: "邊框顏色",
        borderWidthLabel: "邊框闊度",
        shadowEnableToggle: "陰影",
        shadowEnableCaption: "在選單列下方加入柔和陰影。",
        screenCornersToggle: "圓角化螢幕底角",
        screenCornersCaption: "遮罩顯示器底部兩角以配合圓角螢幕外觀。",
        screenCornerRadiusLabel: "底角半徑",
        rightClickToggle: "右鍵點擊空白選單列以切換",
        rightClickCaption: "在選單列空白位置按右鍵即可開啟或關閉外觀疊層。",
        percentFormat: "%d%%",
        pointsIntFormat: "%d pt",
        pointsDecimalFormat: "%.1f pt"
    )

    static let uk = MenuBarTrayAppearanceStrings(
        cardTitle: "Оформлення смуги меню",
        previewLabel: "Попередній перегляд",
        enableToggle: "Увімкнути шар оформлення",
        enableCaption: "Оформлюйте смугу меню неінтерактивним шаром, який автоматично ховається в повноекранному режимі.",
        shapeLabel: "Форма",
        shapeNone: "Немає",
        shapeFullRounded: "Заокруглена",
        shapeSplit: "Розділена",
        cornerRadiusLabel: "Радіус кутів",
        tintEnableToggle: "Відтінок",
        tintEnableCaption: "Заповніть смугу меню суцільним кольором або горизонтальним градієнтом.",
        tintKindLabel: "Стиль відтінку",
        tintKindSolid: "Суцільний",
        tintKindGradient: "Градієнт",
        tintColorLabel: "Колір відтінку",
        tintStartColorLabel: "Початковий колір",
        tintEndColorLabel: "Кінцевий колір",
        tintOpacityLabel: "Непрозорість",
        borderEnableToggle: "Рамка",
        borderEnableCaption: "Намалюйте чіткий контур уздовж смуги меню або капсули.",
        borderColorLabel: "Колір рамки",
        borderWidthLabel: "Товщина рамки",
        shadowEnableToggle: "Тінь",
        shadowEnableCaption: "Додайте м’яку тінь під смугою меню.",
        screenCornersToggle: "Заокруглювати нижні кути екрана",
        screenCornersCaption: "Маскуйте нижні кути дисплея відповідно до заокругленого профілю екрана.",
        screenCornerRadiusLabel: "Радіус нижніх кутів",
        rightClickToggle: "Перемикати правим кліком по порожній області",
        rightClickCaption: "Натисніть правою кнопкою миші на порожнє місце смуги меню, щоб увімкнути або вимкнути шар оформлення.",
        percentFormat: "%d%%",
        pointsIntFormat: "%d пт",
        pointsDecimalFormat: "%.1f пт"
    )
}
