//
//  Plugin.swift
//  TheSportsDB
//

import Foundation
import MetaZKit


@objc(TheSportsDBPlugin) public class Plugin : MZSearchProviderPlugin {
    public static let EventIdTagIdent = "sportsdbEventId"

    // Built on first use. The base class initializer calls initWithBundle: on
    // the same object, so creating the menu in the initializers would run twice.
    private lazy var menu : NSMenu = {
        let m = NSMenu(title: "TheSportsDB")
        let item = m.addItem(withTitle: "View event in Browser",
                             action: #selector(Plugin.view),
                             keyEquivalent: "")
        item.target = self
        return m
    }()

    @objc public override init(bundle: Bundle) {
        super.init(bundle: bundle)
    }

    @objc public override init() {
        super.init()
    }

    override public func didLoad() {
        MZTag.register(MZIntegerTag(identifier: Plugin.EventIdTagIdent))
        super.didLoad()
    }

    override public func isBuiltIn() -> Bool {
        return true
    }

    // MARK: - Settings

    override public func loadPreferencesView() -> NSView! {
        if preferencesView() == nil {
            setPreferencesView(makeSettingsView())
        }
        return preferencesView()
    }

    private func makeSettingsView() -> NSView {
        let label = NSTextField(labelWithString: "API key:")

        let field = NSTextField(string: "")
        field.setAccessibilityLabel("API key")
        // Saves while typing, so closing the window can't lose the key.
        // Clearing the field removes the default.
        field.bind(.value,
                   to: NSUserDefaultsController.shared,
                   withKeyPath: "values.\(Search.apiKeyDefault)",
                   options: [.continuouslyUpdatesValue: true,
                             .nullPlaceholder: "Default key"])

        let help = NSTextField(wrappingLabelWithString:
            "The free key only finds one event per search. Enter your own premium key "
            + "to find more. Leave this empty to use the default key.")
        help.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        help.textColor = .secondaryLabelColor
        help.preferredMaxLayoutWidth = 340

        let button = NSButton(title: "Get a Premium Key…",
                              target: self,
                              action: #selector(Plugin.openPricing))

        let stack = NSStackView(views: [label, field, help, button])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        // Keeps the settings at the top when MetaZ stretches the view
        let view = NSView()
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -12),
            field.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        return view
    }

    @objc public func openPricing(_ sender: Any?) {
        guard let url = URL(string: "https://www.thesportsdb.com/pricing") else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Searching

    override public func supportedSearchTags() -> [MZTag] {
        return [
            MZTag.lookup(withIdentifier: MZVideoTypeTagIdent)!,
            MZTag.lookup(withIdentifier: MZTitleTagIdent)!,
            MZTag.lookup(withIdentifier: MZDateTagIdent)!
        ]
    }

    override public func menu(for result: MZSearchResult!) -> NSMenu! {
        for item in menu.items {
            item.representedObject = result
        }
        return menu
    }

    @objc public func view(_ sender: NSMenuItem!) {
        guard let result : MZSearchResult = sender.representedObject as? MZSearchResult
            else { return }
        guard let id = (result.value(forKey: Plugin.EventIdTagIdent) as? NSNumber)?.int64Value
            else { return }
        guard let url = URL(string: "https://www.thesportsdb.com/event/\(id)") else { return }
        NSWorkspace.shared.open(url)
    }

    override public func search(withData data: [String : Any]!,
                                delegate: MZSearchProviderDelegate!,
                                queue: OperationQueue!) -> Bool
    {
        self.cancelSearch()

        // The API matches parts of names, so nearly every movie title finds
        // some unrelated event. Only TV shows and movies pass a video type.
        if let videoType = data[MZVideoTypeTagIdent] as? NSNumber,
            videoType.intValue == MZMovieVideoType.rawValue
        {
            return false
        }
        guard let title = data[MZTitleTagIdent] as? String, !title.normalize().isEmpty
            else { return false }

        let actual = DefaultSearchDelegate(owner: self, delegate: delegate)
        let search = Search(title: title, delegate: actual, date: data[MZDateTagIdent] as? Date)
        actual.search = search
        self.startSearch(search)
        search.search()

        return true
    }
}
