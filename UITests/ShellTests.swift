import XCTest

final class ShellTests: XCTestCase {
    // Made-up ideas for a signed-out page. Nothing here is a real one.
    private let seed = """
    localStorage['ideaVault.track']='off';
    localStorage['ideaVault.v1']=JSON.stringify({apps:['Treehouse','Lighthouse'],lastApp:'Treehouse',colors:{Treehouse:'#8fa86e',Lighthouse:'#6a9bcc'},xp:60,
     ideas:['Rope ladder that rolls up','Slide instead of stairs','Paint the door yellow','A bell by the entrance','Skylight over the bed','Hammock between the branches','Bird feeder outside the window','Pulley basket for snacks','Lantern on every step','Secret shelf behind the map','Weather vane shaped like a fox','Trapdoor with a soft close']
      .map((t,n)=>({id:'demo'+n,t,app:n%3?'Treehouse':'Lighthouse',st:'open',imp:1+n%5,eff:1+n*2%5,hype:1+n*3%5,c:Date.now()-(14-n)*36e5,notes:[],steps:[],xr:1,xs:1}))});
    """
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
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
        let inbox = app.webViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'inbox'")).firstMatch
        let ok = inbox.waitForExistence(timeout: 60)
        sleep(2)
        shot(prefix + "-list")
        XCTAssert(ok, "The channel list never appeared")
        inbox.tap()
        let back = app.buttons["glass.back"].waitForExistence(timeout: 10)
        sleep(1)
        shot(prefix + "-chat")
        XCTAssert(back, "No glass over the header")
    }

    func testGlass() {
        openInbox("glass")
        app.webViews.firstMatch.swipeDown(velocity: .slow)
        sleep(1)
        shot("glass-scrolled")

        app.buttons["glass.chmore"].tap()
        sleep(1)
        shot("glass-menu")
        XCTAssertFalse(app.buttons["glass.back"].exists, "Glass floats above an open menu")
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.2)).tap()
        XCTAssert(app.buttons["glass.back"].waitForExistence(timeout: 5), "Glass did not return after the menu closed")

        app.webViews.textViews.firstMatch.tap()
        sleep(2)
        shot("glass-keyboard")

        app.buttons["glass.back"].tap()
        sleep(1)
        shot("glass-back")
        XCTAssertFalse(app.buttons["glass.back"].exists, "Back did not leave the chat")
        // Lets the service worker finish storing the page for the offline run.
        sleep(8)
    }

    func testFlat() { openInbox("flat") }
    func testContrast() { openInbox("contrast") }
    func testOffline() { openInbox("offline") }
}
