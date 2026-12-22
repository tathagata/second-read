# Security policy

Second Read v0.1 is a private dogfood build, not a production financial product. It provides educational feedback, not investment advice.

## Controls in this build

- OpenAI and Anthropic credentials use Keychain with `AfterFirstUnlockThisDeviceOnly` accessibility.
- Each AI provider uses its fixed HTTPS API endpoint and rejects redirects.
- The URL session is ephemeral, has no cache, uses request/resource timeouts, supports task cancellation, and bounds requested output.
- AI sharing is opt-in. Tapping Ask Claude sends the explicitly selected passage and the typed question. Other AI requests use learner-authored text. Requests exclude browser state, browser cookies and headers, article HTML, and publisher credentials.
- Provider output text has a length limit. HTTP failures show a status-based message without displaying the response body.
- There is no analytics, tracking, backend, app account, or automatic paid request in tests.
- A deterministic mock and manual mode support offline use.

## Reporting

Do not open a public issue containing secrets or personal learning data. Use the repository’s private vulnerability reporting form if available. Include the affected version, impact, and steps to reproduce using synthetic data. Rotate any exposed credential immediately.

## Non-goals and accepted v0.1 risks

- Local learning data is protected by normal iOS device protections but has no separate in-app encryption or passcode.
- Exported JSON inherits the security of the share destination selected by the user.
- Web content and AI output remain untrusted and are displayed as text; no model-generated code is executed.
- Selection sharing is limited to Ask Claude. The app stores the selected excerpt in the local article timeline after the learner taps Ask Claude. Settings can delete it with learning data. Excerpts are excluded from JSON exports.
