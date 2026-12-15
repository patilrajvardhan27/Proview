# Security policy

## Reporting a vulnerability

Please report security problems privately, not in a public issue or pull request.

Use GitHub's private reporting: open the repository's **Security** tab and choose **Report a vulnerability**, or go straight to <https://github.com/patilrajvardhan27/Proview/security/advisories/new>. Only the maintainer can see the report.

Include:

- what the problem is and what an attacker could do with it
- the steps or file needed to reproduce it (a small crafted PDF or Word file is ideal; remove anything private from it)
- your macOS version and the ProView commit you tested

You'll get a reply as soon as possible. Once a fix is ready it is released, and the report is published as a security advisory that credits you, unless you'd rather not be named. Please don't share the details publicly until then.

## Supported versions

ProView is built from source, so fixes go into `main`. Install the latest version by running the installer again (see the README).

## What counts

Examples of what we want to hear about:

- a document (PDF, Word, OpenDocument or RTF) that crashes ProView, makes it use unbounded memory, or runs code
- a document that opens a link, file or app without the confirmation prompt, or gets past the blocked link types
- anything that reads or writes files outside those the person opened or saved, or otherwise escapes the App Sandbox
- an API key appearing anywhere other than the Keychain (preferences, logs, files, error messages, network requests to the wrong host)
- document text sent to a host other than the chosen AI platform's API, or sent for a document whose permissions forbid copying
- text hidden in a document that makes ProView do anything beyond highlighting passages and writing its one answer line

Out of scope:

- the AI platforms' own services and how they handle what they receive (report those to the platform)
- the expected behaviour described in the README's Security model, such as an answer line whose wording is swayed by text in the document
- problems that need someone who already controls the Mac or the person's account
