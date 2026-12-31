// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Strings for the floating permission guide: the little card that walks the
/// person through System Settings and notices the grant by itself. Same
/// contract as the other FeatureStrings structs: memberwise init in
/// declaration order, one static per language, all in this file.
struct PermissionGuideStrings {
    let title: String
    let stepOpen: String
    let stepToggle: String
    let stepReturn: String
    let waiting: String
    let granted: String
    let closeHelp: String
    /// Shown once the wait has gone on a while: the usual cause is an entry
    /// left by an earlier copy of the app, which macOS shows as on but no
    /// longer honours.
    let staleHint: String
    let startOver: String
    let relaunch: String

    // macOS 27 permission names and the scoped/override privacy panes.
    let partial: String
    let partialHint: String
    let privacy: String
    let appControl: String
    let deviceControl: String
    let deviceStepOpen: String
    let deviceStepToggle: String
    let deviceInstruction: String
    let overrideProtections: String
    let overrideStaleHint: String
    let diskScan: String
    let diskFailure: String
    let diskHint: String
    let trashHint: String

    var appControlPath: String { "\(privacy) › \(appControl)" }
    var appControlInstructions: String { "\(appControlPath)\n\(overrideProtections)" }
    func diskPath(_ hub: FeatureHubStrings) -> String { "\(privacy) › \(hub.permFullDisk)" }
    func diskInstructions(_ hub: FeatureHubStrings) -> String { "\(diskPath(hub))\n\(diskHint)" }
}

extension FeatureStrings {
    static func permissionGuide(_ language: AppLanguage) -> PermissionGuideStrings {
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

extension PermissionGuideStrings {
    /// The numbered steps shown on the card for an explicit macOS variant.
    /// macOS 27.3+ always gets the scoped override steps, never the legacy
    /// "turn Vorssaint on in that list" copy.
    func steps(for variant: AccessibilityPermissionNaming.Variant) -> [String] {
        switch variant {
        case .accessibility:
            return [stepOpen, stepToggle, stepReturn]
        case .deviceControlDataAccess:
            return [deviceStepOpen, deviceStepToggle, stepReturn]
        case .systemAppProtectionOverride:
            return [appControlPath, overrideProtections, stepReturn]
        }
    }

    static let ko = PermissionGuideStrings(
        title: "한 단계만 남았습니다",
        stepOpen: "macOS가 시스템 설정의 올바른 목록을 열었습니다.",
        stepToggle: "그 목록에서 Noctier를 켜세요.",
        stepReturn: "여기로 돌아오세요. 이 카드가 자동으로 확인합니다.",
        waiting: "권한을 기다리는 중…",
        granted: "권한이 허용되었습니다!",
        closeHelp: "닫기",
        staleHint: "목록에서 이미 켜져 있나요? 그 항목은 이전 앱 사본의 것입니다. 다시 시작하여 교체하세요.",
        startOver: "다시 시작",
        relaunch: "적용하려면 다시 실행",
        partial: "부분 접근",
        partialHint: "Noctier는 선택한 앱을 제어할 수 있습니다. 변경하려면 시스템 설정을 여세요.",
        privacy: "개인정보 보호 및 보안",
        appControl: "시스템 및 앱 보호 기능 오버라이드",
        deviceControl: "기기 제어 및 데이터 접근",
        deviceStepOpen: "macOS에 프롬프트가 표시됩니다. ‘시스템 설정 열기’를 클릭하면 ‘기기 제어 및 데이터 접근’ 목록이 바로 열립니다.",
        deviceStepToggle: "기기 제어 및 데이터 접근 목록에서 Noctier를 켜세요.",
        deviceInstruction: "시스템 설정 › 개인정보 보호 및 보안 › 기기 제어 및 데이터 접근을 열고 Noctier를 켜세요.",
        overrideProtections: "‘+’를 클릭하고 ‘최근 요청’에서 Noctier를 선택하세요. Noctier가 목록에 없으면 ‘+’ → ‘앱 선택…’을 눌러 Noctier를 선택하세요. 그런 다음 ‘시스템 보호 기능 오버라이드’를 클릭하세요. macOS는 Noctier가 다른 앱과 설정을 제어하고 사용자의 데이터를 읽을 수 있다고 경고합니다. 경고를 읽고 계속할지 결정하세요. Noctier는 Dock 및 Finder와 함께 작동하기 위해 이 접근 권한이 필요합니다. 대신 제어할 앱만 선택할 수도 있습니다.",
        overrideStaleHint: "아직 기다리는 중인가요? Noctier가 이미 목록에 있다면 이전 사본일 수 있습니다. 다시 시작하여 제거하세요. 시스템 설정을 열고 ‘+’ → ‘앱 선택…’으로 Noctier를 추가할 수도 있습니다.",
        diskScan: "보호된 폴더도 검사할 수 있습니다.",
        diskFailure: "이 항목이 있는 폴더에 접근을 허용해야 할 수 있습니다.",
        diskHint: "Noctier가 목록에 없으면 ‘+’ → ‘앱 선택…’으로 추가하세요. 가능하면 필요한 폴더만 선택하세요.",
        trashHint: "Finder에서 앱을 휴지통으로 옮기면 앱 제거기가 열립니다. 휴지통 접근 권한이 필요합니다."
    )
    static let uk = PermissionGuideStrings(
        title: "Залишився один крок",
        stepOpen: "macOS відкрила Системні параметри на потрібному списку.",
        stepToggle: "Увімкніть Noctier у тому списку.",
        stepReturn: "Поверніться. Ця картка помітить сама.",
        waiting: "Очікування дозволу…",
        granted: "Дозвіл надано!",
        closeHelp: "Закрити",
        staleHint: "Вже є в тому списку? Той запис належить попередній копії програми. Почніть заново, щоб замінити її.",
        startOver: "Почати заново",
        relaunch: "Перезапустити для застосування",
        partial: "Частковий доступ",
        partialHint: "Noctier може керувати програмами, які ви обрали. Щоб змінити їх, відкрийте Системні параметри.",
        privacy: "Приватність і безпека",
        appControl: "Обхід захисту системи та програм",
        deviceControl: "Керування пристроєм і доступ до даних",
        deviceStepOpen: "macOS показує запит; натисніть «Відкрити Системні параметри», і список «Керування пристроєм і доступ до даних» відкриється одразу.",
        deviceStepToggle: "Увімкніть Noctier у списку «Керування пристроєм і доступ до даних».",
        deviceInstruction: "Відкрийте Системні параметри › Приватність і безпека › Керування пристроєм і доступ до даних і увімкніть Noctier.",
        overrideProtections: "Натисніть + і виберіть Noctier у розділі «Недавні запити». Якщо Noctier там немає, натисніть + → «Обрати програму…» і виберіть Noctier. Потім натисніть «Обхід системних захистів». macOS попередить, що Noctier зможе керувати іншими програмами та налаштуваннями й читати ваші дані; прочитайте попередження й вирішіть, чи продовжувати. Noctier потрібен цей доступ для роботи з Dock і Finder. Натомість можна вибрати лише програми, якими він зможе керувати.",
        overrideStaleHint: "Все ще чекаєте? Якщо Noctier уже є у списку, можливо, це попередня копія. Почніть заново, щоб видалити її. Також можна відкрити Системні параметри й додати Noctier через + → «Обрати програму…».",
        diskScan: "До перевірки можна додати захищені папки.",
        diskFailure: "Можливо, потрібно дозволити доступ до папок із цими об’єктами.",
        diskHint: "Якщо Noctier немає у списку, додайте його через + → «Обрати програму…». За можливості виберіть лише потрібні папки.",
        trashHint: "Відкриває деінсталятор, коли ви переміщуєте програму до Смітника у Finder. Потрібен доступ до Смітника."
    )
}

extension PermissionGuideStrings {
    static let enUS = PermissionGuideStrings(
        title: "One step left",
        stepOpen: "macOS opened System Settings on the right list.",
        stepToggle: "Turn Noctier on in that list.",
        stepReturn: "Come back. This card notices by itself.",
        waiting: "Waiting for the permission…",
        granted: "Permission granted!",
        closeHelp: "Close",
        staleHint: "Already on in that list? That entry belongs to an earlier copy of the app. Start over to replace it.",
        startOver: "Start over",
        relaunch: "Relaunch to apply",
        partial: "Partial access",
        partialHint: "Noctier can control the apps you chose. To change them, open System Settings.",
        privacy: "Privacy & Security",
        appControl: "System & App Protection Override",
        deviceControl: "Device Control & Data Access",
        deviceStepOpen: "macOS shows a prompt; click Open System Settings, which opens the Device Control & Data Access list directly.",
        deviceStepToggle: "Turn Noctier on in the Device Control & Data Access list.",
        deviceInstruction: "Open System Settings › Privacy & Security › Device Control & Data Access and turn on Noctier.",
        overrideProtections: "Click + and choose Noctier under Recently Requested. If Noctier is not listed, click + → Choose App… and select Noctier. Then click Override System Protections. macOS will warn that Noctier can control other apps and settings and read your data; read the warning and decide whether to continue. Noctier needs this access to work with Dock and Finder. You can choose only the apps it may control instead.",
        overrideStaleHint: "Still waiting? If Noctier is already listed, an earlier copy may be there. Start over to remove it. You can also open System Settings and add Noctier with + → Choose App….",
        diskScan: "You can include protected folders in the scan.",
        diskFailure: "You may need to allow access to the folders containing these items.",
        diskHint: "If Noctier is missing, add it with + → Choose App…. When available, choose just the folders you need.",
        trashHint: "Opens the uninstaller when you move an app to the Trash in Finder. Requires access to the Trash."
    )

    static let nl = PermissionGuideStrings(
        title: "Nog één stap",
        stepOpen: "macOS heeft Systeeminstellingen bij de juiste lijst geopend.",
        stepToggle: "Schakel Noctier in die lijst in.",
        stepReturn: "Kom terug. Deze kaart merkt het vanzelf.",
        waiting: "Wachten op toestemming…",
        granted: "Toestemming verleend!",
        closeHelp: "Sluit",
        staleHint: "Staat Noctier al aan in die lijst? Die vermelding hoort bij een eerdere kopie van de app. Begin opnieuw om deze te vervangen.",
        startOver: "Begin opnieuw",
        relaunch: "Herstart om toe te passen",
        partial: "Gedeeltelijke toegang",
        partialHint: "Noctier kan de apps bedienen die je hebt gekozen. Om ze te wijzigen, open je Systeeminstellingen.",
        privacy: "Privacy en beveiliging",
        appControl: "Opheffing systeem- en appbeveiliging",
        deviceControl: "Apparaatbeheer en gegevenstoegang",
        deviceStepOpen: "macOS toont een melding; klik op Open de systeeminstellingen, die de lijst Apparaatbeheer en gegevenstoegang rechtstreeks opent.",
        deviceStepToggle: "Schakel Noctier in de lijst Apparaatbeheer en gegevenstoegang in.",
        deviceInstruction: "Open Systeeminstellingen › Privacy en beveiliging › Apparaatbeheer en gegevenstoegang en schakel Noctier in.",
        overrideProtections: "Klik op + en kies Noctier onder Recent aangevraagd. Staat Noctier er niet? Klik dan op + → Kies app… en selecteer Noctier. Klik daarna op Opheffing systeembeveiligingen. macOS waarschuwt dat Noctier andere apps en instellingen kan bedienen en je gegevens kan lezen; lees de waarschuwing en beslis of je doorgaat. Noctier heeft deze toegang nodig om met Dock en Finder te werken. Je kunt in plaats daarvan alleen de apps kiezen die het mag bedienen.",
        overrideStaleHint: "Nog aan het wachten? Staat Noctier al in de lijst, dan is het misschien een eerdere kopie. Begin opnieuw om die te verwijderen. Je kunt ook Systeeminstellingen openen en Noctier toevoegen met + → Kies app….",
        diskScan: "Je kunt beveiligde mappen laten scannen.",
        diskFailure: "Mogelijk moet je toegang toestaan tot de mappen met deze onderdelen.",
        diskHint: "Ontbreekt Noctier? Voeg het toe met + → Kies app…. Kies zo mogelijk alleen de mappen die je nodig hebt.",
        trashHint: "Opent de appverwijderaar als je een app in de Finder naar de prullenmand verplaatst. Vereist toegang tot de prullenmand."
    )

    static let ptBR = PermissionGuideStrings(
        title: "Falta um passo",
        stepOpen: "O macOS abriu os Ajustes do Sistema na lista certa.",
        stepToggle: "Ligue o Noctier nessa lista.",
        stepReturn: "Volte para cá. Este cartão percebe sozinho.",
        waiting: "Esperando a permissão…",
        granted: "Permissão concedida!",
        closeHelp: "Fechar",
        staleHint: "Já está ativado nessa lista? Essa entrada pertence a uma cópia anterior do app. Recomece para substituí-la.",
        startOver: "Recomeçar",
        relaunch: "Reabrir para aplicar",
        partial: "Acesso parcial",
        partialHint: "O Noctier pode controlar os apps que você escolheu. Para alterá-los, abra os Ajustes do Sistema.",
        privacy: "Privacidade e Segurança",
        appControl: "Ignorar Proteção do Sistema e dos Apps",
        deviceControl: "Controle do Dispositivo e Acesso a Dados",
        deviceStepOpen: "O macOS mostra um aviso; clique em Abrir Ajustes do Sistema, que abre a lista Controle do Dispositivo e Acesso a Dados diretamente.",
        deviceStepToggle: "Ative o Noctier na lista Controle do Dispositivo e Acesso a Dados.",
        deviceInstruction: "Abra Ajustes do Sistema › Privacidade e Segurança › Controle do Dispositivo e Acesso a Dados e ative o Noctier.",
        overrideProtections: "Clique em + e escolha o Noctier em Solicitações recentes. Se o Noctier não aparecer, clique em + → Escolher App… e selecione o Noctier. Depois clique em Ignorar Proteções do Sistema. O macOS avisará que o Noctier pode controlar outros apps e ajustes e ler seus dados; leia o aviso e decida se quer continuar. O Noctier precisa desse acesso para funcionar com o Dock e o Finder. Você pode escolher apenas os apps que ele poderá controlar.",
        overrideStaleHint: "Ainda esperando? Se o Noctier já estiver na lista, pode ser uma cópia anterior. Recomece para removê-la. Você também pode abrir os Ajustes do Sistema e adicionar o Noctier com + → Escolher App….",
        diskScan: "Você pode incluir pastas protegidas na análise.",
        diskFailure: "Pode ser necessário autorizar o acesso às pastas desses itens.",
        diskHint: "Se o Noctier não aparecer, adicione-o com + → Escolher App…. Se houver essa opção, escolha só as pastas necessárias.",
        trashHint: "Abre o Desinstalador quando você move um app para a Lixeira no Finder. Precisa de acesso à Lixeira."
    )

    static let tr = PermissionGuideStrings(
        title: "Bir adım kaldı",
        stepOpen: "macOS, Sistem Ayarları’nı doğru listede açtı.",
        stepToggle: "O listede Noctier’i açın.",
        stepReturn: "Buraya dönün. Bu kart kendiliğinden fark eder.",
        waiting: "İzin bekleniyor…",
        granted: "İzin verildi!",
        closeHelp: "Kapat",
        staleHint: "Bu listede zaten açık mı? O kayıt uygulamanın önceki bir kopyasına ait. Değiştirmek için baştan başlayın.",
        startOver: "Baştan başla",
        relaunch: "Uygulamak için yeniden başlat",
        partial: "Kısmi erişim",
        partialHint: "Noctier, seçtiğiniz uygulamaları denetleyebilir. Bunları değiştirmek için Sistem Ayarları’nı açın.",
        privacy: "Gizlilik ve Güvenlik",
        appControl: "Sistem ve Uygulama Korumasını Geçersiz Kılma",
        deviceControl: "Aygıt Denetimi ve Veri Erişimi",
        deviceStepOpen: "macOS bir uyarı gösterir; Sistem Ayarları’nı Aç düğmesine tıklayın; Aygıt Denetimi ve Veri Erişimi listesi doğrudan açılır.",
        deviceStepToggle: "Noctier’i Aygıt Denetimi ve Veri Erişimi listesinde açın.",
        deviceInstruction: "Sistem Ayarları › Gizlilik ve Güvenlik › Aygıt Denetimi ve Veri Erişimi bölümünü açın ve Noctier’i açın.",
        overrideProtections: "“+” düğmesine tıklayıp Noctier’i Son İsteyenler altından seçin. Noctier listede yoksa + → Uygulama Seç… yolunu izleyip Noctier’i seçin. Ardından Sistem Korumalarını Geçersiz Kıl’a tıklayın. macOS, Noctier’in diğer uygulamaları ve ayarları denetleyebileceği ve verilerinizi okuyabileceği konusunda uyarır; uyarıyı okuyun ve devam edip etmemeye karar verin. Noctier’in Dock ve Finder ile çalışabilmek için bu erişime ihtiyacı vardır. Bunun yerine yalnızca denetleyebileceği uygulamaları seçebilirsiniz.",
        overrideStaleHint: "Hâlâ mı bekliyorsunuz? Noctier listede zaten varsa önceki bir kopya olabilir. Kaldırmak için baştan başlayın. Sistem Ayarları’nı açıp Noctier’i + → Uygulama Seç… ile de ekleyebilirsiniz.",
        diskScan: "Korumalı klasörleri taramaya ekleyebilirsiniz.",
        diskFailure: "Bu öğelerin bulunduğu klasörlere erişime izin vermeniz gerekebilir.",
        diskHint: "Noctier listede yoksa + → Uygulama Seç… ile ekleyin. Mümkünse yalnızca gereken klasörleri seçin.",
        trashHint: "Finder’da bir uygulamayı Çöp Sepeti’ne taşıdığınızda kaldırıcıyı açar. Çöp Sepeti’ne erişim gerekir."
    )

    static let ru = PermissionGuideStrings(
        title: "Остался один шаг",
        stepOpen: "macOS открыл Системные настройки на нужном списке.",
        stepToggle: "Включите Noctier в этом списке.",
        stepReturn: "Вернитесь сюда. Карточка заметит сама.",
        waiting: "Ожидание разрешения…",
        granted: "Разрешение получено!",
        closeHelp: "Закрыть",
        staleHint: "Уже включено в этом списке? Эта запись относится к прежней копии приложения. Начните заново, чтобы заменить её.",
        startOver: "Начать заново",
        relaunch: "Перезапустить для применения",
        partial: "Частичный доступ",
        partialHint: "Noctier может управлять выбранными вами приложениями. Чтобы изменить выбор, откройте Системные настройки.",
        privacy: "Конфиденциальность и безопасность",
        appControl: "Обход защиты системы и приложений",
        deviceControl: "Управление устройством и доступ к данным",
        deviceStepOpen: "macOS показывает запрос; нажмите «Открыть Системные настройки», и список «Управление устройством и доступ к данным» откроется сразу.",
        deviceStepToggle: "Включите Noctier в списке «Управление устройством и доступ к данным».",
        deviceInstruction: "Откройте Системные настройки › Конфиденциальность и безопасность › Управление устройством и доступ к данным и включите Noctier.",
        overrideProtections: "Нажмите + и выберите Noctier в разделе «Недавно запрошено». Если Noctier там нет, нажмите + → «Выбрать приложение…» и выберите Noctier. Затем нажмите «Обойти защиту системы». macOS предупредит, что Noctier сможет управлять другими приложениями и настройками и читать ваши данные; прочитайте предупреждение и решите, продолжать ли. Noctier нужен этот доступ для работы с Dock и Finder. Вместо этого можно выбрать только приложения, которыми он сможет управлять.",
        overrideStaleHint: "Всё ещё ждёте? Если Noctier уже есть в списке, возможно, это прежняя копия. Начните заново, чтобы удалить её. Также можно открыть Системные настройки и добавить Noctier через + → «Выбрать приложение…».",
        diskScan: "В поиск можно включить защищённые папки.",
        diskFailure: "Может потребоваться разрешить доступ к папкам с этими объектами.",
        diskHint: "Если Noctier нет в списке, добавьте его через + → «Выбрать приложение…». По возможности выберите только нужные папки.",
        trashHint: "Открывает деинсталлятор при перемещении приложения в Корзину в Finder. Нужен доступ к Корзине."
    )

    static let es = PermissionGuideStrings(
        title: "Falta un paso",
        stepOpen: "macOS abrió los Ajustes del Sistema en la lista correcta.",
        stepToggle: "Activa Noctier en esa lista.",
        stepReturn: "Vuelve aquí. Esta tarjeta lo nota sola.",
        waiting: "Esperando el permiso…",
        granted: "¡Permiso concedido!",
        closeHelp: "Cerrar",
        staleHint: "¿Ya está activado en esa lista? Esa entrada pertenece a una copia anterior de la app. Empieza de nuevo para reemplazarla.",
        startOver: "Empezar de nuevo",
        relaunch: "Reabrir para aplicar",
        partial: "Acceso parcial",
        partialHint: "Noctier puede controlar las apps que elegiste. Para cambiarlas, abre Ajustes del Sistema.",
        privacy: "Privacidad y seguridad",
        appControl: "Anulación de las protecciones del sistema y las apps",
        deviceControl: "Control de dispositivos y acceso a datos",
        deviceStepOpen: "macOS muestra un aviso; haz clic en Abrir Ajustes del Sistema, que abre directamente la lista Control de dispositivos y acceso a datos.",
        deviceStepToggle: "Activa Noctier en la lista Control de dispositivos y acceso a datos.",
        deviceInstruction: "Abre Ajustes del Sistema › Privacidad y seguridad › Control de dispositivos y acceso a datos y activa Noctier.",
        overrideProtections: "Haz clic en + y elige Noctier en Solicitudes recientes. Si Noctier no aparece, haz clic en + → Seleccionar app… y elige Noctier. Luego haz clic en Anular protecciones del sistema. macOS avisará de que Noctier podrá controlar otras apps y ajustes y leer tus datos; lee el aviso y decide si quieres continuar. Noctier necesita este acceso para funcionar con el Dock y el Finder. Puedes elegir solo las apps que podrá controlar en su lugar.",
        overrideStaleHint: "¿Sigues esperando? Si Noctier ya está en la lista, puede ser una copia anterior. Empieza de nuevo para eliminarla. También puedes abrir Ajustes del Sistema y añadir Noctier con + → Seleccionar app….",
        diskScan: "Puedes incluir carpetas protegidas en el análisis.",
        diskFailure: "Es posible que debas permitir el acceso a las carpetas que contienen estos ítems.",
        diskHint: "Si Noctier no aparece, añádelo con + → Seleccionar app…. Si es posible, elige solo las carpetas necesarias.",
        trashHint: "Abre el desinstalador cuando mueves una app a la papelera en el Finder. Requiere acceso a la papelera."
    )

    static let ca = PermissionGuideStrings(
        title: "Queda un pas",
        stepOpen: "El macOS ha obert l’app Configuració del Sistema a la llista correcta.",
        stepToggle: "Activa el Noctier en aquesta llista.",
        stepReturn: "Torna aquí. Aquesta targeta ho detecta automàticament.",
        waiting: "S’està esperant el permís…",
        granted: "Permís concedit!",
        closeHelp: "Tanca",
        staleHint: "Ja està activat en aquesta llista? Aquesta entrada és d’una còpia anterior de l’app. Torna a començar per substituir-la.",
        startOver: "Torna a començar",
        relaunch: "Torna a obrir per aplicar-ho",
        partial: "Accés parcial",
        partialHint: "El Noctier pot controlar les apps que has triat. Per canviar-les, obre l’app Configuració del Sistema.",
        privacy: "Privacitat i seguretat",
        appControl: "Omissió de les proteccions del sistema i de les apps",
        deviceControl: "Control de dispositius i accés a les dades",
        deviceStepOpen: "El macOS mostra un avís; fes clic a Obre la configuració del sistema, que obre directament la llista Control de dispositius i accés a les dades.",
        deviceStepToggle: "Activa el Noctier a la llista Control de dispositius i accés a les dades.",
        deviceInstruction: "Obre Configuració del Sistema › Privacitat i seguretat › Control de dispositius i accés a les dades i activa el Noctier.",
        overrideProtections: "Fes clic a + i tria Noctier a Sol·licituds recents. Si Noctier no hi apareix, fes clic a + → Selecciona una app… i tria Noctier. Després fes clic a Ignora les proteccions del sistema. El macOS avisarà que Noctier podrà controlar altres apps i ajustos i llegir les teves dades; llegeix l’avís i decideix si vols continuar. El Noctier necessita aquest accés per funcionar amb el Dock i el Finder. En lloc d’això, pots triar només les apps que podrà controlar.",
        overrideStaleHint: "Encara esperes? Si el Noctier ja és a la llista, pot ser una còpia anterior. Torna a començar per eliminar-la. També pots obrir Configuració del Sistema i afegir el Noctier amb + → Selecciona una app….",
        diskScan: "Pots incloure carpetes protegides a l’anàlisi.",
        diskFailure: "Potser has de permetre l’accés a les carpetes que contenen aquests ítems.",
        diskHint: "Si el Noctier no hi apareix, afegeix-lo amb + → Selecciona una app…. Si és possible, tria només les carpetes necessàries.",
        trashHint: "Obre el desinstal·lador quan trasllades una app a la paperera al Finder. Cal accés a la paperera."
    )

    static let sk = PermissionGuideStrings(
        title: "Ostáva jeden krok",
        stepOpen: "macOS otvoril Systémové nastavenia na správnom zozname.",
        stepToggle: "V tomto zozname zapnite Noctier.",
        stepReturn: "Vráťte sa sem. Táto karta si to všimne sama.",
        waiting: "Čaká sa na povolenie…",
        granted: "Povolenie udelené!",
        closeHelp: "Zavrieť",
        staleHint: "Je to v zozname už zapnuté? Táto položka patrí staršej kópii aplikácie. Začnite znova, aby ste ju nahradili.",
        startOver: "Začať znova",
        relaunch: "Reštartovať na použitie",
        partial: "Čiastočný prístup",
        partialHint: "Noctier môže ovládať apky, ktoré ste vybrali. Ak ich chcete zmeniť, otvorte Systémové nastavenia.",
        privacy: "Súkromie a bezpečnosť",
        appControl: "Obchádzanie ochrany systému a apiek",
        deviceControl: "Ovládanie zariadenia a prístup k dátam",
        deviceStepOpen: "macOS zobrazí výzvu; kliknite na Otvoriť Systémové nastavenia, čím sa priamo otvorí zoznam Ovládanie zariadenia a prístup k dátam.",
        deviceStepToggle: "V zozname Ovládanie zariadenia a prístup k dátam zapnite Noctier.",
        deviceInstruction: "Otvorte Systémové nastavenia › Súkromie a bezpečnosť › Ovládanie zariadenia a prístup k dátam a zapnite Noctier.",
        overrideProtections: "Kliknite na + a vyberte Noctier v časti Naposledy žiadali. Ak tam Noctier nie je, kliknite na + → Vybrať apku… a vyberte Noctier. Potom kliknite na Obchádzať systémové ochrany. macOS upozorní, že Noctier bude môcť ovládať iné apky a nastavenia a čítať vaše údaje; prečítajte si upozornenie a rozhodnite sa, či chcete pokračovať. Noctier potrebuje tento prístup na prácu s Dockom a Finderom. Namiesto toho môžete vybrať iba apky, ktoré bude smieť ovládať.",
        overrideStaleHint: "Stále čakáte? Ak je Noctier už v zozname, môže to byť staršia kópia. Začnite znova, aby ste ju odstránili. Môžete tiež otvoriť Systémové nastavenia a pridať Noctier cez + → Vybrať apku….",
        diskScan: "Do kontroly môžete zahrnúť chránené priečinky.",
        diskFailure: "Možno budete musieť povoliť prístup k priečinkom s týmito položkami.",
        diskHint: "Ak Noctier chýba, pridajte ho cez + → Vybrať apku…. Ak je to možné, vyberte len potrebné priečinky.",
        trashHint: "Pri presunutí apky do Koša vo Finderi otvorí nástroj na odinštalovanie. Vyžaduje prístup ku Košu."
    )

    static let cs = PermissionGuideStrings(
        title: "Zbývá jeden krok",
        stepOpen: "macOS otevřel Nastavení systému na správném seznamu.",
        stepToggle: "V tomto seznamu zapněte Noctier.",
        stepReturn: "Vraťte se sem. Tato karta si toho všimne sama.",
        waiting: "Čeká se na oprávnění…",
        granted: "Oprávnění uděleno!",
        closeHelp: "Zavřít",
        staleHint: "Je to v seznamu už zapnuté? Tato položka patří starší kopii aplikace. Začněte znovu, abyste ji nahradili.",
        startOver: "Začít znovu",
        relaunch: "Restartovat pro použití",
        partial: "Částečný přístup",
        partialHint: "Noctier může ovládat aplikace, které jste vybrali. Chcete-li je změnit, otevřete Nastavení systému.",
        privacy: "Soukromí a zabezpečení",
        appControl: "Obcházení ochrany systému a aplikací",
        deviceControl: "Ovládání zařízení a přístup k datům",
        deviceStepOpen: "macOS zobrazí výzvu; klikněte na Otevřít Nastavení systému, čímž se přímo otevře seznam Ovládání zařízení a přístup k datům.",
        deviceStepToggle: "V seznamu Ovládání zařízení a přístup k datům zapněte Noctier.",
        deviceInstruction: "Otevřete Nastavení systému › Soukromí a zabezpečení › Ovládání zařízení a přístup k datům a zapněte Noctier.",
        overrideProtections: "Klikněte na + a vyberte Noctier v části Naposledy vyžádané. Pokud tam Noctier není, klikněte na + → Vybrat aplikaci… a vyberte Noctier. Potom klikněte na Obejít systémové ochrany. macOS vás upozorní, že Noctier bude moci ovládat jiné aplikace a nastavení a číst vaše data; upozornění si přečtěte a rozhodněte se, zda chcete pokračovat. Noctier potřebuje tento přístup k práci s Dockem a Finderem. Místo toho můžete vybrat jen aplikace, které bude smět ovládat.",
        overrideStaleHint: "Stále čekáte? Pokud už je Noctier v seznamu, může jít o starší kopii. Začněte znovu, abyste ji odstranili. Můžete také otevřít Nastavení systému a přidat Noctier přes + → Vybrat aplikaci….",
        diskScan: "Do kontroly můžete zahrnout chráněné složky.",
        diskFailure: "Možná budete muset povolit přístup ke složkám s těmito položkami.",
        diskHint: "Pokud Noctier chybí, přidejte ho přes + → Vybrat aplikaci…. Pokud to jde, vyberte jen potřebné složky.",
        trashHint: "Při přesunutí aplikace do koše ve Finderu otevře odinstalátor. Vyžaduje přístup ke koši."
    )

    static let de = PermissionGuideStrings(
        title: "Ein Schritt fehlt",
        stepOpen: "macOS hat die Systemeinstellungen mit der richtigen Liste geöffnet.",
        stepToggle: "Schalte Noctier in dieser Liste ein.",
        stepReturn: "Komm zurück. Diese Karte merkt es von selbst.",
        waiting: "Warten auf die Berechtigung…",
        granted: "Berechtigung erteilt!",
        closeHelp: "Schließen",
        staleHint: "In der Liste schon eingeschaltet? Dieser Eintrag gehört zu einer früheren Kopie der App. Neu beginnen, um ihn zu ersetzen.",
        startOver: "Neu beginnen",
        relaunch: "Zum Übernehmen neu starten",
        partial: "Teilzugriff",
        partialHint: "Noctier kann die von dir ausgewählten Apps steuern. Öffne die Systemeinstellungen, um sie zu ändern.",
        privacy: "Datenschutz & Sicherheit",
        appControl: "Umgehen von Schutzfunktionen für System und Apps",
        deviceControl: "Gerätesteuerung und Datenzugriff",
        deviceStepOpen: "macOS zeigt einen Hinweis; klicke auf Systemeinstellungen öffnen, wodurch die Liste Gerätesteuerung und Datenzugriff direkt geöffnet wird.",
        deviceStepToggle: "Schalte Noctier in der Liste Gerätesteuerung und Datenzugriff ein.",
        deviceInstruction: "Öffne Systemeinstellungen › Datenschutz & Sicherheit › Gerätesteuerung und Datenzugriff und schalte Noctier ein.",
        overrideProtections: "Klicke auf + und wähle Noctier unter Zuletzt angefordert. Falls Noctier nicht aufgeführt ist, klicke auf + → App auswählen … und wähle Noctier. Klicke dann auf Schutzfunktionen des Systems umgehen. macOS warnt dich, dass Noctier andere Apps und Einstellungen steuern und deine Daten lesen kann; lies die Warnung und entscheide, ob du fortfahren möchtest. Noctier benötigt diesen Zugriff, um mit Dock und Finder zu arbeiten. Du kannst stattdessen nur die Apps auswählen, die es steuern darf.",
        overrideStaleHint: "Noch am Warten? Ist Noctier bereits in der Liste, stammt es vielleicht von einer früheren Kopie. Beginne neu, um sie zu entfernen. Du kannst auch die Systemeinstellungen öffnen und Noctier mit + → App auswählen … hinzufügen.",
        diskScan: "Du kannst geschützte Ordner in den Scan einbeziehen.",
        diskFailure: "Eventuell musst du den Zugriff auf die Ordner mit diesen Objekten erlauben.",
        diskHint: "Falls Noctier fehlt, füge es mit + → App auswählen … hinzu. Wähle nach Möglichkeit nur die benötigten Ordner aus.",
        trashHint: "Öffnet den Deinstallierer, wenn du eine App im Finder in den Papierkorb bewegst. Erfordert Zugriff auf den Papierkorb."
    )

    static let fr = PermissionGuideStrings(
        title: "Plus qu’une étape",
        stepOpen: "macOS a ouvert les Réglages Système sur la bonne liste.",
        stepToggle: "Activez Noctier dans cette liste.",
        stepReturn: "Revenez ici. Cette carte le remarque toute seule.",
        waiting: "En attente de l’autorisation…",
        granted: "Autorisation accordée\u{00A0}!",
        closeHelp: "Fermer",
        staleHint: "Déjà activé dans cette liste\u{00A0}? Cette entrée appartient à une copie précédente de l’app. Recommencez pour la remplacer.",
        startOver: "Recommencer",
        relaunch: "Relancer pour appliquer",
        partial: "Accès partiel",
        partialHint: "Noctier peut contrôler les apps que vous avez choisies. Pour les modifier, ouvrez Réglages Système.",
        privacy: "Confidentialité et sécurité",
        appControl: "Ignorer les protections du système et des apps",
        deviceControl: "Contrôle de l’appareil et accès aux données",
        deviceStepOpen: "macOS affiche une demande\u{00A0}; cliquez sur Ouvrir Réglages Système, qui ouvre directement la liste Contrôle de l’appareil et accès aux données.",
        deviceStepToggle: "Activez Noctier dans la liste Contrôle de l’appareil et accès aux données.",
        deviceInstruction: "Ouvrez Réglages Système › Confidentialité et sécurité › Contrôle de l’appareil et accès aux données et activez Noctier.",
        overrideProtections: "Cliquez sur + et choisissez Noctier dans Demande récente. Si Noctier n’apparaît pas, cliquez sur + → Choisir une app… et sélectionnez Noctier. Cliquez ensuite sur Ignorer les protections système. macOS vous avertira que Noctier pourra contrôler d’autres apps et réglages et lire vos données\u{00A0}; lisez l’avertissement et décidez si vous souhaitez continuer. Noctier a besoin de cet accès pour fonctionner avec le Dock et le Finder. Vous pouvez choisir uniquement les apps qu’il pourra contrôler à la place.",
        overrideStaleHint: "Toujours en attente\u{00A0}? Si Noctier figure déjà dans la liste, il peut s’agir d’une copie précédente. Recommencez pour la supprimer. Vous pouvez aussi ouvrir Réglages Système et ajouter Noctier avec + → Choisir une app….",
        diskScan: "Vous pouvez inclure les dossiers protégés dans l’analyse.",
        diskFailure: "Vous devrez peut-être autoriser l’accès aux dossiers contenant ces éléments.",
        diskHint: "Si Noctier est absent, ajoutez-le avec + → Choisir une app…. Si possible, choisissez uniquement les dossiers nécessaires.",
        trashHint: "Ouvre le désinstalleur quand vous placez une app dans la corbeille du Finder. Nécessite l’accès à la corbeille."
    )

    static let it = PermissionGuideStrings(
        title: "Manca un passo",
        stepOpen: "macOS ha aperto le Impostazioni di Sistema sull’elenco giusto.",
        stepToggle: "Attiva Noctier in quell’elenco.",
        stepReturn: "Torna qui. Questa scheda se ne accorge da sola.",
        waiting: "In attesa del permesso…",
        granted: "Permesso concesso!",
        closeHelp: "Chiudi",
        staleHint: "Già attivo in quell’elenco? Quella voce appartiene a una copia precedente dell’app. Ricomincia per sostituirla.",
        startOver: "Ricomincia",
        relaunch: "Riavvia per applicare",
        partial: "Accesso parziale",
        partialHint: "Noctier può controllare le app che hai scelto. Per modificarle, apri Impostazioni di Sistema.",
        privacy: "Privacy e sicurezza",
        appControl: "Ignora protezioni di sistema e app",
        deviceControl: "Controllo del dispositivo e accesso ai dati",
        deviceStepOpen: "macOS mostra un avviso; fai clic su Apri Impostazioni di Sistema, che apre direttamente l’elenco Controllo del dispositivo e accesso ai dati.",
        deviceStepToggle: "Attiva Noctier nell’elenco Controllo del dispositivo e accesso ai dati.",
        deviceInstruction: "Apri Impostazioni di Sistema › Privacy e sicurezza › Controllo del dispositivo e accesso ai dati e attiva Noctier.",
        overrideProtections: "Fai clic su + e scegli Noctier in Richieste recenti. Se Noctier non è presente, fai clic su + → Scegli app… e seleziona Noctier. Poi fai clic su Ignora protezioni di sistema. macOS avviserà che Noctier potrà controllare altre app e impostazioni e leggere i tuoi dati; leggi l’avviso e decidi se continuare. Noctier ha bisogno di questo accesso per funzionare con Dock e Finder. Puoi invece scegliere solo le app che potrà controllare.",
        overrideStaleHint: "Ancora in attesa? Se Noctier è già nell’elenco, potrebbe essere una copia precedente. Ricomincia per rimuoverla. Puoi anche aprire Impostazioni di Sistema e aggiungere Noctier con + → Scegli app….",
        diskScan: "Puoi includere le cartelle protette nella scansione.",
        diskFailure: "Potrebbe essere necessario autorizzare l’accesso alle cartelle che contengono questi elementi.",
        diskHint: "Se Noctier non compare, aggiungilo con + → Scegli app…. Se possibile, scegli solo le cartelle necessarie.",
        trashHint: "Apre lo strumento di disinstallazione quando sposti un’app nel Cestino dal Finder. Richiede l’accesso al Cestino."
    )

    static let ja = PermissionGuideStrings(
        title: "あと一歩",
        stepOpen: "macOSがシステム設定の該当リストを開きました。",
        stepToggle: "そのリストでNoctierをオンにしてください。",
        stepReturn: "ここに戻ってください。このカードが自動で気づきます。",
        waiting: "許可を待っています…",
        granted: "許可されました！",
        closeHelp: "閉じる",
        staleHint: "リストではすでにオンになっていますか？その項目は以前のコピーのものです。やり直して置き換えてください。",
        startOver: "やり直す",
        relaunch: "再起動して適用",
        partial: "一部のアクセス",
        partialHint: "Noctier は選択したアプリを操作できます。変更するにはシステム設定を開いてください。",
        privacy: "プライバシーとセキュリティ",
        appControl: "システムとアプリの保護の上書き",
        deviceControl: "デバイスの制御とデータへのアクセス",
        deviceStepOpen: "macOSにプロンプトが表示されます。「システム設定を開く」をクリックすると、「デバイスの制御とデータへのアクセス」のリストが直接開きます。",
        deviceStepToggle: "「デバイスの制御とデータへのアクセス」のリストでNoctierをオンにしてください。",
        deviceInstruction: "「システム設定」›「プライバシーとセキュリティ」›「デバイスの制御とデータへのアクセス」を開き、Noctierをオンにしてください。",
        overrideProtections: "「+」をクリックし、最近の要求から Noctier を選びます。Noctier がない場合は、「+」→「アプリを選択…」で Noctier を選びます。次にシステム保護を上書きをクリックします。macOS は、Noctier が他のアプリや設定を操作し、データを読み取れるようになる旨の警告を表示します。警告を読んで、続行するかどうかを決めてください。Noctier は Dock と Finder で動作するためにこのアクセスを必要とします。代わりに操作を許可するアプリだけを選ぶこともできます。",
        overrideStaleHint: "まだ待っていますか？Noctier がすでにリストにある場合、以前のコピーが残っている可能性があります。やり直して削除してください。「システム設定」を開き、「+」→「アプリを選択…」で Noctier を追加することもできます。",
        diskScan: "保護されたフォルダもスキャンできます。",
        diskFailure: "これらの項目を含むフォルダへのアクセス許可が必要な場合があります。",
        diskHint: "Noctier が表示されない場合は、「+」→「アプリを選択…」で追加してください。選択できる場合は、必要なフォルダだけを選んでください。",
        trashHint: "Finderでアプリをゴミ箱に移動するとアンインストーラを開きます。ゴミ箱へのアクセスが必要です。"
    )

    static let zhHans = PermissionGuideStrings(
        title: "还差一步",
        stepOpen: "macOS 已打开系统设置的对应列表。",
        stepToggle: "在列表中开启 Noctier。",
        stepReturn: "回到这里，本卡片会自动察觉。",
        waiting: "正在等待权限…",
        granted: "权限已授予！",
        closeHelp: "关闭",
        staleHint: "列表里已经打开了？那条记录属于此 App 的早期副本。重新开始以替换它。",
        startOver: "重新开始",
        relaunch: "重新启动以生效",
        partial: "部分访问权限",
        partialHint: "Noctier 可以控制你选取的 App。如需更改，请打开系统设置。",
        privacy: "隐私与安全",
        appControl: "系统与App保护覆盖",
        deviceControl: "设备控制和数据访问",
        deviceStepOpen: "macOS 会显示提示。点按“打开系统设置”，即可直接打开“设备控制和数据访问”列表。",
        deviceStepToggle: "在“设备控制和数据访问”列表中开启 Noctier。",
        deviceInstruction: "打开“系统设置”›“隐私与安全”›“设备控制和数据访问”，然后开启 Noctier。",
        overrideProtections: "点按 + 并在“最近请求”中选择 Noctier。如果列表中没有 Noctier，请点按 + →“选取App…”并选择 Noctier。然后点按“覆盖系统保护”。macOS 会警告 Noctier 将能够控制其他 App 和设置并读取你的数据；请阅读警告并决定是否继续。Noctier 需要此访问权限来配合程序坞和访达工作。你也可以选择只允许它控制特定的 App。",
        overrideStaleHint: "仍在等待？如果列表中已有 Noctier，可能是旧副本。请重新开始以移除它。你也可以打开系统设置，通过 + →“选取App…”来添加 Noctier。",
        diskScan: "你可以在扫描中包含受保护的文件夹。",
        diskFailure: "你可能需要允许访问这些项目所在的文件夹。",
        diskHint: "如果列表中没有 Noctier，请点按 + →“选取App…”添加。如果可以选择文件夹，请仅选择所需的文件夹。",
        trashHint: "在访达中将 App 移到废纸篓时打开卸载器。需要废纸篓访问权限。"
    )

    static let zhTW = PermissionGuideStrings(
        title: "只差一步",
        stepOpen: "macOS 已開啟系統設定的對應清單。",
        stepToggle: "在清單中開啟 Noctier。",
        stepReturn: "回到這裡，本卡片會自動察覺。",
        waiting: "正在等待權限…",
        granted: "已授予權限！",
        closeHelp: "關閉",
        staleHint: "清單裡已經開啟了？那筆項目屬於此 App 的早期副本。重新開始以取代它。",
        startOver: "重新開始",
        relaunch: "重新啟動以套用",
        partial: "部分取用權限",
        partialHint: "Noctier 可以控制你選擇的 App。如需更改，請打開系統設定。",
        privacy: "隱私權與安全性",
        appControl: "覆蓋系統與App防護",
        deviceControl: "裝置控制和資料取用",
        deviceStepOpen: "macOS 會顯示提示。按一下打開「系統設定」，即可直接打開「裝置控制和資料取用」清單。",
        deviceStepToggle: "在「裝置控制和資料取用」清單中開啟 Noctier。",
        deviceInstruction: "打開「系統設定」›「隱私權與安全性」›「裝置控制和資料取用」，然後開啟 Noctier。",
        overrideProtections: "按一下 + 並在「最近要求」中選擇 Noctier。如果列表中沒有 Noctier，請按一下 + →「選擇 App⋯」並選擇 Noctier。然後按一下「覆蓋系統防護」。macOS 會警告 Noctier 將能夠控制其他 App 和設定並讀取你的資料；請閱讀警告並決定是否繼續。Noctier 需要此取用權限來搭配 Dock 和 Finder 運作。你也可以選擇只允許它控制特定的 App。",
        overrideStaleHint: "仍在等待？如果清單中已有 Noctier，可能是先前的副本。請重新開始以移除它。你也可以打開系統設定，透過 + →「選擇 App⋯」來加入 Noctier。",
        diskScan: "你可以將受保護的檔案夾納入掃描。",
        diskFailure: "你可能需要允許取用這些項目所在的檔案夾。",
        diskHint: "如果列表中沒有 Noctier，請按一下 + →「選擇 App⋯」來加入。若可選擇檔案夾，請只選擇所需的檔案夾。",
        trashHint: "在 Finder 中將 App 移到垃圾桶時開啟移除器。需要垃圾桶取用權限。"
    )

    static let zhHK = PermissionGuideStrings(
        title: "只差一步",
        stepOpen: "macOS 已開啟系統設定的對應清單。",
        stepToggle: "在清單中開啟 Noctier。",
        stepReturn: "回到這裡，本卡片會自動察覺。",
        waiting: "正在等待權限…",
        granted: "已授予權限！",
        closeHelp: "關閉",
        staleHint: "清單裡已經開啟了？那筆項目屬於此 App 的早期副本。重新開始以取代它。",
        startOver: "重新開始",
        relaunch: "重新啟動以套用",
        partial: "部分取用權限",
        partialHint: "Noctier 可以控制你選擇的 App。如需更改，請開啟系統設定。",
        privacy: "私隱與保安",
        appControl: "系統與App保護覆蓋",
        deviceControl: "裝置控制和資料取用權限",
        deviceStepOpen: "macOS 會顯示提示。按一下開啟系統設定，即可直接開啟「裝置控制和資料取用權限」清單。",
        deviceStepToggle: "在「裝置控制和資料取用權限」清單中開啟 Noctier。",
        deviceInstruction: "開啟「系統設定」›「私隱與保安」›「裝置控制和資料取用權限」，然後開啟 Noctier。",
        overrideProtections: "按一下 + 並在「最近要求」中選擇 Noctier。如果清單中沒有 Noctier，請按一下 + →「選擇App⋯」並選擇 Noctier。然後按一下「覆蓋系統保護」。macOS 會警告 Noctier 將能夠控制其他 App 和設定並讀取你的資料；請閱讀警告並決定是否繼續。Noctier 需要此取用權限來配合 Dock 和 Finder 運作。你也可以選擇只允許它控制特定的 App。",
        overrideStaleHint: "仍在等待？如果清單中已有 Noctier，可能是先前的副本。請重新開始以移除它。你也可以開啟系統設定，透過 + →「選擇App⋯」來加入 Noctier。",
        diskScan: "你可以將受保護的資料夾納入掃描。",
        diskFailure: "你可能需要允許取用這些項目所在的資料夾。",
        diskHint: "如果清單中沒有 Noctier，請按一下 + →「選擇App⋯」來加入。若可選擇資料夾，請只選擇所需的資料夾。",
        trashHint: "在 Finder 中將 App 移到垃圾桶時開啟解除安裝器。需要垃圾桶取用權限。"
    )
}
