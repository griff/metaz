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
            setPreferencesView(PluginSettingsView(
                settings: PluginSettingsView.field(label: "API key", userDefault: Search.apiKeyDefault, placeholder: "Default key")
                    + [PluginSettingsView.help("The free key only finds one event per search. Enter your own premium key "
                        + "to find more. Leave this empty to use the default key."),
                       PluginSettingsView.link("Get a Premium Key…", url: "https://www.thesportsdb.com/pricing")],
                credits: [PluginSettingsView.text("Sports metadata and artwork provided by TheSportsDB."),
                          PluginSettingsView.link("Visit TheSportsDB.com", url: "https://www.thesportsdb.com/")]))
        }
        return preferencesView()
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
