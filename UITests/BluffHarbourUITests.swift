import XCTest

// Bluff Harbour iOS — UI tests: screenshots of the main screens, and (with BH_E2E_DIR) lobby interop with a browser
// player run by ci/web-peer.mjs on the public web build.
//
// Environment (xcodebuild passes TEST_RUNNER_<NAME> to the runner as <NAME>; simulator processes can write host paths):
//   BH_SHOTS_DIR  host directory for PNG copies of every screenshot (each is also an XCTAttachment kept in the
//                 result bundle). The PNGs are the portrait framebuffer; CI rotates them upright afterwards.
//   BH_E2E_DIR    coordination directory shared with ci/web-peer.mjs (the file protocol is described at the top of
//                 that script). Unset: the browser-interop parts are skipped with XCTSkip; the screenshots of the
//                 title, solo table, lobby and join screens are still taken.
// The tests run in name order (test1 … test6): test2a to test2d play solo tables (a first table on a fresh
// install, a table played to the result screen, a launch over saved data shaped as the 1.0.0 game left it, a table
// left and resumed);
// test4 and test5 follow the browser's phase B started by test3's end; test6 needs nothing from the others (it makes
// the start page fail and photographs the app's Retry message).

private let codePattern = "[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}"
private let appPlayer = "iPhone"
private let webGuest = "WebGuest"
private let webHost = "WebHost"

private struct UITestFailure: LocalizedError, CustomStringConvertible {
    let description: String
    var errorDescription: String? { description }
}

final class BluffHarbourUITests: XCTestCase {
    private var failShots = 0

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Tests

    @MainActor
    func test1Title() throws {
        // First-run state. (The -BHDiagnostics probe runs in CI's smoke launch before this suite.) -BHHoldSplash keeps
        // the launch splash 4 s past the first paint so it can be photographed.
        let app = launch(reset: true, extraArguments: ["-BHHoldSplash"])
        let splash = app.descendants(matching: .any)["splash"]
        if poll(10, until: { splash.exists }) {
            shot("00-splash")
        } else {
            print("note: the launch splash was already gone; no 00-splash.png")
        }
        try waitForButton(app, "Play", timeout: 60)
        try require("the launch splash to fade out", 15) { !splash.exists }
        settle(1.5)
        shot("01-title")
        // The other landscape (Dynamic Island on the right). The PNG is the portrait framebuffer turned for
        // landscapeLeft, so this one ends up upside down.
        XCUIDevice.shared.orientation = .landscapeRight
        settle(2)
        shot("01b-title-landscape-right")
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    /// A fresh install's first Play: the first-table card ("Your first table", the table stakes, "Deal me in") over a
    /// dealt table whose bots play on while the player's own turn waits; a stake on the card deals again at those
    /// stakes; after the card, tips point at the dice and the picker until the first move.
    @MainActor
    func test2aFirstTable() throws {
        let app = launch(reset: true)
        try waitForButton(app, "Play", timeout: 60).tap()
        let card = staticText(app, containing: "Your first table")
        let dealMeIn = button(app, "Deal me in")
        try require("the first-table card (\"Your first table\", Deal me in)", 20) { card.exists && dealMeIn.exists }
        for stake in ["Greenhorn", "Harbour", "Veteran"] {
            try require("the \(stake) stake on the card", 10) { element(app, stake).exists }
        }
        settle(1)
        shot("02-first-table-card")

        // The card holds the player's turn clock (30 s a turn): the bots bid round to the player, then the table waits.
        let bid = bidButton(app)
        try require("my first turn while the card is open (the computer players bid round to me)", 60) {
            bid.exists && bid.isEnabled
        }
        settle(35)
        guard card.exists, bid.exists, bid.isEnabled, !continueButton(app).exists else {
            failShots += 1
            shot("FAIL-\(testName)-\(failShots)")
            throw UITestFailure(description: "35 s into my first turn with the card open the turn did not wait "
                                + "(card \(card.exists), Bid enabled \(bid.exists && bid.isEnabled), reveal \(continueButton(app).exists))")
        }
        print("note: my turn waited 35 s under the first-table card")

        // Greenhorn on the card deals the table again at those stakes, the card still open. The HUD then names the
        // stakes ("Greenhorn table", the name a text of its own): one more element labelled Greenhorn than the
        // card's own button.
        let greenhorns = app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", "Greenhorn"))
        let before = greenhorns.count
        element(app, "Greenhorn").tap()
        if !poll(8, until: { shows(app, "A good table to learn on") }) {
            print("note: the first tap on Greenhorn did not register; tapping its centre once more")
            shot("02-greenhorn-first-tap")
            element(app, "Greenhorn").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        try require("the Greenhorn table (HUD) with the card still open", 20) {
            greenhorns.count > before && card.exists && shows(app, "A good table to learn on")
        }
        settle(1)
        shot("02a-first-table-greenhorn")

        dealMeIn.tap()
        try require("the card to close", 10) { !card.exists }
        let tips = ["Only you can see them", "Your move: choose how many"]
        try require("a first-table tip at the dice or the picker", 60) { tips.contains { shows(app, $0) } }
        try require("my turn (an enabled Bid/Raise button)", 90) { bid.exists && bid.isEnabled && bid.isHittable }
        settle(1)
        shot("02b-first-table-tips")
        print("tapping \(bid.label)")
        bid.tap()
        try require("the tips to go after my first move", 10) { !tips.contains { shows(app, $0) } }
        settle(1.5)
        shot("03-solo-after-bid")
    }

    /// The second table (no card any more): Table setup keeps the stakes chosen on the card; heads-up against one
    /// computer player, played by touch to the result screen, which reviews the player's decisions.
    @MainActor
    func test2bTableToResult() throws {
        let app = launch(reset: false)
        let setup = try waitForButton(app, "Table setup", timeout: 60)
        setup.tap()
        // As on the first-table card: a slow simulator can lose the first tap.
        if !poll(10, until: { shows(app, "Pull up a chair") }), setup.exists, setup.isHittable {
            print("note: the first tap on Table setup did not register; tapping it once more")
            setup.tap()
        }
        try require("the setup screen with the Greenhorn stakes chosen on the card", 20) {
            shows(app, "Pull up a chair") && shows(app, "A good table to learn on")
        }
        // The first computer player's card: one seat against you.
        // It can be pressed in, and WebKit gives such a button the type of a switch.
        let mags = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS[c] %@ AND elementType IN %@", "Old Mags",
            [XCUIElement.ElementType.button, .switch, .toggle].map(\.rawValue))).firstMatch
        try require("Old Mags's card", 20) { mags.exists && mags.isHittable }
        mags.tap()
        settle(1)
        shot("02c-setup-heads-up-greenhorn")
        let sitDown = button(app, containing: "Sit down")
        try require("the Sit down button", 10) { sitDown.exists && sitDown.isEnabled }
        sitDown.tap()
        let bid = bidButton(app)
        // At the table the only element labelled Greenhorn is the HUD's stakes name.
        try require("the heads-up Greenhorn table (10 dice)", 30) { element(app, "Greenhorn").exists && shows(app, "10 dice in play") }
        if staticText(app, containing: "Your first table").exists {
            throw UITestFailure(description: "the first-table card came back on the second table")
        }

        // Bid when no bid stands, call every standing bid a lie: the table ends within minutes. A reveal deals the
        // next round by itself 4.5 s after the call (logic.js revealTicks), and Next round goes with it. So Next round
        // is pressed once, as the reveal appears (the first press hurries the count), and the test then waits for the
        // table's next stable state (the next round dealt, or the result) instead of pressing into the table's own move.
        let liar = button(app, "Liar!")
        let dealAgain = button(app, "Deal again")
        var moves = 0, reveals = 0, stuck = false
        try require("the result screen", 300) {
            if dealAgain.exists { return true }
            let next = continueButton(app)
            if next.exists && next.isHittable {
                next.tap()
                reveals += 1
                if !poll(10, until: { !next.exists || dealAgain.exists }) { stuck = true; return true }
            } else if liar.exists && liar.isEnabled && liar.isHittable {
                liar.tap()
                moves += 1
            } else if bid.exists && bid.isEnabled && bid.isHittable {
                bid.tap()
                moves += 1
            }
            return false
        }
        if stuck {
            failShots += 1
            shot("FAIL-\(testName)-\(failShots)")
            throw UITestFailure(description: "the reveal was still up 10 s after Next round (it ends by itself after 4.5 s)")
        }
        print("note: the table ended after \(moves) moves of mine and \(reveals) reveals hurried with Next round")
        try require("the decisions review on the result screen", 10) { shows(app, "You chose like the Old Salt on") }
        settle(1.5)
        shot("03b-result-review")
    }

    /// An update installed over 1.0.0: the game's saved data as 1.0.0 left it (settings without table stakes, a record,
    /// a player name; no first-table flag). Settings, record and name carry over, the first Play shows the card once,
    /// and once read it stays away after a restart.
    @MainActor
    func test2cUpgradeOver100() throws {
        let saved: [String: String] = [
            "arcade.bluff-harbour.settings": #"{"bots":2,"onesWild":false,"exactCall":true,"v":2}"#,
            "arcade.bluff-harbour.record": #"{"games":7,"wins":3,"bestPlace":1,"streak":1,"bestStreak":2}"#,
            "arcade.bluff-harbour.name": #""Old Hand""#,
            "arcade.bluff-harbour.muted": "false",
        ]
        let seed = try String(decoding: JSONSerialization.data(withJSONObject: saved, options: [.sortedKeys]), as: UTF8.self)
        var app = launch(reset: true, extraArguments: ["-BHSeedStorage", seed])
        try waitForButton(app, "Play", timeout: 60)
        try require("the 1.0.0 record on the title screen", 10) { shows(app, "Tables won 3 of 7") }
        settle(1)
        shot("12-upgrade-title")

        try waitForButton(app, "Join lobby", timeout: 10).tap()
        let name = field(app, placeholder: "Your name")
        try require("the name saved by 1.0.0 in the join screen", 20) { name.exists && fieldText(name) == "Old Hand" }
        dismissKeyboard(app, tapping: "Join the table")
        try waitForButton(app, "Back", timeout: 10).tap()
        try waitForButton(app, "Play", timeout: 10).tap()
        let card = staticText(app, containing: "Your first table")
        try require("the first-table card on the first table after the update", 20) { card.exists }
        try require("the 1.0.0 table settings (ones not wild, exact call, Harbour stakes)", 10) {
            shows(app, "Ones not wild") && shows(app, "Exact call") && shows(app, "The house table")
        }
        try require("three seats (two computer players, as saved)", 10) { shows(app, "15 dice in play") }
        settle(1)
        shot("12a-upgrade-first-table")
        button(app, "Deal me in").tap()
        try require("the card to close", 10) { !card.exists }

        // WebKit writes localStorage from its own process a moment later; let the card's flag land before the kill.
        settle(3)
        app.terminate()
        app = launch(reset: false)
        // The table left unfinished is offered again, so Play now reads New table.
        try waitForButton(app, "New table", timeout: 60).tap()
        let bid = bidButton(app)
        try require("the table after the restart", 30) { shows(app, "dice in play") && bid.exists }
        let tips = ["Only you can see them", "Your move: choose how many"]
        try require("the first-table tips (the card was read before the restart)", 60) { tips.contains { shows(app, $0) } }
        if poll(5, until: { staticText(app, containing: "Your first table").exists }) {
            throw UITestFailure(description: "the first-table card came back after it was read and the app restarted")
        }
        settle(1)
        shot("12b-upgrade-after-restart")
    }

    /// The table menu and a solo table kept across a restart (1.2.0): leave from the menu, the title offers the round
    /// again, and after the app was closed for good it still does and deals that table back.
    @MainActor
    func test2dLeaveAndResume() throws {
        var app = launch(reset: true)
        try waitForButton(app, "Play", timeout: 60).tap()
        try waitForButton(app, "Deal me in", timeout: 20).tap()
        try require("the table", 20) { shows(app, "20 dice in play") }
        try require("the Table menu button", 10) { menuButton(app).exists }
        menuButton(app).tap()
        try require("the table menu", 10) { shows(app, "The table waits") && button(app, "Back to the table").exists }
        settle(1)
        shot("13-table-menu")
        try waitForButton(app, "Leave table", timeout: 10).tap()
        let resume = button(app, containing: "Resume round")
        try require("Resume and New table on the title screen", 20) { resume.exists && button(app, "New table").exists }
        settle(3)
        app.terminate()
        app = launch(reset: false)
        let resumeAgain = button(app, containing: "Resume round")
        try require("Resume after the app was closed", 60) { resumeAgain.exists && resumeAgain.isEnabled }
        settle(1)
        shot("13a-title-resume")
        resumeAgain.tap()
        // As on the title in test2b: a slow simulator can lose the first tap after a launch.
        if !poll(10, until: { shows(app, "dice in play") }), resumeAgain.exists, resumeAgain.isHittable {
            print("note: the first tap on Resume did not register; tapping it once more")
            resumeAgain.tap()
        }
        try require("the same table back", 20) { shows(app, "dice in play") && menuButton(app).exists }
        settle(1)
        shot("13b-resumed-table")
    }

    @MainActor
    func test3LobbyCreated() throws {
        let e2e = BluffHarbourUITests.dir("BH_E2E_DIR")
        if let e2e = e2e {
            // However this test ends, tell the browser so it moves on to phase B.
            addTeardownBlock { BluffHarbourUITests.write("done", to: e2e, "app-left.txt") }
        }
        let app = launch(reset: true)
        try waitForButton(app, "Create lobby", timeout: 60).tap()
        var code = ""
        try require("a six-character room code (the lobby reached the signalling server)", 90) {
            // The first tap after a launch can get lost: still on the title means it did.
            let create = button(app, "Create lobby")
            if create.exists && create.isHittable { create.tap(); settle(2) }
            code = roomCode(app) ?? ""
            return !code.isEmpty
        }
        print("app room \(code)")
        let name = field(app, placeholder: "Your name")
        try require("the lobby name field", 20) { name.exists }
        enter(appPlayer, into: name, app: app, submit: true, typingShot: "04a-lobby-name-keyboard")
        dismissKeyboard(app, tapping: "Your lobby")
        settle(1)
        shot("04-lobby-created")

        if let e2e = e2e {
            BluffHarbourUITests.write(code, to: e2e, "app-room.txt")
            try require("\(webGuest) in the app's lobby (the browser joins through the invite)", 120) {
                shows(app, webGuest)
            }
            _ = poll(30, until: { BluffHarbourUITests.read(e2e, "web-joined.txt") != nil })
            settle(1)
            shot("05-lobby-web-guest")
        }

        let share = button(app, "Share")
        if share.exists && share.isEnabled {
            share.tap()
            if poll(15, until: { shareSheetUp(app) }) {
                settle(1.5)
                shot("06-share-sheet")
                dismissShareSheet(app)
            } else {
                shot("06-share-sheet")
                print("note: no share sheet recognised after tapping Share")
            }
        } else {
            print("note: no enabled Share button in the lobby")
        }

        let close = button(app, "Close lobby")
        try require("the Close lobby button", 20) { close.exists && close.isHittable }
        close.tap()
        try require("the title screen after closing the lobby", 20) { button(app, "Play").exists }
        if let e2e = e2e {
            BluffHarbourUITests.write("closed", to: e2e, "app-left.txt")
        } else {
            throw XCTSkip("BH_E2E_DIR is not set: the browser-guest part was skipped")
        }
    }

    @MainActor
    func test4JoinByCode() throws {
        let e2e = BluffHarbourUITests.dir("BH_E2E_DIR")
        if let e2e = e2e {
            addTeardownBlock { BluffHarbourUITests.write("done", to: e2e, "app-left-b.txt") }
        }
        let app = launch(reset: false)
        try waitForButton(app, "Join lobby", timeout: 60).tap()
        let codeField = field(app, placeholder: "e.g. K7MP2Q")
        try require("the room code field", 20) { codeField.exists }
        dismissKeyboard(app, tapping: "Join the table")
        settle(1)
        shot("07-join-by-code")

        guard let dir = e2e else { throw XCTSkip("BH_E2E_DIR is not set: joining the browser's lobby was skipped") }
        var code = ""
        try require("web-room.txt (the browser's lobby)", 240) {
            code = BluffHarbourUITests.read(dir, "web-room.txt") ?? ""
            return code.range(of: "^\(codePattern)$", options: .regularExpression) != nil
        }
        print("browser room \(code)")
        // Enter in the code field joins at once when the name field is filled (the name is saved by test3),
        // otherwise it moves the focus to the name field.
        enter(code, into: codeField, app: app, submit: true, typingShot: "07a-join-code-keyboard")
        settle(2)
        let name = field(app, placeholder: "Your name")
        let join = button(app, "Join")
        // As in test5: only `exists` may be asked of a Join button that is about to go, so the join gets its time first.
        if !poll(20, until: { button(app, "Leave").exists }) {
            if join.exists && join.isEnabled && name.exists && fieldText(name).isEmpty {
                app.typeText(appPlayer + "\n")
                settle(2)
            }
            if join.exists && join.isEnabled && join.isHittable && !shows(app, webHost) {
                dismissKeyboard(app, tapping: "Join the table")
                if join.exists && join.isHittable { join.tap() }
            }
        }
        try require("\(webHost) in the app's lobby (joined by code)", 90) {
            shows(app, webHost) && button(app, "Leave").exists
        }
        _ = poll(30, until: { BluffHarbourUITests.read(dir, "web-saw-app.txt") != nil })
        dismissKeyboard(app, tapping: "The lobby")
        settle(1)
        shot("08-joined-web-host")
        let leave = button(app, "Leave")
        try require("the Leave button", 20) { leave.exists && leave.isHittable }
        leave.tap()
        try require("the title screen after leaving", 20) { button(app, "Play").exists }
        BluffHarbourUITests.write("left", to: dir, "app-left-b.txt")
    }

    @MainActor
    func test5DeepLink() throws {
        guard let dir = BluffHarbourUITests.dir("BH_E2E_DIR") else {
            throw XCTSkip("BH_E2E_DIR is not set: the deep-link join needs the browser's lobby")
        }
        addTeardownBlock { BluffHarbourUITests.write("done", to: dir, "app-done.txt") }
        guard #available(iOS 16.4, *) else { throw XCTSkip("XCUIApplication.open(_:) needs iOS 16.4") }
        let code = BluffHarbourUITests.read(dir, "web-room.txt") ?? ""
        guard code.range(of: "^\(codePattern)$", options: .regularExpression) != nil else {
            throw UITestFailure(description: "no browser room in web-room.txt (\(code.debugDescription))")
        }
        let app = launch(reset: false)
        try waitForButton(app, "Play", timeout: 60)
        guard let link = URL(string: "bluffharbour://join?room=\(code)") else {
            throw UITestFailure(description: "bad deep link for \(code)")
        }
        app.open(link)

        // The client rejoins on its own with the saved seat and name, some seconds after its join screen shows (it
        // waits for the signalling server); otherwise accept the join screen (or the app's "Join table?" question,
        // should a lobby still be live). Only a join screen still up after 20 s is answered, and until then only
        // `exists` is asked of its button: any other query on a button that has just gone fails the test.
        var joinTapped = false
        var joinShownSince: Date?
        try require("\(webHost) in the app's lobby after \(link.absoluteString)", 120) {
            let alert = app.alerts.firstMatch
            if alert.exists {
                let accept = alert.buttons.matching(NSPredicate(format: "label ==[c] %@", "Join")).firstMatch
                if accept.exists { accept.tap() }
                return false
            }
            if shows(app, webHost) && button(app, "Leave").exists { return true }
            let join = button(app, "Join")
            guard !joinTapped, join.exists else {
                joinShownSince = nil
                return false
            }
            let since = joinShownSince ?? Date()
            joinShownSince = since
            guard Date().timeIntervalSince(since) >= 20, join.isEnabled, join.isHittable else { return false }
            print("note: the join screen stayed up 20 s; answering it")
            let name = field(app, placeholder: "Your name")
            if name.exists && fieldText(name) != appPlayer {
                enter(appPlayer, into: name, app: app, submit: true)
            } else {
                join.tap()
            }
            joinTapped = true
            return false
        }
        _ = poll(30, until: { BluffHarbourUITests.read(dir, "web-saw-app-2.txt") != nil })
        settle(1)
        shot("09-deeplink-join")

        guard let bad = URL(string: "bluffharbour://join?room=BAD") else { return }
        app.open(bad)
        try require("the malformed-invite message", 30) {
            app.alerts.firstMatch.exists || shows(app, "valid room code") || shows(app, "looks broken")
        }
        settle(1)
        shot("10-bad-invite")
        let alert = app.alerts.firstMatch
        if alert.exists {
            print("bad invite alert: \(alert.label)")
            let ok = alert.buttons.firstMatch
            if ok.exists { ok.tap() }
        }
    }

    @MainActor
    func test6StartPageFails() throws {
        // -BHFailStart (test hook): every start-page load fails, 1 s after it starts, as when nothing answers on the
        // port. The app retries quietly after 1 s, 2 s and 4 s, then says so with a Retry button; Retry tries again.
        let app = launch(reset: false, extraArguments: ["-BHFailStart"])
        let retry = app.alerts.firstMatch.buttons["Retry"]
        try require("the \"did not load\" message with Retry", 40) { retry.exists }
        try require("the message text", 5) { shows(app, "The game did not load.") }
        settle(1)
        shot("11-load-failed")
        retry.tap()
        // The next try fails a second later and brings the message straight back.
        guard poll(5, every: 0.1, until: { !retry.exists }) else {
            throw UITestFailure(description: "the message stayed up after Retry")
        }
        try require("the message again after the retried load failed", 15) { retry.exists }
    }

    // MARK: - App

    @MainActor
    private func launch(reset: Bool, extraArguments: [String] = []) -> XCUIApplication {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = (reset ? ["-BHResetData"] : []) + extraArguments
        _ = addUIInterruptionMonitor(withDescription: "system permission alert") { alert in
            for label in ["Allow", "Allow While Using App"] {
                let b = alert.buttons[label]
                if b.exists { b.tap(); return true }
            }
            return false
        }
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        return app
    }

    // MARK: - Queries (web content: labels are the visible text; CSS may upper-case it, so compare case-insensitively)

    @MainActor
    private func button(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label ==[c] %@", label)).firstMatch
    }

    /// The three lines in the HUD's corner. A button with aria-haspopup reaches the tests as another type than a plain one.
    @MainActor
    private func menuButton(_ app: XCUIApplication) -> XCUIElement { element(app, "Table menu") }

    @MainActor
    private func button(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    /// Any element whose whole label is `label` (the table-stakes choices are buttons with role="radio").
    @MainActor
    private func element(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", label)).firstMatch
    }

    /// #btn-bid reads "Bid" while no bid stands and "Raise" once one does.
    @MainActor
    private func bidButton(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label ==[c] %@ OR label ==[c] %@", "Bid", "Raise")).firstMatch
    }

    /// #btn-continue after a reveal: "Next round ›", or "Final tally ›" when the table is decided for you.
    @MainActor
    private func continueButton(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@ OR label BEGINSWITH[c] %@", "Next round", "Final tally")).firstMatch
    }

    @MainActor
    private func staticText(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    @MainActor
    private func shows(_ app: XCUIApplication, _ text: String) -> Bool {
        staticText(app, containing: text).exists
            || app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch.exists
    }

    @MainActor
    private func field(_ app: XCUIApplication, placeholder: String) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == %@ OR label == %@", placeholder, placeholder)).firstMatch
    }

    @MainActor
    private func fieldText(_ field: XCUIElement) -> String {
        let value = (field.value as? String) ?? ""
        return value == (field.placeholderValue ?? "") ? "" : value
    }

    /// The lobby's room code: the six-character text of #lobby-code, else the ?room= of the invite link field.
    @MainActor
    private func roomCode(_ app: XCUIApplication) -> String? {
        let codes = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", codePattern))
        if codes.count > 0 { return codes.firstMatch.label }
        for f in app.textFields.allElementsBoundByIndex {
            guard let value = f.value as? String,
                  let r = value.range(of: "room=\(codePattern)", options: .regularExpression) else { continue }
            return String(value[r].dropFirst("room=".count))
        }
        return nil
    }

    @MainActor
    @discardableResult
    private func waitForButton(_ app: XCUIApplication, _ label: String, timeout: TimeInterval) throws -> XCUIElement {
        let b = button(app, label)
        try require("the \(label) button", timeout) { b.exists && b.isEnabled }
        return b
    }

    // MARK: - Typing

    /// Replaces a web text field's text by touch and the keyboard; `submit` ends with Return (the page's Enter).
    /// `typingShot` names a screenshot taken with the text typed and the field still focused (keyboard-safe layout).
    @MainActor
    private func enter(_ text: String, into field: XCUIElement, app: XCUIApplication, submit: Bool, typingShot: String? = nil) {
        let existing = fieldText(field)
        // Tap near the right edge so the caret lands after any existing text.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        if !poll(5, until: { app.keyboards.count > 0 }) {
            field.tap()
            _ = poll(5, until: { app.keyboards.count > 0 })
        }
        let deletes = String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count)
        app.typeText(deletes + text)
        if let typingShot = typingShot {
            settle(1)
            print("keyboards on screen while typing: \(app.keyboards.count)")
            shot(typingShot)
        }
        if submit { app.typeText("\n") }
    }

    /// Closes the software keyboard: the form bar's Done, else a tap on the screen's heading (blurs the field). The
    /// heading is matched whole so the tap never lands on a button whose text merely contains it.
    @MainActor
    private func dismissKeyboard(_ app: XCUIApplication, tapping heading: String) {
        guard app.keyboards.count > 0 else { return }
        let done = button(app, "Done")
        if done.exists && done.isHittable { done.tap() }
        if poll(3, until: { app.keyboards.count == 0 }) { return }
        let text = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", heading)).firstMatch
        if text.exists && text.isHittable { text.tap() }
        _ = poll(3, until: { app.keyboards.count == 0 })
    }

    // MARK: - Share sheet

    @MainActor
    private func shareSheetUp(_ app: XCUIApplication) -> Bool {
        app.otherElements["ActivityListView"].exists
            || app.navigationBars["UIActivityContentView"].exists
            || button(app, "Close").exists
    }

    @MainActor
    private func dismissShareSheet(_ app: XCUIApplication) {
        for label in ["Close", "Cancel"] {
            let b = button(app, label)
            if b.exists && b.isHittable { b.tap(); break }
        }
        if poll(5, until: { !shareSheetUp(app) }) { return }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).tap()
        if poll(5, until: { !shareSheetUp(app) }) { return }
        app.swipeDown()
        _ = poll(5, until: { !shareSheetUp(app) })
    }

    // MARK: - Waiting and screenshots

    @MainActor
    @discardableResult
    private func poll(_ timeout: TimeInterval, every interval: TimeInterval = 0.5, until condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while true {
            if condition() { return true }
            if Date() >= end { return false }
            RunLoop.current.run(until: Date().addingTimeInterval(interval))
        }
    }

    @MainActor
    private func settle(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    /// Waits for `condition`; on timeout takes a FAIL screenshot and throws a failure naming `what`.
    @MainActor
    private func require(_ what: String, _ timeout: TimeInterval, _ condition: () -> Bool) throws {
        if poll(timeout, until: condition) { return }
        failShots += 1
        shot("FAIL-\(testName)-\(failShots)")
        throw UITestFailure(description: "timed out after \(Int(timeout)) s waiting for \(what)")
    }

    /// The method name, e.g. "test3LobbyCreated" from "-[BluffHarbourUITests test3LobbyCreated]".
    private var testName: String {
        let words = name.split(separator: " ")
        return String((words.last ?? Substring(name)).filter { $0.isLetter || $0.isNumber })
    }

    /// Screenshot of the whole screen (share sheets and alerts included): an attachment kept in the result bundle,
    /// and a PNG in BH_SHOTS_DIR.
    @MainActor
    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let dir = BluffHarbourUITests.dir("BH_SHOTS_DIR") else { return }
        do {
            try screenshot.pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
        } catch {
            print("could not write \(name).png: \(error)")
        }
    }

    // MARK: - Host files

    private static func dir(_ key: String) -> URL? {
        guard let path = ProcessInfo.processInfo.environment[key], !path.isEmpty else { return nil }
        let url = URL(fileURLWithPath: path, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func write(_ text: String, to dir: URL, _ name: String) {
        do {
            try (text + "\n").write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
            print("wrote \(name): \(text)")
        } catch {
            print("could not write \(name): \(error)")
        }
    }

    private static func read(_ dir: URL, _ name: String) -> String? {
        guard let text = try? String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8) else { return nil }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
