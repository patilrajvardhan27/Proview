# Contributing to ProView

Thanks for helping. Bug reports, fixes and small focused improvements are all welcome.

## Before you start

- **Bugs:** open an issue with your macOS version, what you did, what you expected and what happened. A small PDF or Word file that shows the problem helps a lot, as long as it contains nothing private.
- **Features:** open an issue first to talk it through, so your time isn't spent on something that doesn't fit.
- **Security problems:** don't open a public issue. Follow [SECURITY.md](SECURITY.md) instead.

## Set up

You need macOS 14 or later and the Xcode Command Line Tools with Swift 6.2 or later (`xcode-select --install`). Xcode itself isn't required.

```sh
git clone https://github.com/patilrajvardhan27/Proview.git
cd Proview
scripts/build-app.sh      # builds build/ProView.app, signed for this Mac only
open build/ProView.app
scripts/run-checks.sh     # logic checks, then integration checks
```

The checks don't use XCTest, so they run with the Command Line Tools alone. `scripts/run-checks.sh` must pass before a pull request is merged; GitHub Actions runs it on every pull request.

## How the code is organised

- `Sources/ReaderCore/` holds logic that doesn't need AppKit: parsing, validation, link policy, question search requests and responses, usage and pricing. Prefer putting new logic here, where it is easy to check.
- `Sources/ProView/` is the AppKit and PDFKit app. Its code is main-actor isolated by default (see `Package.swift`). PDFKit draws pages on background threads, so anything it calls while drawing (`drawPagePost`, annotation `draw`) must be `nonisolated` and must not touch main-actor state.
- `Checks/ReaderChecks/` tests `ReaderCore`. `Checks/Integration/` drives the app layer with generated fixture files.

The README's Layout section lists every folder.

## Making a change

1. Branch from `main`.
2. Keep each pull request to one change. Match the style of the code around it.
3. Add or update a check for any behaviour you change. Fix a bug by first adding a check that fails without your fix.
4. Run `scripts/run-checks.sh` and make sure the app still builds.
5. Update the README when you change something people see or rely on: a feature, a setting, a file location, or what the app sends over the network.
6. Open a pull request that says what changed and why, and how you checked it. Include screenshots for visible changes.

## Ground rules for the app

These protect the people who use ProView. A change that weakens one needs a good reason and a clear note in the pull request.

- Documents are untrusted input. Keep the size limits and format checks in `PDFFileValidator`, `SafeFile` and `ConvertibleFormat`, and never let a document open links, files or other apps without the confirmation in `LinkPolicy`.
- Question search is the only network use. It may contact only the API host of the platform the person chose, and documents whose permissions forbid copying are never sent.
- API keys live in the Keychain only: never in preferences, logs, files or error messages.
- The model's reply is treated as data: only passage numbers that exist in the document and one plain line of text are used.
- Keep the App Sandbox and hardened runtime entitlements as narrow as they are.

## License

By contributing, you agree that your contributions are released under the [MIT License](LICENSE).
