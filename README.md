# Commaplace for iOS

A thin native shell around [Commaplace](https://ideas.ruforge.app). The page fills the whole screen, its floating buttons are drawn in real Liquid Glass, and the device's Reduce Transparency and Increase Contrast settings reach the page.

There is no Mac behind this. Every push builds the app on a GitHub macOS runner, opens it in an iPhone simulator, and uploads screenshots and a recording as the `look-` artifacts.

`project.yml` is the project; `xcodegen` turns it into an Xcode one.
