# Contributing to DiscoBar

Issues and pull requests are welcome in **English or Italian**.

## Before you start

- **Code comments are in Italian**, with a few in English. Write new ones in either language, and don't translate existing comments in an unrelated change.
- For anything beyond a small fix, open an issue first so we can agree on the approach.
- Security problems go through the [security policy](SECURITY.md), not a public issue.

## The safety rule

Ejection can disconnect a disk while something is being written, so its code has stricter rules, explained in [SAFETY.md](docs/SAFETY.md):

- Only `Ejector+System.swift` unmounts, and never by force.
- Permission is an `EjectionPlan` that `EjectionPolicy` creates from fresh readings. Never replace a check with a fixed value.
- A change to ejection goes in its own pull request, with tests for the failure cases.
- When information is missing or unreadable, the code must refuse, not guess.
- Never test ejection on a disk that matters. Use disposable media only.
- Scripts must not use `sudo`, unmount, eject or repair disks.

## Build and test

You need macOS 13 or later and Apple's Command Line Tools with Swift 5.9 or later.

```bash
./scripts/test_static.sh
./scripts/build_app.sh
```

`test_static.sh` must pass before you open a pull request. If you change a policy, add checks to `Tests/smoke/main.swift`, including the failure cases. If you have the full Xcode, running `swift test` and reporting the result would help: those tests have never been run.

## Privacy

Issues and pull requests are public. Remove volume names, user names, paths and serial numbers from logs and screenshots. Test data must use invented names.

Commits also publish your name and email address. GitHub can give you a private address: look for "Keep my email addresses private" in your account's email settings.

## Your contribution

- Only submit work you have the right to share. Don't copy code, text or artwork from other apps, and don't decompile them.
- Contributions are accepted under the [Apache License 2.0](LICENSE).
- By taking part you agree to the [code of conduct](CODE_OF_CONDUCT.md).
