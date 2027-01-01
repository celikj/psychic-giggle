import XCTest

final class GiftTests: XCTestCase {
    private var app = XCUIApplication()
    private let gift = #"{"id": "early-gift-1", "gift": "year", "text": {"en": {"title": "What should we improve?", "body": "Your gift stays yours either way."}, "tr": {"title": "Neyi iyileştirelim?", "body": "Cevap vermeseniz de hediyeniz sizde kalır."}, "de": {"title": "Was sollen wir verbessern?", "body": "Dein Geschenk gehört dir so oder so."}, "es": {"title": "¿Qué deberíamos mejorar?", "body": "Tu regalo es tuyo de todas formas."}, "fr": {"title": "Que devrions-nous améliorer ?", "body": "Ton cadeau reste à toi dans tous les cas."}}}"#
    private let supporters = #"{"id": "supporters-1", "text": {"en": {"title": "Thank you for your support", "body": "You've backed Steadlock with Premium from early on, and that helps us keep building it. What should we improve?"}, "tr": {"title": "Desteğiniz için teşekkürler", "body": "En başından beri Premium ile Steadlock'un yanındasınız, uygulamayı geliştirmeye devam etmemizi sağlıyorsunuz. Neyi iyileştirelim?"}, "de": {"title": "Danke für deine Unterstützung", "body": "Du unterstützt Steadlock schon früh mit Premium, und das hilft uns, weiter daran zu bauen. Was sollen wir verbessern?"}, "es": {"title": "Gracias por tu apoyo", "body": "Apoyas Steadlock con Premium desde el principio, y eso nos ayuda a seguir creándolo. ¿Qué deberíamos mejorar?"}, "fr": {"title": "Merci pour ton soutien", "body": "Tu soutiens Steadlock avec Premium depuis le début, et ça nous aide à continuer. Que devrions-nous améliorer ?"}}}"#

    override func setUp() { continueAfterFailure = true }

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/swipe-shots/\(name).png"))
    }

    private func launch(_ language: String = "en", payload: String? = nil, wear: String = "hat", big: Bool = false, mail: Bool = true) {
        app = XCUIApplication()
        app.launchEnvironment = ["PAYLOAD": payload ?? gift, "WEAR": wear, "BIG": big ? "1" : "0", "MAIL": mail ? "1" : "0"]
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language]
        app.launch()
        sleep(3)
    }

    private func press(_ index: Int) {
        let button = app.buttons.element(boundBy: index)
        if button.waitForExistence(timeout: 4) { button.tap() } else { print("[dialog] MISSING button \(index)"); print(app.debugDescription.prefix(3000)) }
    }

    private func flow(_ name: String, language: String = "en", wear: String = "hat", big: Bool = false) {
        launch(language, wear: wear, big: big)
        shot("\(name)-1-wrapped")
        press(0)
        usleep(150_000)
        shot("\(name)-2a-opening")
        sleep(2)
        shot("\(name)-2-opened")
        press(0)
        sleep(2)
        shot("\(name)-3-question")
        let field = app.textViews.firstMatch
        field.tap()
        sleep(1)
        field.typeText("The lock stayed on after midnight.")
        sleep(1)
        shot("\(name)-4-writing")
        let window = app.windows.firstMatch.frame
        let keys = app.keyboards.firstMatch
        let send = app.buttons.element(boundBy: 0)
        print("[dialog] \(name) window \(window) keyboard \(keys.exists ? keys.frame : .zero) field \(field.frame) first button \(send.label) \(send.frame) hittable \(send.isHittable)")
        send.tap()
        sleep(2)
        shot("\(name)-5-sent")
    }

    func testEnglish() {
        flow("en")
        launch("en", mail: false)
        press(0); sleep(1); press(0); sleep(1)
        app.textViews.firstMatch.tap()
        app.textViews.firstMatch.typeText("The lock stayed on after midnight.")
        press(0)
        sleep(2)
        shot("en-6-copy")
        press(0)
        sleep(1)
        shot("en-7-copied")
        launch("en")
        press(0); sleep(1); press(0); sleep(1); press(1)
        sleep(2)
        shot("en-8-works-well")
        launch("en", payload: supporters)
        shot("en-9-supporters")
    }

    func testTurkish() {
        flow("tr", language: "tr")
        launch("tr", payload: supporters)
        shot("tr-9-supporters")
    }

    func testOthers() {
        for language in ["de", "es", "fr"] { flow(language, language: language, wear: language == "de" ? "nothing" : language == "es" ? "crown" : "scarf") }
    }

    func testDevice() {
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        flow(pad ? "ipad" : "small")
        flow(pad ? "ipad-tr" : "small-tr", language: "tr")
        if !pad { flow("small-big", big: true) }
    }
}
