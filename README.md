# Second Read v0.1

Second Read is a native SwiftUI iPhone app for a seven-day experiment in AI-assisted critical reading of financial journalism. Its Today tab opens Barron’s, Financial Times, Yahoo Finance, and The Wall Street Journal, then helps you turn one worthwhile story into an optional post-reading check. The app also includes a persistent `WKWebView`, editable SwiftData learning cards, daily reflections, local JSON export, and opt-in mentoring through OpenAI or Anthropic.

AI mentoring uses text typed in the learning workspace after the learner enables provider sharing. In Read, Ask Claude can also send the passage the learner explicitly selected.

## Requirements

- Xcode 15.2 or newer
- iOS 17.0 or newer
- An Apple Account added to Xcode for physical-device signing
- Optional OpenAI or Anthropic API key for online mentoring

## Build and test

```sh
./scripts/build.sh
./scripts/test.sh
```

Direct build command:

```sh
xcodebuild -project SecondRead.xcodeproj -scheme SecondRead \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .build/DerivedData CODE_SIGNING_ALLOWED=NO build
```

Open [SecondRead.xcodeproj](SecondRead.xcodeproj) for simulator or device runs.

## Physical iPhone installation

1. In Xcode, open **Xcode → Settings → Accounts** and add the Apple Account you want to use for free device provisioning.
2. Connect the iPhone to the Mac, unlock it, and tap **Trust** if prompted. Selecting the phone in Xcode initiates pairing and makes Developer Mode available.
3. On the iPhone, open **Settings → Privacy & Security → Developer Mode**, turn it on, approve the restart, then confirm **Enable** and enter the device passcode after restart.
4. Open `SecondRead.xcodeproj` in Xcode. Select the blue **SecondRead** project, then the **SecondRead** target.
5. Open **Signing & Capabilities**, leave **Automatically manage signing** enabled, and select your **Personal Team** from the Team menu. If Xcode reports a bundle-ID conflict, change `com.secondread.dogfood` to a unique reverse-domain value.
6. Select the connected iPhone from the run-destination menu and press **Run** (`⌘R`).
7. If iOS separately reports an untrusted developer, follow its prompt under **Settings → General → VPN & Device Management**, then launch Second Read again.

Apple's free Personal Team provisioning profile is valid for seven days, which matches this experiment; rebuild and reinstall from Xcode after expiration.

## Today

Tap any publisher on Today to open the site in **Read**. The reader’s **Next** button marks the current source scanned and advances through the list in reading order. Checkmarks show which sources you’ve scanned today. When all four are complete, tap **Scan again** to clear the checkmarks. The app also resets them when it opens on a new day.

The catalog opens publisher webpages directly and retains their normal sign-in sessions. The reader records descriptive article metadata for Review and saves excerpts only when the learner taps Ask Claude.

## Safari Reader

Open an article in **Read**, then tap **Reader** in the bottom toolbar. Apple’s in-app Safari view starts in Reader when the page supports it. Use its page controls for typography and tap **Done** to return to the original article in Second Read.

The Safari view loads the page in its own session. A subscription may require a separate sign-in there. If you already have access in Safari, you can also open the article using **⋯ → Open in Browser**.

## Clean and focused browsing

On the Read tab, **Clean** is on by default. It blocks common third-party ad requests and collapses known ad slots on the page. Tap **Clean** to reload the original view. Second Read remembers your choice for future pages and launches. The publisher’s layout, sign-in, and subscription controls remain part of the page. The expand button hides the app chrome and tab bar for a focused reading view; tap the floating collapse button to return.

The **⋯** menu offers **Copy article link** and **Share article link**.

## Publisher sign-in

Start sign-in from the publisher’s homepage in **Read**, then reopen the article. Second Read opens publisher-requested windows in a sheet. Close the sheet with **Done** if the publisher leaves it open, then reload the article if needed.

For an emailed one-time code, request it in Second Read, switch to Mail to copy the code, then switch back to the same code-entry screen to submit it.

If sign-in loops, turn **Clean** off and retry using the publisher’s own email and password if available. Use **⋯ → Open in Browser** to check the same page in your phone’s default browser. WebKit stores Second Read’s sessions separately from the browser’s sessions. Google sign-in requires a supported external browser.

## After reading

Open a story in **Read**. When you finish reading, tap the bookmark to recall the claim and evidence from memory and answer two follow-ups. **Save reading check** adds it to **Review**.

Tomorrow, open **Review** and recall the claim and evidence before comparing with your saved answer. **Remembered** increases the gap to 3, 7, 14, 30 and then 60 days. **Forgot** brings the question back in one day. The notebook stores each attempt.

On-device prompts work offline. With OpenAI or Anthropic selected and sharing enabled, **Generate two questions** uses your typed recall and any topic and earlier answers saved in an older draft. The TRACE workspace is available from the completed check.

## AI mentor setup

1. On **Today**, tap the gear and set **Mentor → Mode** to **Anthropic** or **OpenAI**.
2. Under the provider’s **API key** section, paste your key and tap **Save to Keychain**. The default Anthropic model is `claude-haiku-4-5-20251001`. You can enter a different model ID that supports structured output and is available to your account.
3. Turn on **Allow sharing with Anthropic** or **Allow sharing with OpenAI**. Each provider has its own key, model setting, and consent.
4. Tap **Test connection**. This is a real, small API request and may incur provider usage charges.

API use is billed through the selected provider’s developer account. See the [Claude API docs](https://platform.claude.com/docs/en/api/overview) or [OpenAI API quickstart](https://developers.openai.com/api/docs/quickstart).

## Privacy boundary

- The persistent browser uses the default WebKit data store, so cookies and login sessions can survive app restarts.
- Second Read does not log or export credentials, cookies, authorization headers, article HTML, or selected publisher content.
- In Read, select text and choose Highlight, Note, or Ask from the selection menu. Review keeps highlight locations, notes, and completed Claude answers. With Anthropic sharing enabled, Ask Claude sends the selected passage with your typed question. Review stores the exact excerpt, question, and answer locally under the article. It keeps article metadata and timestamped reading and learning actions. Scrolling, navigation controls, and Settings activity are excluded. Try the controls on the authorized sample in the Reading tools menu.
- Learning data is stored locally with SwiftData. JSON export excludes incomplete drafts and secrets.

See [DOGFOODING.md](docs/DOGFOODING.md) for the seven-day checklist and [PROJECT-STATE.md](docs/PROJECT-STATE.md) for verified status and limitations.
