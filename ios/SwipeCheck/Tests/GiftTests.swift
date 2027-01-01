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

    private func send(_ title: String) {
        app.textViews.firstMatch.tap()
        sleep(1)
        app.textViews.firstMatch.typeText("The lock stayed on after midnight.")
        let button = app.buttons[title].firstMatch
        print("[dialog] \(title) \(button.frame) keyboard \(app.keyboards.firstMatch.frame) hittable \(button.isHittable)")
        button.tap()
        sleep(2)
    }

    private func toQuestion(_ language: String, mail: Bool) {
        launch(language, mail: mail)
        press(0); sleep(1); press(0); sleep(1)
    }

    func testSending() {
        for (language, title) in [("en", "Send"), ("tr", "Gönder")] {
            toQuestion(language, mail: true)
            send(title)
            shot("\(language)-5-sent")
            toQuestion(language, mail: false)
            send(title)
            shot("\(language)-6-copy")
            press(0)
            sleep(1)
            shot("\(language)-7-copied")
            print("[dialog] copied button \(app.buttons.firstMatch.label)")
        }
    }

    func testRating() {
        app.launchEnvironment = ["RATING": "1"]
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en"]
        app.launch()
        sleep(3)
        shot("rating-1")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "2 ")).firstMatch.tap()
        sleep(3)
        shot("rating-2-feedback")
        send("Send")
        shot("rating-3-sent")
    }
}
