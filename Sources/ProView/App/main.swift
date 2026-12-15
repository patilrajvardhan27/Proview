import AppKit

// The first controller created becomes NSDocumentController.shared.
let documentController = ReaderDocumentController()
let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.mainMenu = MainMenuBuilder.build()
application.setActivationPolicy(.regular)
Theme.apply(to: application)
application.run()
