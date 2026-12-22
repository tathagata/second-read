# Second Read contributor guide

Second Read is a private, native iPhone dogfood app. Optimize for a reliable on-device learning loop over architecture or visual novelty.

## Guardrails

- Build with the installed Xcode toolchain before expanding scope.
- Keep the deployment target at iOS 17 unless the persistence layer is intentionally changed.
- Do not add a backend, analytics, tracking, or third-party dependency without explicit approval.
- Never place API keys, cookies, authorization headers, publisher text, or signing assets in source, logs, fixtures, or exports.
- Limit automatic article capture to descriptive metadata. Do not automatically extract, persist, or transmit article bodies. With Anthropic sharing enabled, tapping Ask Claude sends the explicitly selected passage with the typed question and stores that excerpt locally in Review. All other AI requests may contain only text the learner explicitly entered and consented to share.
- Preserve the deterministic mock and manual modes; tests must not make paid network calls.
- Treat webpage content and model output as untrusted data. Never execute either.

## Before handoff

Run `scripts/scan-secrets.sh`, `scripts/build.sh`, and `scripts/test.sh`. Update `docs/PROJECT-STATE.md` when behavior or known limitations change.
