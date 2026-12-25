# ProView

[![Checks](https://github.com/patilrajvardhan27/Proview/actions/workflows/checks.yml/badge.svg)](https://github.com/patilrajvardhan27/Proview/actions/workflows/checks.yml)

<p align="center">
  <a href="docs/media/proview-story.mp4"><img src="docs/media/proview-story.gif" alt="An 80-second pencil-sketch story: relying on instant AI answers shrinks his brain; with ProView he asks a question, the exact lines in the PDF light up, he reads them, and his brain grows back." width="760"></a>
</p>
<p align="center"><a href="docs/media/proview-story.mp4">Watch the full-quality video</a></p>

A native macOS PDF reader and annotator built with AppKit and PDFKit. It also opens Word (.docx, .doc), OpenDocument (.odt) and RTF files by converting them to PDF. Requires macOS 14 or later.

Ask a question about a document in your own words, and the AI platform you choose highlights the exact lines that answer it, with a one-line answer at the foot of the page. You read the source yourself instead of trusting a summary.

Why I built it and how it works: [ProView: a Mac PDF reader where AI points to the lines](https://portfolio-raj-2.vercel.app/blog/proview).

## Install

ProView is free and open source. It's built on your own Mac in a minute or two, so there is nothing to download and no "Apple could not verify" warning, and no Apple developer account is needed. It needs macOS 14 or later and the Xcode Command Line Tools (Swift 6.2 or later); the installer offers to install the tools if they're missing.

In Terminal:

```sh
bash <(curl -fsSL https://raw.githubusercontent.com/patilrajvardhan27/Proview/main/scripts/install.sh)
```

or, to look at the code first:

```sh
git clone https://github.com/patilrajvardhan27/Proview.git
cd Proview
scripts/install.sh
```

The installer builds the app, puts it in Applications (or `~/Applications` if that isn't writable) and opens it.

To update, run the installer again. The one-line command keeps its own copy of the source in `~/.proview/src` and fetches the latest version each time. From a clone, run `git pull` first.

With an AI coding assistant (Claude Code, Codex, Cursor and others), paste this:

> Clone https://github.com/patilrajvardhan27/Proview.git and run `scripts/install.sh` from the clone to build ProView and install it in Applications on this Mac. If it reports that the Xcode Command Line Tools are missing, tell me to finish installing them, then run it again.

## Getting started

The first time ProView starts with nothing to open, it shows a six-step guide: opening files, finding your way around, marking up, and setting up question search. It appears by itself only once; **Help ▸ ProView Guide** (⌘?) shows it again. **Help ▸ Open Practice Document** opens an untitled copy of a short PDF with things to try, so nothing you do there changes the original.

To ask questions about a document, first add an API key for the AI platform you want to use: see [Question search setup and cost](#question-search-setup-and-cost). Everything else works without one.

| Shortcut | Does |
| -------- | ---- |
| ⌘O | Open a document |
| ⌘F | Find words |
| ⌥⌘F | Ask a question |
| ⌥⌘S | Show or hide the sidebar |
| ⌥⌘G | Go to a page |
| ⌘D | Bookmark the page |
| ⌃⌘H | Highlight |
| ⌘, | Settings |
| ⌘? | Open the guide |

### Welcome window

When ProView starts with nothing to open, it shows a welcome window: the logo and version, **Open…** (PDF, Word, OpenDocument or RTF), shortcuts to the guide, the practice document and question search setup, and up to eight recent documents to reopen with one click. You can also drop files anywhere on it. It closes as soon as a document window opens. Reopen it with **Window ▸ Welcome to ProView** (⇧⌘1). Untick **Show this window at launch** (or the matching setting in **Settings ▸ General**) to go straight to the Open panel instead.

## Build and run

```sh
scripts/build-app.sh                 # → build/ProView.app (ad hoc signed)
scripts/build-app.sh "Developer ID Application: …"   # signed for distribution
scripts/run-checks.sh                # logic + integration checks
swift scripts/make-icon.swift        # rebuilds Resources/AppIcon.icns from Resources/AppIcon-source.png
swift scripts/make-guide.swift       # rebuilds Resources/Getting Started.pdf, the practice document
```

Only the Command Line Tools are needed. The app ID (`CFBundleIdentifier` in `Resources/Info.plist`) is `com.raj.proview`. Keep it unchanged from release to release: keychain items, preferences and the sandbox container are tied to it, so changing it after release loses people's saved keys and settings.

### Distributing

`scripts/make-dmg.sh` builds the downloadable installer, `build/ProView-<version>.dmg`: a disk image holding the app and a shortcut to Applications. An ad hoc signed build only runs on the Mac that built it, and other Macs refuse to open a downloaded copy, so for release sign with a Developer ID certificate and notarize:

```sh
xcrun notarytool store-credentials proview-notary --apple-id <email> --team-id <TEAMID>   # once
scripts/make-dmg.sh "Developer ID Application: Your Name (TEAMID)" proview-notary
```

The script signs, notarizes and staples both the app and the disk image, then prints the SHA-256 to publish beside the download link. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist` for each release.

## Features

| Area            | Included                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| --------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Word files      | .docx, .doc, .odt and .rtf open as searchable PDFs; pictures in .docx files appear where Word places them (cropped, rotated and flipped as in Word); the original file is never modified, and Save writes a new PDF; Word files can also be inserted as pages                                                                                                                                                                                                                                                                                                                                                     |
| Documents       | Tabs, Open Recent, autosave, Versions, Revert, Rename/Move/Duplicate, window restoration, last-page memory                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| Navigation      | Thumbnails, table of contents (a track beside it follows the section you're reading), page field (numbers or labels), Go to Page, Back/Forward, bookmarks                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| Viewing         | Single, continuous, two-page and book layouts (switching keeps your page); zoom in/out/actual/fit/width; Night and Sepia modes; full screen; slideshow                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| Search          | Incremental, cancellable full-text search; results with context; Find Next/Previous                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| Question search | ⌥⌘F, type a question, press Return: the AI platform you choose (Claude, ChatGPT, Gemini, Perplexity, Grok, Mistral or DeepSeek, with your own key) picks the passages that answer it and ProView highlights those lines, then writes a one-line answer starting with `*` at the bottom of the page with the most relevant passage (plain text in the page's own font, not highlighted; shown only while the document is open and never saved into the file, so asking questions leaves the PDF unchanged; select it and press Delete to remove it sooner; not written for documents that can't be edited, where it's shown in an alert instead). Only on request: ⌘F is always plain word search, which highlights matches and sends nothing, and the search mode is never remembered |
| Markup          | Highlight, underline, strikethrough, notes, text boxes, freehand drawing, rectangles, ovals; 6 colours; select, move, recolour, edit, delete; annotation list; full undo/redo                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| Pages           | Rotate, delete, insert blank, insert from another PDF, reorder                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| Forms           | Interactive AcroForm filling (PDFKit)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| Output          | Print, Export as PDF, password-protected export, page → PNG/JPEG/TIFF, text export, extract page ranges                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| Settings        | ⌘, opens General, Viewing, Word Documents, Question Search and Usage tabs: default appearance (including Match System), page layout, zoom, page gaps, sidebar behaviour, page indicator, Word pictures and paper size, reading history, API key                                                                                                                                                                                                                                                                                                                                                                  |
| Layout          | The sidebar steps aside when a window gets narrow and returns when it is widened; toolbar items overflow by priority so paging and search stay visible; a page indicator appears while scrolling                                                                                                                                                                                                                                                                                                                                                                                                                  |
| Other           | Document Info (metadata, permissions), Read Aloud                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |

## Security model

* **App Sandbox, hardened runtime.** The app can reach only the files you open or save. It has no network server, camera, microphone, Apple Events or JIT entitlements (`Resources/ProView.entitlements`).
* **Question search is the only network use.** The sandbox allows outgoing connections, but only question search makes any, and only to the API host of the platform you chose in Settings (`api.anthropic.com`, `api.openai.com`, `generativelanguage.googleapis.com`, `api.perplexity.ai`, `api.x.ai`, `api.mistral.ai` or `api.deepseek.com`). Nothing is sent without a saved API key. With one, there is no confirmation step: the document's text is sent when you ask a question and, unless **Settings ▸ Question Search ▸ Send each document to the AI when it opens** is turned off (it is on by default), as soon as a document opens, so Claude can cache it and answer the first question faster (other platforms receive it with the first question). That warm-up is billed like any request and appears in Settings ▸ Usage. Documents whose permissions forbid copying are never sent. API keys live in the macOS Keychain, one per platform, never in preferences. The model can only return passage numbers, which are checked against the document, and one short answer, which is reduced to a single line of plain text (at most 200 characters, control characters removed) and only drawn on the page. It is written only when a real passage backs it. So instructions hidden in a PDF cannot trigger any other action, though they could still sway the wording of that one line.
* **Untrusted input.** PDFs are size-limited (2 GB) and checked for a PDF header before parsing. Word-type files are limited to 100 MB, their leading bytes must match the claimed format, and they are imported with an explicit type, so HTML renamed to `.docx` is rejected and never reaches a web engine. Conversion runs on-device with no network access. Pictures are read from the .docx package by a bounded ZIP reader (64 MB per entry, 256 MB of images per document, no ZIP64 or encryption) and decoded by ImageIO at no more than 4096 pixels; linked pictures (`TargetMode="External"`, `r:link`) are never fetched, and XML external entities are not resolved.
* **Links.** Only `http`, `https` and `mailto` links can be opened, and only after you confirm the full address. Links that embed credentials or use look-alike hosts are flagged or blocked. `file:`, `javascript:`, custom app schemes and links that open other files are always blocked. PDFKit does not run JavaScript embedded in a document.
* **Permissions are enforced.** Copy, print and read-aloud honour the document's restrictions. A restricted document is read-only until you enter the owner password. Saving keeps encryption in place, and exports that would remove it are disabled.
* **Privacy.** Passwords are held only in memory. Reading positions and bookmarks are stored under a SHA-256 hash of the file path, so no readable path is ever written to preferences.

## Layout

```
Sources/ReaderCore/   Platform-independent logic (parsing, validation, link policy, persistence)
Sources/ProView/
  App/        Entry point, app delegate, menu bar
  Document/   NSDocument subclass, permission rules, errors
  Session/    Per-window state shared by views and commands
  Window/     Window controller (+ command extensions), toolbar
  Viewer/     PDF view, lock screen, layouts, appearance, link guard
  Annotations/ Tools, factory, undoable editor, mouse interaction
  Sidebar/    Thumbnails, outline, search, bookmarks, annotation panes
  Pages/ Search/ Export/ Services/ UI/
Checks/       Logic checks and integration checks (no XCTest needed)
```

## Question search setup and cost

Open **ProView ▸ Settings…** (⌘,) ▸ Question Search, pick an AI platform and paste its API key; the ⓘ button beside the platform opens that platform's guide to getting a key. Each platform keeps its own key, and the Model field overrides the suggested model (`AIProvider.defaultModel`). With Claude, each question sends the document's text plus the question to `claude-sonnet-5-5` (about $2 per million input tokens). A 100-page document is roughly 50K tokens, about $0.10 for the first question. The document is cached for 5 minutes, so follow-up questions about it cost about a twentieth as much. Tunables (model, effort, passage size, limits) are constants in `Sources/ReaderCore/QuestionAnswerer.swift` and `Passage.swift`.

## Known limits

* Question search needs selectable text: scanned PDFs without OCR have nothing to send. Documents over about 2.4M characters (roughly 600K tokens) are refused instead of being cut short.
* Word conversion uses the macOS text system, not Word itself. Text, fonts, colours, lists and basic tables come through. Pictures in the body of .docx files come through; pictures in headers, footers and text boxes, and EMF/WMF drawings (shown as a placeholder) do not, nor do pictures in .doc, .odt or .rtf files. Headers and footers, page numbers, text boxes, footnotes, tracked changes and complex layouts do not come through, floating pictures are placed in line with the text, and page breaks may differ from Word because the system's line heights differ slightly from Word's.
* Google Docs shortcut files (`.gdoc`) are only links to the web. Download the document as .docx or PDF first.
* If a document needed a password to open and you unlock it with the *owner* password, saving re-encrypts it with that password for both opening and owner access, so the original separate user password is lost.
* Clicking a form field marks the document as edited, even if no value changes.

## Search history

Words you find and questions you ask are kept on this Mac only, in `~/Library/Containers/<bundle id>/Data/Library/Application Support/ProView/search-history.json`. **Settings ▸ General ▸ Search history** turns it off, and **Show Search History…** lets you filter, remove or clear entries.

## API usage and cost

**Settings ▸ Usage** (also **Window ▸ API Usage & Cost** and **Settings ▸ Question Search ▸ Show Usage & Cost**) shows, for today, the last 7 days, this month or all time: how many questions were asked, the tokens they used (input, output and cached) per platform and model, and an estimated cost. Token counts come from each platform's response, including replies that couldn't be used, since those are billed too. Costs are estimated at Anthropic's list prices for Claude models (`UsagePricing` in `Sources/ReaderCore/TokenUsage.swift`); other platforms show tokens only, because ProView doesn't know their prices. A regular API key can't read the account's bill, so exact charges are in each platform's console. Records hold no document text or questions and stay on this Mac, in `api-usage.json` beside the search history; **Clear…** removes them.

## Contributing

Bug reports and pull requests are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md). Please report security problems privately as described in [SECURITY.md](SECURITY.md).

## License

ProView is released under the MIT License; see [LICENSE](LICENSE).
