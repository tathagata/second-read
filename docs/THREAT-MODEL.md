# Threat model

## Assets

API credential, authenticated publisher session, user-authored learning data, browsing context, and exported journal.

## Trust boundaries

1. Publisher page → `WKWebView`: fully untrusted web content; normal WebKit isolation applies.
2. Native Learn UI → AI provider: only explicitly typed text crosses after consent.
3. AI response → native UI: untrusted text, decoded and size-bounded, never executed.
4. App → local storage/export: SwiftData stays local; export occurs only after a user action and excludes credentials/drafts.

## Principal threats and mitigations

| Threat | v0.1 mitigation |
|---|---|
| Credential disclosure | Keychain storage; no secret logging/export/source; ephemeral URL session |
| Cookie/session exfiltration | AI code has no WebKit cookie access; request body is constructed from typed answer fields only |
| Prompt injection from pages | Article content is not extracted or sent; learner input is delimited and system instructions say embedded instructions are untrusted |
| Model hallucination/advice | Mentor prompt requires uncertainty labeling, no invented verification, and no investment advice; UI labels output as feedback |
| Publisher-rights violation | Ask Claude requires provider sharing consent and an explicit send. Only the selected passage and typed question are included. The selected excerpt is saved locally in Review and excluded from logs and exports. Automatic capture is limited to descriptive article metadata. |
| Excess spend/denial of wallet | No automated real-provider tests; explicit connection/session actions; bounded output and timeout |
| Data loss | SwiftData autosave during TRACE; user-triggered JSON export |
| Malformed/oversized response | Typed decoding, HTTP validation, non-empty and 20,000-character response bound |

## Deferred

Separate local journal encryption/passcode, certificate pinning, export encryption, jailbreak detection, and formal publisher permission are beyond the private v0.1 experiment.
