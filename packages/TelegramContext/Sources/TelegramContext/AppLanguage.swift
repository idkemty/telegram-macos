import Foundation
import Localization
import SwiftSignalKit
import TelegramCore

public final class AppLanguage {
    private let folder: URL
    private let changed: () -> Void
    private let files = Queue(name: "AppLanguage", qos: .utility)
    private var showsColdStartStrings = false

    public init(in folder: URL, changed: @escaping () -> Void = {}) {
        self.folder = folder
        self.changed = changed
        #if DEBUG || SAMPLE_ACCOUNT
        if let sample = Self.sample {
            applyUILocalization(sample)
            return
        }
        #endif
        guard let strings = ColdStartStrings.load(from: folder) else { return }
        applyUILocalization(strings.localizationSettings)
        showsColdStartStrings = true
    }

    #if DEBUG || SAMPLE_ACCOUNT
    private static let sample: LocalizationSettings? = {
        guard let path = ProcessInfo.processInfo.environment["TG_SAMPLE_LANGUAGE"], let data = FileManager.default.contents(atPath: path),
              let strings = try? JSONDecoder().decode([String: String].self, from: data) else { return nil }
        let code = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        let localization = TelegramCore.Localization(version: 0, entries: strings.map { .string(key: $0.key, value: $0.value) })
        return LocalizationSettings(primaryComponent: LocalizationComponent(languageCode: code, localizedName: code, localization: localization, customPluralizationCode: nil), secondaryComponent: nil)
    }()
    #endif

    public func apply(_ prepared: PreparedUILocalization?) {
        #if DEBUG || SAMPLE_ACCOUNT
        if Self.sample != nil { return }
        #endif
        if let prepared {
            prepared.apply()
            changed()
        } else if showsColdStartStrings {
            applyUILocalization(ColdStartStrings.englishLocalizationSettings)
        }
        showsColdStartStrings = false
        files.async { [folder, settings = prepared?.settings] in
            ColdStartStrings.store(settings.flatMap(ColdStartStrings.init(settings:)), in: folder)
        }
    }

    public func follow(_ accountManager: AccountManager<TelegramAccountManagerTypes>, after launch: LaunchLocalization = LaunchLocalization(nil)) -> Disposable {
        let applied = AppliedLocalization(launch), key = SharedDataKeys.localizationSettings
        let stored = accountManager.sharedData(keys: [key]) |> map { view in view.entries[key].map { ($0, LocalizationEntryFingerprint($0)) } }
        return (stored |> deliverOnMainQueue).start(next: { [weak self] value in
            guard let self else { return }
            let settings = value.flatMap { applied.update($0, fingerprint: $1) }
            if settings != nil || showsColdStartStrings { apply(settings.map(PreparedUILocalization.init)) }
        })
    }
}
