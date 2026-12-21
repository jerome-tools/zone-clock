// ZoneClock: the time in other cities, in your Mac's menu bar.
//
// - Pick any cities. The ones you tick "Show in menu bar" appear there ("SF 9:41  NYC 12:41").
// - Click it to see every city with its date and how far ahead or behind you it is.
// - Updates exactly on the minute, and after sleep or a time zone change.
import AppKit
import ServiceManagement

struct City: Codable, Equatable {
    var name: String
    var zone: String
    var inBar: Bool
}

enum Store {
    static let key = "cities"
    static func load() -> [City] {
        if let data = UserDefaults.standard.data(forKey: key),
           let cities = try? JSONDecoder().decode([City].self, from: data) { return cities }
        return [City(name: "San Francisco", zone: "America/Los_Angeles", inBar: true)]
    }
    static func save(_ cities: [City]) {
        if let data = try? JSONEncoder().encode(cities) { UserDefaults.standard.set(data, forKey: key) }
    }
}

/// "America/Los_Angeles" -> "Los Angeles". Every city name macOS knows, mapped to its time zone.
let knownCities: [(name: String, zone: String)] = {
    var seen = Set<String>()
    return TimeZone.knownTimeZoneIdentifiers.compactMap { id -> (String, String)? in
        guard id.contains("/"), !id.hasPrefix("Etc/") else { return nil }
        let name = (id.split(separator: "/").last.map(String.init) ?? id).replacingOccurrences(of: "_", with: " ")
        guard seen.insert(name).inserted else { return nil }
        return (name, id)
    }.sorted { $0.0 < $1.0 }
}()

/// "San Francisco" -> "SF", "New York" -> "NY", "Tokyo" -> "Tokyo".
func shortName(_ name: String) -> String {
    let words = name.split(separator: " ")
    if words.count > 1 { return words.compactMap { $0.first.map(String.init) }.joined().uppercased() }
    return name
}

func offsetText(_ zone: TimeZone, _ now: Date) -> String {
    let diff = zone.secondsFromGMT(for: now) - TimeZone.current.secondsFromGMT(for: now)
    if diff == 0 { return "same time as you" }
    let hours = Double(abs(diff)) / 3600
    let text = hours == hours.rounded() ? String(Int(hours)) : String(hours)
    return "\(text) h \(diff < 0 ? "behind" : "ahead of") you"
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private var cities = Store.load()
    private var timer: Timer?

    func applicationDidFinishLaunching(_ note: Notification) {
        item.button?.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        menu.delegate = self
        item.menu = menu
        refresh()
        let center = NotificationCenter.default
        for name in [NSNotification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange, NSLocale.currentLocaleDidChangeNotification] {
            center.addObserver(self, selector: #selector(refresh), name: name, object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refresh), name: NSWorkspace.didWakeNotification, object: nil)
    }

    private func timeString(_ zone: TimeZone, _ now: Date) -> String {
        let f = DateFormatter()
        f.timeZone = zone
        f.dateStyle = .none
        f.timeStyle = .short
        return f.string(from: now)
    }

    @objc private func refresh() {
        let now = Date()
        let shown = cities.filter { $0.inBar }
        if shown.isEmpty {
            item.button?.title = ""
            item.button?.image = NSImage(systemSymbolName: "globe", accessibilityDescription: "ZoneClock")
        } else {
            item.button?.image = nil
            item.button?.title = shown.map { city -> String in
                let t = timeString(TimeZone(identifier: city.zone) ?? .current, now)
                return shown.count == 1 ? t : "\(shortName(city.name)) \(t)"
            }.joined(separator: "   ")
        }
        // Fire again right at the start of the next minute.
        timer?.invalidate()
        let next = Calendar.current.nextDate(after: now, matching: DateComponents(second: 0), matchingPolicy: .nextTime) ?? now.addingTimeInterval(60)
        let t = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in self?.refresh() }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let now = Date()
        let day = DateFormatter()
        day.dateFormat = "EEE d MMM"
        for (i, city) in cities.enumerated() {
            let zone = TimeZone(identifier: city.zone) ?? .current
            day.timeZone = zone
            let title = "\(city.name)   \(timeString(zone, now)), \(day.string(from: now))"
            let row = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            row.state = city.inBar ? .on : .off
            let sub = NSMenu()
            let info = NSMenuItem(title: offsetText(zone, now).prefix(1).uppercased() + offsetText(zone, now).dropFirst(), action: nil, keyEquivalent: "")
            info.isEnabled = false
            sub.addItem(info)
            sub.addItem(.separator())
            sub.addItem(action("Show in menu bar", #selector(toggleBar(_:)), tag: i, state: city.inBar))
            sub.addItem(action("Rename…", #selector(rename(_:)), tag: i))
            sub.addItem(action("Move up", #selector(moveUp(_:)), tag: i, enabled: i > 0))
            sub.addItem(action("Remove", #selector(remove(_:)), tag: i))
            row.submenu = sub
            menu.addItem(row)
        }
        if !cities.isEmpty { menu.addItem(.separator()) }
        menu.addItem(action("Add a city…", #selector(addCity), tag: 0))
        menu.addItem(.separator())
        menu.addItem(action("Open at Login", #selector(toggleLogin), tag: 0, state: SMAppService.mainApp.status == .enabled))
        menu.addItem(action("Quit ZoneClock", #selector(NSApplication.terminate(_:)), tag: 0, key: "q"))
    }

    private func action(_ title: String, _ sel: Selector, tag: Int, state: Bool = false, enabled: Bool = true, key: String = "") -> NSMenuItem {
        let m = NSMenuItem(title: title, action: enabled ? sel : nil, keyEquivalent: key)
        m.target = sel == #selector(NSApplication.terminate(_:)) ? nil : self
        m.tag = tag
        m.state = state ? .on : .off
        return m
    }

    private func changed() {
        Store.save(cities)
        refresh()
    }

    @objc private func toggleBar(_ sender: NSMenuItem) {
        cities[sender.tag].inBar.toggle()
        changed()
    }

    @objc private func moveUp(_ sender: NSMenuItem) {
        let i = sender.tag
        guard i > 0 else { return }
        cities.swapAt(i, i - 1)
        changed()
    }

    @objc private func remove(_ sender: NSMenuItem) {
        cities.remove(at: sender.tag)
        changed()
    }

    @objc private func rename(_ sender: NSMenuItem) {
        let i = sender.tag
        let alert = NSAlert()
        alert.messageText = "Rename \(cities[i].name)"
        alert.informativeText = "With more than one city in the menu bar, the name is shortened to its initials (San Francisco → SF). One word stays as it is, so you can type \"SF\" or \"Home\"."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = cities[i].name
        alert.accessoryView = field
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = field.stringValue.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty { cities[i].name = name; changed() }
    }

    @objc private func addCity() {
        let alert = NSAlert()
        alert.messageText = "Add a city"
        alert.informativeText = "Start typing a city. If yours isn't listed, pick a bigger city in the same time zone and rename it."
        let box = NSComboBox(frame: NSRect(x: 0, y: 0, width: 260, height: 26))
        box.addItems(withObjectValues: knownCities.map { $0.name })
        box.completes = true
        box.numberOfVisibleItems = 12
        alert.accessoryView = box
        alert.addButton(withTitle: "Add")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = box
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let typed = box.stringValue.trimmingCharacters(in: .whitespaces)
        guard let match = knownCities.first(where: { $0.name.caseInsensitiveCompare(typed) == .orderedSame }) else {
            let a = NSAlert()
            a.messageText = "Couldn't find \"\(typed)\""
            a.informativeText = "Pick a city from the list."
            a.runModal()
            return
        }
        cities.append(City(name: match.name, zone: match.zone, inBar: cities.filter { $0.inBar }.count < 2))
        changed()
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            let a = NSAlert()
            a.messageText = "Couldn't change Open at Login"
            a.informativeText = "Move ZoneClock into your Applications folder and try again."
            a.runModal()
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
