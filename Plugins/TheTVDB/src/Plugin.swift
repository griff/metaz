//
//  Plugin.swift
//  TheTVDB
//
//  Created by Brian Olsen on 19/02/2020.
//

import Foundation
import MetaZKit


@objc(TheTVDBPlugin) public class Plugin : MZSearchProviderPlugin {
    public static let TVDBSeriesIdTagIdent = "tvdbSeriesId"
    public static let TVDBSeriesSlugTagIdent = "tvdbSeriesSlug"
    public static let TVDBSeasonIdTagIdent  = "tvdbSeasonId"
    public static let TVDBEpisodeIdTagIdent = "tvdbEpisodeId"

    // Built on first use. The base class initializer calls initWithBundle: on
    // the same object, so creating the menu in the initializers ran twice and
    // leaked the first menu.
    private lazy var menu : NSMenu = {
        let m = NSMenu(title: "TheTVDB")
        var item = m.addItem(withTitle: "View episode in Browser",
                                 action: #selector(Plugin.view),
                                 keyEquivalent: "")
        item.target = self
        item = m.addItem(withTitle: "View season in Browser",
                             action: #selector(Plugin.viewSeason(_:)),
                             keyEquivalent: "")
        item.target = self
        item = m.addItem(withTitle: "View series in Browser",
                             action: #selector(Plugin.viewSeries(_:)),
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
        MZTag.register(MZStringTag(identifier: Plugin.TVDBSeriesSlugTagIdent))
        MZTag.register(MZIntegerTag(identifier: Plugin.TVDBSeriesIdTagIdent))
        //MZTag.register(MZIntegerTag(identifier: Plugin.TVDBSeasonIdTagIdent))
        MZTag.register(MZIntegerTag(identifier: Plugin.TVDBEpisodeIdTagIdent))
        let item = NSMenuItem(title: "TheTVDB Settings…", action: #selector(configureCredentials(_:)), keyEquivalent: "")
        item.target = self
        NSApp.mainMenu?.items.first?.submenu?.addItem(item)
        // Discard the obsolete v3 token; v4 tokens are kept only in memory.
        UserDefaults.standard.removeObject(forKey: "TheTVDB3")
        UserDefaults.standard.removeObject(forKey: "TheTVDB4")
        super.didLoad()

    }
    
    @objc func configureCredentials(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "TheTVDB v4 Settings"
        alert.informativeText = Token.projectAPIKey() == nil
            ? "This build has no TheTVDB project key. The app publisher must configure it; individual users do not need to request an API key."
            : "MetaZ includes a project API key. Enter your personal subscriber PIN only if this project's access model requires one. The PIN is stored in macOS Keychain."
        alert.addButton(withTitle: "Save PIN"); alert.addButton(withTitle: "Cancel")
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 50))
        let pin = NSSecureTextField(frame: NSRect(x: 0, y: 15, width: 360, height: 24))
        pin.placeholderString = "Subscriber PIN (only if required)"; pin.stringValue = Token.subscriberPIN() ?? ""
        view.addSubview(pin); alert.accessoryView = view
        if alert.runModal() == .alertFirstButtonReturn {
            do { try Token.savePIN(pin.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)) }
            catch { NSAlert(error: error).runModal() }
        }
    }

    override public func isBuiltIn() -> Bool {
        return true
    }
    
    override public func supportedSearchTags() -> [MZTag] {
        return [
            MZTag.lookup(withIdentifier: MZVideoTypeTagIdent)!,
            MZTag.lookup(withIdentifier: MZVideoTypeTagIdent)!,
            MZTag.lookup(withIdentifier: MZTVShowTagIdent)!,
            MZTag.lookup(withIdentifier: MZTVSeasonTagIdent)!,
            MZTag.lookup(withIdentifier: MZTVEpisodeTagIdent)!
        ]
    }
    
    override public func menu(for result: MZSearchResult!) -> NSMenu! {
        for item in menu.items {
            item.representedObject = result
        }
        return menu;
    }

    @objc public func view(_ sender: NSMenuItem!) {
        guard let result : MZSearchResult = sender.representedObject as? MZSearchResult
            else { return }
        guard let slug = (result.value(forKey: Plugin.TVDBSeriesSlugTagIdent) as? String)?
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            else { return }
        guard let episodeId = (result.value(forKey: Plugin.TVDBEpisodeIdTagIdent) as? NSNumber)?.intValue
            else { return }
        
        let str = String(format:"https://thetvdb.com/series/%@/episodes/%d",
                        slug,
                        episodeId)
        guard let url = URL(string: str) else { return }
        NSWorkspace.shared.open(url)
    }

    @objc public func viewSeason(_ sender: NSMenuItem!) {
        guard let result : MZSearchResult = sender.representedObject as? MZSearchResult
            else { return }
        guard let slug = (result.value(forKey: Plugin.TVDBSeriesSlugTagIdent) as? String)?
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            else { return }
        guard let season = (result.value(forKey: MZTVSeasonTagIdent) as? NSNumber)?.intValue
            else { return }
        let str = String(format:"https://thetvdb.com/series/%@/seasons/official/%d",
                         slug,
                         season)
        guard let url = URL(string: str) else { return }
        NSWorkspace.shared.open(url)
    }

    @objc public func viewSeries(_ sender: NSMenuItem!) {
        guard let result : MZSearchResult = sender.representedObject as? MZSearchResult
            else { return }
        guard let slug = (result.value(forKey: Plugin.TVDBSeriesSlugTagIdent) as? String)?
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            else { return }
        let str = String(format:"https://thetvdb.com/series/%@",
                         slug)
        guard let url = URL(string: str) else { return }
        NSWorkspace.shared.open(url)
    }
    
    override public func search(withData data: [String : Any]!,
                                delegate: MZSearchProviderDelegate!,
                                queue: OperationQueue!) -> Bool
    {
        self.cancelSearch()
        
        guard let videoType = data[MZVideoTypeTagIdent] as? NSNumber
            else { return false }
        if videoType.intValue != MZTVShowVideoType.rawValue {
            return false
        }
        guard let show = data[MZTVShowTagIdent] as? String else { return false }
        guard let season = data[MZTVSeasonTagIdent] as? Int? else { return false }
        guard let episode = data[MZTVEpisodeTagIdent] as? Int? else { return false }
        
        let actual = DefaultSearchDelegate(owner: self, delegate: delegate)
        let search = Search(show: show, delegate: actual, season: season, episode: episode)
        actual.search = search
        self.startSearch(search)
        search.search()
        //MZLoggerDebug("Sent request to TheTVDB");
        
        return true
    }
}
