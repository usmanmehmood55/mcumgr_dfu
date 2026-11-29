import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // Wide enough for the device pane, and tall enough for every step.
    self.setContentSize(NSSize(width: 1000, height: 720))
    self.contentMinSize = NSSize(width: 480, height: 560)
    self.center()
    self.delegate = self

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }

  // Closing the only window quits. Quit instead, with the window still there,
  // so the app can ask first while an update is running.
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    NSApp.terminate(sender)
    return false
  }
}
