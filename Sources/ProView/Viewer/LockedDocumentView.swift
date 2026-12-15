import AppKit

/// Password entry shown in place of an encrypted document.
final class LockedDocumentView: NSView {
    let passwordField = NSSecureTextField()
    var onUnlock: (String) -> Bool = { _ in false }
    private let message = NSTextField.secondaryLabel()
    private let unlockButton = NSButton()

    override init(frame: NSRect) {
        super.init(frame: frame)
        let icon = NSImageView(image: .symbol("lock.doc", "Locked document"))
        icon.symbolConfiguration = .init(pointSize: 52, weight: .light).applying(.preferringHierarchical())
        icon.contentTintColor = .secondaryLabelColor

        let title = NSTextField(labelWithString: "This document is locked")
        title.font = .systemFont(ofSize: 20, weight: .semibold)
        title.alignment = .center

        let subtitle = NSTextField(wrappingLabelWithString: "Enter its password to read it.")
        subtitle.font = .systemFont(ofSize: 13)
        subtitle.textColor = .secondaryLabelColor
        subtitle.alignment = .center

        passwordField.placeholderString = "Password"
        passwordField.controlSize = .large
        passwordField.bezelStyle = .roundedBezel
        passwordField.target = self
        passwordField.action = #selector(unlock(_:))
        passwordField.widthAnchor.constraint(equalToConstant: 240).isActive = true
        passwordField.wantsLayer = true

        unlockButton.title = "Unlock"
        unlockButton.bezelStyle = .push
        unlockButton.controlSize = .large
        unlockButton.keyEquivalent = "\r"
        unlockButton.target = self
        unlockButton.action = #selector(unlock(_:))

        let row = NSStackView(views: [passwordField, unlockButton])
        row.spacing = 8
        message.textColor = .systemRed
        message.setAccessibilityRole(.staticText)

        let stack = NSStackView(views: [icon, title, subtitle, row, message])
        stack.orientation = .vertical
        stack.spacing = 8
        stack.setCustomSpacing(16, after: icon)
        stack.setCustomSpacing(20, after: subtitle)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            // Optical centre: a little above the geometric middle.
            stack.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -24),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    func reset() {
        passwordField.stringValue = ""
        message.stringValue = ""
    }

    @objc private func unlock(_ sender: Any?) {
        let password = passwordField.stringValue
        guard !password.isEmpty else { return }
        if onUnlock(password) {
            reset()
        } else {
            passwordField.stringValue = ""
            message.stringValue = "Incorrect password. Try again."
            NSAccessibility.post(element: message, notification: .announcementRequested,
                                 userInfo: [.announcement: message.stringValue])
            shake()
        }
    }

    /// The Mac's "wrong password" shake; a beep instead when Reduce Motion is on.
    private func shake() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, let layer = passwordField.layer else {
            NSSound.beep()
            return
        }
        let animation = CAKeyframeAnimation(keyPath: "transform.translation.x")
        animation.values = [0, -9, 9, -6, 6, -3, 3, 0]
        animation.duration = 0.4
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(animation, forKey: "shake")
    }
}
