import XCTest

final class ShellTests: XCTestCase {
    // Made-up ideas for a signed-out page. Nothing here is a real one.
    private let seed = """
    localStorage['ideaVault.track']='off';
    localStorage['ideaVault.v1']=JSON.stringify({apps:['Treehouse','Lighthouse'],lastApp:'Treehouse',colors:{Treehouse:'#8fa86e',Lighthouse:'#6a9bcc'},xp:60,
     ideas:['Rope ladder that rolls up','Slide instead of stairs','Paint the door yellow','A bell by the entrance','Skylight over the bed','Hammock between the branches','Bird feeder outside the window','Pulley basket for snacks','Lantern on every step','Secret shelf behind the map','Weather vane shaped like a fox','Trapdoor with a soft close']
      .map((t,n)=>({id:'demo'+n,t,app:n%3?'Treehouse':'Lighthouse',st:'open',imp:1+n%5,eff:1+n*2%5,hype:1+n*3%5,c:Date.now()-(14-n)*36e5,notes:[],steps:[],xr:1,xs:1})),
     dm:[{id:'sug',r:'a',t:'These two feel like one job.',c:Date.now(),sg:{do:'merge',a:'demo1',b:'demo2',t:'One way up'},more:[{id:'sug_1',sg:{do:'pin',a:'demo4'}}]}]});
    """
    private let app = XCUIApplication()

    override func setUp() {
        // One run is slow, so a failure still leaves the pictures of everything after it.
        continueAfterFailure = true
        app.launchEnvironment["SEED_JS"] = seed
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func openInbox(_ prefix: String) {
        app.launch()
        shot(prefix + "-launch")
        // The web view is in the tree behind the launch view, and a tap before it lifts lands on a list still moving.
        let launch = app.descendants(matching: .any).matching(identifier: "launch").firstMatch
        XCTAssert(launch.waitForNonExistence(timeout: 120), "The launch view never lifted")
        let inbox = app.webViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'inbox'")).firstMatch
        let ok = inbox.waitForExistence(timeout: 60)
        sleep(4)
        shot(prefix + "-list")
        XCTAssert(ok, "The channel list never appeared")
        inbox.tap()
        var back = seen("Back", 10)
        // On a slow runner the page can load a second time and drop the tap.
        if !back && inbox.isHittable {
            inbox.tap()
            back = seen("Back", 30)
        }
        sleep(1)
        shot(prefix + "-chat")
        XCTAssert(back, "The chat never opened")
    }

    /// The page's own button under the glass, which is what VoiceOver reads. The chat and the thread both have a Back.
    private func page(_ label: String) -> XCUIElement? {
        app.webViews.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex.first { $0.isHittable }
    }

    private func seen(_ label: String, _ timeout: TimeInterval) -> Bool {
        let end = Date() + timeout
        while Date() < end { if page(label) != nil { return true }; usleep(300_000) }
        return false
    }

    private func press(_ label: String) {
        guard let b = page(label) else { return XCTFail("No button on the screen: " + label) }
        b.tap()
    }

    /// Opens a drawer, pictures it, then taps a row or swipes it away.
    private func drawer(_ source: XCUIElement?, _ name: String, then row: String? = nil) {
        guard let source else { return XCTFail("Nothing to open: " + name) }
        source.tap()
        let d = app.descendants(matching: .any).matching(identifier: "drawer").firstMatch
        let ok = d.waitForExistence(timeout: 5)
        sleep(1)
        shot(name)
        XCTAssert(ok, "No native drawer: " + name)
        if let row {
            // A long drawer only holds what is on screen.
            let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", row)).firstMatch
            for _ in 0..<4 where !item.isHittable { d.swipeUp() }
            return item.tap()
        }
        d.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.99)))
        XCTAssert(d.waitForNonExistence(timeout: 5), "The drawer did not close: " + name)
        sleep(1)
    }

    /// Opens the menu that grows out of a glass button, pictures it and hands back one of its rows.
    private func menu(_ label: String, _ row: String, _ name: String) -> XCUIElement? {
        press(label)
        let item = app.collectionViews.buttons[row]
        let ok = item.waitForExistence(timeout: 5)
        sleep(1)
        shot(name)
        XCTAssert(ok, "No native menu: " + name)
        return ok ? item : nil
    }

    func testGlass() {
        openInbox("glass")
        app.webViews.firstMatch.swipeDown(velocity: .slow)
        sleep(1)
        shot("glass-scrolled")

        drawer(menu("More", "Sort and filter", "glass-menu"), "glass-sort")
        menu("Choose app", "Treehouse", "glass-target")?.tap()
        sleep(1)

        let field = app.webViews.textViews.allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(field, "No message box")
        field?.tap()
        sleep(1)
        shot("glass-keyboard")
        app.typeText("A swing under the oldest branch, wide enough for two")
        sleep(1)
        shot("glass-typed")
        // The left margin is empty; further in, the tap can land on a score card and open its drawer.
        app.webViews.firstMatch.coordinate(withNormalizedOffset: .init(dx: 0.08, dy: 0.4)).tap()
        sleep(1)

        let more = app.webViews.buttons.matching(NSPredicate(format: "label == 'More actions'")).allElementsBoundByIndex.last(where: {
            // One under the header or the message box takes the tap for something else.
            $0.isHittable && (0.25...0.65).contains($0.frame.midY / app.frame.height)
        })
        drawer(more ?? app.webViews.firstMatch, "glass-idea", then: "Create thread")
        // Naming the thread is the page's own drawer, which has to clear the keyboard.
        let create = app.webViews.buttons.matching(NSPredicate(format: "label == 'Create Thread'")).firstMatch
        XCTAssert(create.waitForExistence(timeout: 5), "No drawer to name the thread")
        sleep(1)
        shot("glass-naming")
        XCTAssert(create.isHittable, "The keyboard covers the drawer")
        create.tap()
        XCTAssert(seen("Back", 5), "No header in the thread")
        sleep(1)
        shot("glass-thread")
        press("Back")
        sleep(1)

        press("Back")
        sleep(1)
        shot("glass-back")
        XCTAssertNil(page("Back"), "Back did not leave the chat")
        app.webViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Claude'")).firstMatch.tap()
        XCTAssert(seen("Suggestions", 10), "No Suggestions button in the Claude chat")
        sleep(1)
        drawer(page("Suggestions"), "glass-suggestions")
        // Lets the service worker finish storing the page for the offline run.
        sleep(8)
    }

    func testFlat() { openInbox("flat") }
    func testContrast() { openInbox("contrast") }
    func testOffline() { openInbox("offline") }
}
