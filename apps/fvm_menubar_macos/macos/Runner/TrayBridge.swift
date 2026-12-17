import Cocoa
import FlutterMacOS
import ServiceManagement

/// Owns the menu bar item and its menu. Dart describes the menu over the
/// `fvm_menubar/tray` channel; the rows are drawn natively as custom
/// `NSMenuItem` views (title + subtitle + badge), like the Claude menu.
final class TrayBridge: NSObject, NSMenuDelegate {
  static let shared = TrayBridge()

  private var channel: FlutterMethodChannel?
  private var statusItem: NSStatusItem?
  private let menu = NSMenu()
  private var isOpen = false
  private var pendingEntries: [[String: Any]]?

  func attach(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "fvm_menubar/tray", binaryMessenger: messenger)
    self.channel = channel
    menu.delegate = self
    menu.autoenablesItems = false
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    LaunchAtLogin.attach(messenger: messenger)
  }

  // MARK: Channel

  private func handle(_ call: FlutterMethodCall, result: FlutterResult) {
    switch call.method {
    case "setIcon":
      if let data = call.arguments as? FlutterStandardTypedData,
        let image = NSImage(data: data.data)
      {
        image.size = NSSize(width: 18, height: 18)
        item().button?.image = image
        item().button?.title = ""
      }
      result(nil)
    case "setTitle":
      item().button?.title = call.arguments as? String ?? ""
      result(nil)
    case "setTooltip":
      item().button?.toolTip = call.arguments as? String
      result(nil)
    case "setMenu":
      let entries = call.arguments as? [[String: Any]] ?? []
      // Replacing the items of an open menu makes the rows jump, so wait.
      if isOpen {
        pendingEntries = entries
      } else {
        rebuild(entries)
      }
      result(nil)
    case "dispose":
      if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
      statusItem = nil
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func item() -> NSStatusItem {
    if let statusItem { return statusItem }
    let created = NSStatusBar.system.statusItem(
      withLength: NSStatusItem.variableLength)
    created.menu = menu
    statusItem = created
    return created
  }

  private func select(_ id: Int) {
    channel?.invokeMethod("select", arguments: id)
  }

  // MARK: NSMenuDelegate

  func menuWillOpen(_ menu: NSMenu) {
    isOpen = true
    channel?.invokeMethod("willOpen", arguments: nil)
  }

  func menuDidClose(_ menu: NSMenu) {
    isOpen = false
    if let entries = pendingEntries {
      pendingEntries = nil
      rebuild(entries)
    }
  }

  // MARK: Building

  private func rebuild(_ entries: [[String: Any]]) {
    menu.removeAllItems()
    build(entries, into: menu)
  }

  private func build(_ entries: [[String: Any]], into menu: NSMenu) {
    for entry in entries {
      let type = entry["type"] as? String ?? "item"
      let title = entry["title"] as? String ?? ""
      let subtitle = entry["subtitle"] as? String
      let badge = entry["badge"] as? String
      let enabled = entry["enabled"] as? Bool ?? true
      let accent = entry["accent"] as? Bool ?? false
      let checked = entry["checked"] as? Bool
      let id = entry["id"] as? Int

      if type == "separator" {
        menu.addItem(.separator())
        continue
      }

      let menuItem = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      menuItem.isEnabled = enabled
      if type == "submenu" {
        let sub = NSMenu(title: title)
        sub.autoenablesItems = false
        build(entry["entries"] as? [[String: Any]] ?? [], into: sub)
        menuItem.submenu = sub
      }

      let kind: MenuRowView.Kind =
        switch type {
        case "header": .header
        case "section": .section
        default: .item
        }
      let row = MenuRowView(
        kind: kind, title: title, subtitle: subtitle, badge: badge,
        checked: checked, enabled: enabled, hasSubmenu: type == "submenu",
        accent: accent)
      if type == "item", let id {
        row.onClick = { [weak self] in self?.select(id) }
      }
      menuItem.view = row
      menu.addItem(menuItem)
    }
  }
}

/// One two-line (or one-line) menu row: title, subtitle, optional pill badge.
final class MenuRowView: NSView {
  enum Kind { case header, section, item }

  var onClick: (() -> Void)?

  private let kind: Kind
  private let title: String
  private let subtitle: String?
  private let badge: String?
  private let checked: Bool?
  private let enabled: Bool
  private let hasSubmenu: Bool
  private let accent: Bool
  private var hovered = false

  private static let width: CGFloat = 290
  private static let padding: CGFloat = 14
  private static let checkColumn: CGFloat = 20

  init(
    kind: Kind, title: String, subtitle: String?, badge: String?,
    checked: Bool?, enabled: Bool, hasSubmenu: Bool, accent: Bool = false
  ) {
    self.kind = kind
    self.title = title
    self.subtitle = subtitle
    self.badge = badge
    self.checked = checked
    self.enabled = enabled
    self.hasSubmenu = hasSubmenu
    self.accent = accent
    let height: CGFloat
    switch kind {
    case .header: height = subtitle == nil ? 32 : 50
    case .section: height = 30
    case .item: height = subtitle == nil ? 28 : 46
    }
    super.init(frame: NSRect(x: 0, y: 0, width: MenuRowView.width, height: height))
    autoresizingMask = [.width]
    addTrackingArea(
      NSTrackingArea(
        rect: .zero,
        options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
        owner: self, userInfo: nil))
    setAccessibilityElement(true)
    setAccessibilityLabel(subtitle == nil ? title : "\(title), \(subtitle!)")
    if kind == .item { setAccessibilityRole(.menuItem) }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  override var isFlipped: Bool { true }

  private var selectable: Bool { kind == .item && enabled }

  private var highlighted: Bool {
    selectable && (hovered || (enclosingMenuItem?.isHighlighted ?? false))
  }

  override func mouseEntered(with event: NSEvent) {
    hovered = true
    needsDisplay = true
  }

  override func mouseExited(with event: NSEvent) {
    hovered = false
    needsDisplay = true
  }

  override func mouseUp(with event: NSEvent) {
    guard selectable, !hasSubmenu, let onClick else { return }
    // Closing the root menu also closes any open submenus.
    var root = enclosingMenuItem?.menu
    while let parent = root?.supermenu { root = parent }
    root?.cancelTracking()
    DispatchQueue.main.async(execute: onClick)
  }

  override func draw(_ dirtyRect: NSRect) {
    let highlighted = self.highlighted
    if highlighted {
      NSColor.selectedContentBackgroundColor.setFill()
      NSBezierPath(
        roundedRect: bounds.insetBy(dx: 5, dy: 1), xRadius: 5, yRadius: 5
      ).fill()
    }

    let primary: NSColor =
      highlighted
      ? .selectedMenuItemTextColor
      : (enabled || kind != .item ? .labelColor : .tertiaryLabelColor)
    let secondary: NSColor =
      highlighted
      ? NSColor.selectedMenuItemTextColor.withAlphaComponent(0.8)
      : (enabled || kind != .item ? .secondaryLabelColor : .tertiaryLabelColor)

    let left =
      MenuRowView.padding + (checked == nil ? 0 : MenuRowView.checkColumn)
    var right = bounds.width - MenuRowView.padding

    // Right side: chevron or badge pill.
    if hasSubmenu {
      draw("›", at: NSRect(x: right - 8, y: 0, width: 8, height: bounds.height),
        font: .systemFont(ofSize: 15), color: secondary, centered: true)
      right -= 18
    } else if let badge {
      let font = NSFont.systemFont(ofSize: 11, weight: accent ? .semibold : .regular)
      let size = (badge as NSString).size(withAttributes: [.font: font])
      let pill = NSRect(
        x: right - size.width - 14,
        y: (bounds.height - 20) / 2,
        width: size.width + 14, height: 20)
      let pillFill: NSColor =
        accent
        ? NSColor.systemGreen.withAlphaComponent(0.22)
        : (highlighted
          ? NSColor.white.withAlphaComponent(0.25)
          : NSColor.labelColor.withAlphaComponent(0.1))
      pillFill.setFill()
      NSBezierPath(roundedRect: pill, xRadius: 10, yRadius: 10).fill()
      draw(
        badge, at: pill, font: font,
        color: accent ? NSColor.systemGreen : secondary, centered: true)
      right = pill.minX - 8
    }

    if checked == true {
      draw("✓", at: NSRect(x: MenuRowView.padding, y: 0, width: 16, height: bounds.height),
        font: .systemFont(ofSize: 13, weight: .semibold), color: primary,
        centered: false, vcenter: true)
    }

    let textWidth = max(0, right - left)
    switch kind {
    case .section:
      draw(
        title.uppercased(),
        at: NSRect(x: left, y: 10, width: textWidth, height: 16),
        font: .systemFont(ofSize: 11, weight: .semibold), color: secondary)
    case .header:
      draw(
        title,
        at: NSRect(x: left, y: subtitle == nil ? 7 : 8, width: textWidth, height: 18),
        font: .systemFont(ofSize: 14, weight: .semibold), color: primary)
      if let subtitle {
        draw(subtitle, at: NSRect(x: left, y: 27, width: textWidth, height: 16),
          font: .systemFont(ofSize: 12), color: secondary)
      }
    case .item:
      if let subtitle {
        draw(title, at: NSRect(x: left, y: 6, width: textWidth, height: 18),
          font: .systemFont(ofSize: 13.5, weight: .medium), color: primary)
        draw(subtitle, at: NSRect(x: left, y: 24, width: textWidth, height: 16),
          font: .systemFont(ofSize: 12), color: secondary)
      } else {
        draw(title, at: NSRect(x: left, y: 0, width: textWidth, height: bounds.height),
          font: .systemFont(ofSize: 13.5), color: primary, vcenter: true)
      }
    }
  }

  private func draw(
    _ text: String, at rect: NSRect, font: NSFont, color: NSColor,
    centered: Bool = false, vcenter: Bool = false
  ) {
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingTail
    style.alignment = centered ? .center : .left
    let attributes: [NSAttributedString.Key: Any] = [
      .font: font, .foregroundColor: color, .paragraphStyle: style,
    ]
    var target = rect
    if vcenter || centered {
      let height = (text as NSString).size(withAttributes: attributes).height
      target.origin.y = rect.minY + (rect.height - height) / 2
      target.size.height = height
    }
    (text as NSString).draw(in: target, withAttributes: attributes)
  }
}

/// "Launch at login" through `SMAppService` (macOS 13 and later); the channel
/// is `fvm_menubar/startup`.
enum LaunchAtLogin {
  private static var channel: FlutterMethodChannel?

  static func attach(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "fvm_menubar/startup", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { call, result in
      guard #available(macOS 13.0, *) else {
        result(call.method == "isSupported" || call.method == "isEnabled" ? false : nil)
        return
      }
      let service = SMAppService.mainApp
      switch call.method {
      case "isSupported":
        result(true)
      case "isEnabled":
        result(service.status == .enabled)
      case "setEnabled":
        do {
          if call.arguments as? Bool ?? false {
            if service.status != .enabled { try service.register() }
          } else if service.status != .notRegistered {
            try service.unregister()
          }
          result(nil)
        } catch {
          result(
            FlutterError(
              code: "startup", message: error.localizedDescription, details: nil))
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
