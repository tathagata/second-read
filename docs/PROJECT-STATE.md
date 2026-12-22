# Project state

Updated: 2026-12-22

## GitHub release

- The [public GitHub repository](https://github.com/tathagata/second-read) has Actions enabled. CI uses a supported macOS image, discovers an installed iPhone simulator, and pins workflow actions to commits.
- Shared Xcode settings omit the developer team. Select your own team in Xcode for a device build.
- The scanner checks tracked and unignored source without printing candidate values. Both provider sessions reject redirects, and OpenAI errors show the HTTP status without displaying response bodies.
- GitHub private vulnerability reporting is enabled. Use the [private reporting form](https://github.com/tathagata/second-read/security/advisories/new). Public reuse requires a license decision from the project owner.

## Verified locally

- Signed build 17 installed in place, launched, and remained running on the iPhone 13 Pro Max. The simulator verified article metadata, first and repeat visits, exact Claude excerpt persistence, and exclusion of a navigation-only page. No live Claude request was made.

- Signed build 16 installed in place and launched on the iPhone 13 Pro Max. Simulator tests verified capture and restoration of a synthetic highlight location and rejected a changed location. The native menu, note dictation, and Review flow still need a physical-device gesture check.

- Signed build 15 installed in place and launched on the iPhone 13 Pro Max. The native Ask selection menu still needs a manual gesture check.

- Signed build 14 installed in place and launched on the iPhone 13 Pro Max. A synthetic WebKit selection and a stubbed Claude request verified excerpt capture and request contents. No live Claude request was made.

- Signed build 13 installed in place and launched on the iPhone 13 Pro Max. Ask now keeps a page highlight and sends the typed question with a single provider button. A live Claude request was not used to verify deployment.

- Signed build 12 installed in place and launched on the iPhone 13 Pro Max with the Settings key-save fix. The Keychain round-trip test requires a signed host and skips on the unsigned simulator.

- Signed build 11 installed in place and launched on the iPhone 13 Pro Max. It includes Highlight, Notes, and Ask. The reading gestures and dictation still need a physical-device check.

- Signed build 10 removed the pre-reading check and installed in place on the iPhone 13 Pro Max. The phone was locked during the launch attempt. The updated reading flow remains to be verified on device.

- Build 9 installed in place and launched on the iPhone 13 Pro Max. The app process remained present several minutes later. Device XCTest stalled during signing and was stopped before running tests.

- Xcode 15.2 / iOS 17.2 SDK detected.
- Unsigned iOS Simulator build succeeds.
- Twenty-two XCTest cases pass on the iPhone 15 / iOS 17.2 simulator, with the signed Keychain test skipped. They cover the in-page selection actions, post-reading recall and draft resumption, sanitized article references, review history and scheduling, native Reader presentation configuration, Radar navigation, a synthetic sign-in window and callback, Clean Reading, reading-check export, provider consent, and both AI providers with local stubs.
- The app installs and launches with bundle ID `com.secondread.dogfood`.
- The signed Clean Reading builds 2 and 3 installed as in-place updates on a physical iPhone 13 Pro Max.
- Signed build 5 installed as an in-place update on the connected iPhone 13 Pro Max. iOS blocked the remote launch until the refreshed developer profile is explicitly trusted on the phone.
- Signed build 6 installed in place and launched successfully on the connected iPhone 13 Pro Max.
- Signed build 7 installed in place on the connected iPhone 13 Pro Max. The phone was locked during the remote launch attempt.
- Signed build 8 installed in place on the connected iPhone 13 Pro Max. The phone was locked during the remote launch attempt.
- The four-tile Radar home was launched and visually checked on an iPhone 15 simulator.
- A captured simulator launch shows Barron's rendering inside the Read screen with native address, navigation, Learn, and tab controls.
- On a live Barron's page, the Clean Reading rules hid the “Advertisement - Scroll to Continue” label and reduced all detected ad wrappers to zero visible height.
- A live Barron's article placed the in-line ad inside a separate wrapper with a 250-pixel minimum height. Build 4 collapses that outer wrapper as well.
- The mock provider, TRACE model, export encoder, and derived learning-card behavior have automated coverage.

## Implemented

- Today shows due recall work and a numbered publisher list. Settings is in its toolbar. Read, Review and Progress are the other tabs. Next records daily source completion while browsing.
- Focus mode hides the browser toolbar. Exit focus mode to open the recall check.
- Persistent default-data-store `WKWebView`, address entry, back/forward/reload, progress and errors.
- Build 7 opens publisher-requested windows in a sheet with the original WebKit data store and opener. The Read menu can open the current page in the default browser for sign-in troubleshooting.
- Build 8 adds a Reader button that presents Apple’s Safari view with automatic Reader mode when available. Done returns to the original WebKit page.
- Clean Reading in the compact Read toolbar. It uses WebKit rules to block known third-party ad requests, hide ad slots, and collapse Barron's inline ad wrappers. The mode is on by default, remembers the user's preference, and reloads the current page when toggled.
- Build 4 also collapses nested ad-only article wrappers and adds Copy and Share article link actions in Read.
- Articles open directly. After reading, tap the bookmark in Read to start closed-book recall and answer two follow-ups. Closing the check saves the draft. Tap the bookmark again on the same page to resume it. Readers can discard a draft, and TRACE opens from a completed check.
- Review shows scheduled checks alongside the searchable notebook. The first recall is due one calendar day after completion. Success advances through 3, 7, 14, 30 and 60 days. Forgetting resets the interval to one day. Review answers, dates and ratings live in the optional review history in the SwiftData check payload and export with it. Existing completed checks use their completion date.
- Build 6 adds Anthropic Messages for Reading Check and TRACE. Claude Haiku 4.5 is the default, with its own model preference, Keychain entry, and sharing consent.
- Select a passage in Read to use Highlight, Note, or Ask from the iOS selection menu. The menu also works in Focus mode. Removing the separate annotation toolbar leaves more room for the page. The authorized sample exercises the same controls.
- Highlight saves a page location in Review. Note opens a focused composer for text or keyboard dictation. Review groups these records by article in a searchable list and presents a timestamped article timeline alongside due recall. Article metadata includes publisher, author, publication date, canonical link, and section when supplied by the page. The Reading tools menu still opens older article-level notes.
- Ask is available in the built-in reader’s text-selection menu. It highlights the passage and opens a compact question sheet. With Anthropic consent enabled, Ask Claude sends the selected passage and typed question in one tap. The exact excerpt (up to 8,000 UTF-16 code units), anchor, question, request outcome, and completed answer are stored locally under the article. Older Ask records lack the original excerpt. OpenAI receives the typed question. Mock gives a deterministic prompt and Manual leaves the question for self-study.
- Autosaved TRACE draft, answer-gated feedback, follow-ups, manual mode, deterministic mock, and OpenAI Responses adapter.
- SwiftData learning cards and reflections, search/edit, seven-day metrics, transfer review, JSON export, and delete-all.
- Keychain credentials, explicit AI consent, model configuration, connection test, timeouts, output bound, and graceful errors. Settings gives Save and Remove separate rows and reads back the saved state. Replacing a key updates its Keychain entry in place.

## Not yet manually verified

- Selection gestures, highlight appearance, and note dictation on a physical iPhone.

- Safari Reader rendering on a signed-in publisher article on the physical iPhone.
- Yahoo Finance, WSJ, and FT sign-in/cookie persistence across physical-device restarts.
- Clean Reading behavior on the physical iPhone.
- Barron's login and cookie persistence across physical-device restarts.
- A live OpenAI request with the user's credential/model.
- A live Anthropic request with the user's credential/model.
- Full gesture-by-gesture UI automation; the desktop UI-driving service was unavailable, although simulator installation, launch, and screenshots succeeded through `simctl`.

## Known limitations / backlog

- Highlights save numeric page locations rather than excerpt text. Opening a saved item in Review restores its mark when the page structure still matches. Reloading clears the visible marks, and Safari Reader has its own controls. Saved reading is excluded from JSON export. Dictation saves a transcript and depends on keyboard availability.

- Query parameters and fragments are stripped from saved references. Different pages distinguished only by those components share a draft reference.
- Today uses a fixed catalog and remembers per-source daily completion. The reader captures descriptive metadata and meaningful article actions for Review. Timeline actions are typed and retain links to passage locations and learning cards for future spaced repetition. Scrolling, browser control taps, and Settings are excluded.
- No portfolio tracker or live market data is included. The safer next step is a learner-entered thesis watchlist (symbol, thesis, evidence, disconfirming signal) before considering holdings, prices, or performance.
- The separate Progress day-seven transfer exercise still has temporary answers.
- Misconceptions-corrected count is modeled but not automatically inferred from AI text.
- No custom app icon or polished onboarding.
- Only one in-progress TRACE draft is supported at a time.
- Browser authentication uses WebKit’s standard persistent store, separate from Safari. Identity providers can require an external browser, and access depends on the publisher’s subscription.
- Apple’s Reader availability depends on the loaded page. The Safari view has its own session and may require publisher sign-in.
- Clean Reading coverage depends on the site's ad markup. Barron's sticky subscription offer can still appear and has its own close button. Publisher sign-in and subscription prompts remain visible.
- Real API behavior still depends on account access, selected model availability, quota, and network conditions.
