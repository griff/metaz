//
//  PluginSettingsView.swift
//  MetaZKit
//

import AppKit

/// The settings pane of a plug-in that credits others. Has a tab for the settings,
/// which is shown first, and one for the credits. Without settings it only has the credits.
@objc(MZPluginSettingsView) public class PluginSettingsView : NSView {

    @objc public init(settings: [NSView], credits: [NSView]) {
        super.init(frame: .zero)
        let tabs = NSTabView()
        var content = NSSize.zero
        for (label, views) in [("Settings", settings), ("Credits", credits)] where !views.isEmpty {
            let item = NSTabViewItem()
            item.label = label
            let view = PluginSettingsView.page(views)
            item.view = view
            tabs.addTabViewItem(item)
            content.width = max(content.width, view.fittingSize.width)
            content.height = max(content.height, view.fittingSize.height)
        }
        // The tab view doesn't make room for its pages by itself
        tabs.frame = NSRect(x: 0, y: 0, width: 400, height: 400)
        let border = NSSize(width: 400 - tabs.contentRect.width, height: 400 - tabs.contentRect.height)

        tabs.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tabs)
        NSLayoutConstraint.activate([
            tabs.topAnchor.constraint(equalTo: topAnchor),
            tabs.leadingAnchor.constraint(equalTo: leadingAnchor),
            tabs.trailingAnchor.constraint(equalTo: trailingAnchor),
            tabs.bottomAnchor.constraint(equalTo: bottomAnchor),
            tabs.widthAnchor.constraint(greaterThanOrEqualToConstant: content.width + border.width),
            tabs.heightAnchor.constraint(greaterThanOrEqualToConstant: content.height + border.height)
        ])
    }

    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func page(_ views: [NSView]) -> NSView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        let view = NSView()
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -8)
        ])
        for case let field as NSTextField in views where field.isEditable {
            field.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return view
    }

    // MARK: - Contents of the tabs

    /// A field for a setting, which is saved while typing so closing the window
    /// can't lose it. Clearing the field removes the setting.
    public static func field(label: String, userDefault: String, placeholder: String) -> [NSView] {
        let field = NSTextField(string: "")
        field.setAccessibilityLabel(label)
        field.bind(.value,
                   to: NSUserDefaultsController.shared,
                   withKeyPath: "values.\(userDefault)",
                   options: [.continuouslyUpdatesValue: true,
                             .nullPlaceholder: placeholder])
        return [NSTextField(labelWithString: "\(label):"), field]
    }

    /// Small text that explains the settings
    public static func help(_ string: String) -> NSView {
        let help = text(string)
        help.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        help.textColor = .secondaryLabelColor
        return help
    }

    @objc public static func text(_ string: String) -> NSTextField {
        let text = NSTextField(wrappingLabelWithString: string)
        text.preferredMaxLayoutWidth = 320
        return text
    }

    /// A button that opens a web page
    @objc public static func link(_ title: String, url: String) -> NSButton {
        return LinkButton(title: title, url: url)
    }
}

private class LinkButton : NSButton {
    private let url : URL?

    init(title: String, url: String) {
        self.url = URL(string: url)
        super.init(frame: .zero)
        self.title = title
        bezelStyle = .rounded
        target = self
        action = #selector(open)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func open(_ sender: Any?) {
        if let url = url {
            NSWorkspace.shared.open(url)
        }
    }
}
