# Commaplace for iOS

A thin native shell around [Commaplace](https://ideas.ruforge.app). The page fills the whole screen, its floating buttons are drawn in real Liquid Glass, and the device's Reduce Transparency and Increase Contrast settings reach the page.

Google and Apple sign-in run in the system's own sheets (`App/SignIn.swift`), and the page finishes them with the server.

There is no Mac behind this. Running the `Simulator` workflow by hand builds the app on a GitHub macOS runner, opens it in an iPhone simulator, and uploads screenshots and a recording as the `look-` artifacts.

Running the `TestFlight` workflow by hand signs the app and uploads it to App Store Connect.

`project.yml` is the project; `xcodegen` turns it into an Xcode one.
