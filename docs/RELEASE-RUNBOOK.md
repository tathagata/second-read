# Dogfood release runbook

1. Confirm `git status` contains no secrets or signing assets.
2. Run `./scripts/scan-secrets.sh`.
3. Run `./scripts/build.sh`.
4. Run `./scripts/test.sh` on an installed iPhone simulator.
5. Open the app in the simulator and visually check Read, Learn start, Knowledge empty state, Progress, and Settings.
6. Open the project in Xcode, select the SecondRead target, choose the Personal Team under Signing & Capabilities, and resolve only the bundle identifier if necessary.
7. Select the connected iPhone, press Run, and record the installed commit/date.
8. On device, verify Barron's render/login/relaunch persistence, article position, full mock TRACE session, card relaunch persistence, reflection, export, and delete confirmation.
9. If using OpenAI, save the key through Settings, enable consent, run the explicit connection test, then complete one real-feedback stage. Never paste the key into source or a bug report.
10. Record any failed gate in `docs/PROJECT-STATE.md`; do not call it physically verified until the on-device steps pass.

Rollback is uninstalling the app from the device. Uninstalling removes local SwiftData and Keychain items associated with the app; export first if the journal should be retained.
