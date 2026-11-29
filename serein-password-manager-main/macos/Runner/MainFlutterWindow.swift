import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    let fileChannel = FlutterMethodChannel(
      name: "serein/file_dialogs",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    fileChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "NO_WINDOW", message: nil, details: nil))
        return
      }

      switch call.method {
      case "openVault":
        let panel = NSOpenPanel()
        panel.allowedFileTypes = ["kdbx"]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.beginSheetModal(for: self) { response in
          result(response == .OK ? panel.url?.path : nil)
        }
      case "saveVault":
        let panel = NSSavePanel()
        panel.allowedFileTypes = ["kdbx"]
        let arguments = call.arguments as? [String: String]
        panel.nameFieldStringValue = arguments?["suggestedName"] ?? "mi-boveda.kdbx"
        panel.beginSheetModal(for: self) { response in
          result(response == .OK ? panel.url?.path : nil)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }
}
