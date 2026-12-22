import WebKit

@MainActor
enum ReadingFilter {
    private enum FilterError: Error { case unavailable }

    static func ruleList() async throws -> WKContentRuleList {
        guard let store = WKContentRuleListStore.default(),
              let list = try await store.compileContentRuleList(
                  forIdentifier: "SecondRead.CleanReading",
                  encodedContentRuleList: encodedRules()
              ) else {
            throw FilterError.unavailable
        }
        return list
    }

    private static func encodedRules() throws -> String {
        let adDomains = [
            "doubleclick.net", "googlesyndication.com", "amazon-adsystem.com",
            "adnxs.com", "pubmatic.com", "rubiconproject.com", "openx.net",
            "criteo.com", "criteo.net"
        ]
        // Block specific ad subresources while leaving first-party loads and navigation available.
        var rules: [[String: Any]] = adDomains.map { domain in
            let escaped = NSRegularExpression.escapedPattern(for: domain)
            return [
                "trigger": [
                    "url-filter": #"^https?://([a-z0-9-]+\.)*\#(escaped)[/:]"#,
                    "load-type": ["third-party"],
                    "resource-type": ["script", "image", "raw", "media"]
                ],
                "action": ["type": "block"]
            ]
        }

        // Each selector identifies an ad slot. Access prompts and generic overlays stay visible.
        let adSlots = [
            "div[data-ad-slot]", "aside[data-ad-slot]", "ins.adsbygoogle",
            "div[id^='div-gpt-ad']", "iframe[id^='google_ads_iframe_']",
            "div.ad-slot", "aside.ad-slot", "div.ad-container",
            "div[aria-label='advertisement' i]", "aside[aria-label='advertisement' i]",
            "div[data-testid='ad-slot']"
        ]
        rules.append([
            "trigger": ["url-filter": "^https?://"],
            "action": ["type": "css-display-none", "selector": adSlots.joined(separator: ", ")]
        ])

        // Include publisher ad containers and article slots that hold only an ad.
        let barronsInlineAds = [
            ".barrons-body-ad-placement", ".uds-ad-container",
            ".adWrapperNonSubMid", ".adWrapperNativeFlow",
            ".AdWrapper-sc-9rx3gf-0",
            "div[class*='standard__AdWrapper-']", "div[class*='RenderBlock__AdWrapper-']",
            "div[class*='RenderBlock__AdNativeWrapper-']", "div[class*='BarronsTheme--adWrapper']",
            "div[class^='BarronsTheme--ad--']"
        ]
        let ad = ":is(\(barronsInlineAds.joined(separator: ", ")))"
        let slot = ":is(div, section, aside):not([role], [aria-label], [aria-labelledby])"
        let adOnlySlots = [
            "article \(slot):has(> :only-child\(ad))",
            "article \(slot):has(> \(slot):only-child > :only-child\(ad))"
        ]
        rules.append([
            "trigger": ["url-filter": #"^https?://(www\.)?barrons\.com/"#],
            "action": ["type": "css-display-none", "selector": (barronsInlineAds + adOnlySlots).joined(separator: ", ")]
        ])
        return String(decoding: try JSONSerialization.data(withJSONObject: rules), as: UTF8.self)
    }
}
