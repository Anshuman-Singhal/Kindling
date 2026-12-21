import ServiceManagement

/// Opens Kindling when you log in, through macOS's own Login Items
/// (System Settings → General → Login Items), so you can see and change it there too.
@MainActor
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Kindling: couldn't change the login item: \(error)")
        }
    }
}
