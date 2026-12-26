// SPDX-License-Identifier: GPL-3.0-or-later
import UIKit

final class WelcomeViewController: UIViewController {
    var onDone: (() -> Void)?
    private let isPad: Bool

    init(isPad: Bool) {
        self.isPad = isPad
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = isPad ? .formSheet : .pageSheet
        sheetPresentationController?.detents = [.large()]
        sheetPresentationController?.prefersGrabberVisible = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        let content = UIStackView()
        content.axis = .vertical; content.spacing = 18
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)

        let icon = UIImageView(image: UIImage(systemName: "car.side.fill"))
        icon.tintColor = .systemBlue
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.heightAnchor.constraint(equalToConstant: 56).isActive = true
        content.addArrangedSubview(icon)

        let title = label(isPad ? "Make this iPad your CarPlay display" : "CarPlay on the screen you choose", style: .largeTitle, color: .label)
        title.font = .preferredFont(forTextStyle: .largeTitle).withWeight(.bold)
        content.addArrangedSubview(title)
        content.addArrangedSubview(label(isPad
            ? "This iPad receives the picture, touch input and audio from your iPhone."
            : "Use this iPhone as a display, send CarPlay to an iPad, or open a local browser display in your car.",
            style: .body, color: .secondaryLabel))

        if isPad {
            content.addArrangedSubview(step("1", "Keep this app open", "The display starts by itself. Use the same Wi-Fi network as your iPhone, such as home Wi-Fi, a travel router in the car, or this iPad’s own Personal Hotspot."))
            content.addArrangedSubview(step("2", "Open TDS Car Kit on your iPhone", "The first time, choose On my iPad and pick this iPad. After that it connects by itself."))
            content.addArrangedSubview(step("3", "Use CarPlay", "Accept the iPhone prompt. The iPad shows CarPlay and plays audio through its speakers."))
        } else {
            content.addArrangedSubview(step("1", "Choose where CarPlay appears", "Usually your iPad. You can change this later."))
            content.addArrangedSubview(step("2", "Use the same Wi-Fi", "Both devices must be on the same Wi-Fi: your home network, a small travel router in the car (no internet needed), or a cellular iPad’s Personal Hotspot. This iPhone’s own Personal Hotspot won’t work."))
            content.addArrangedSubview(step("3", "Connect", "Tap Connect and accept the CarPlay prompt. After the first time, it connects automatically."))
        }

        let why = UIStackView()
        why.axis = .vertical; why.spacing = 8
        why.isLayoutMarginsRelativeArrangement = true
        why.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 18, leading: 18, bottom: 18, trailing: 18)
        why.backgroundColor = .secondarySystemGroupedBackground
        why.layer.cornerRadius = 18
        why.addArrangedSubview(label(isPad ? "About Wi-Fi" : "Why do we ask for a Wi-Fi password?", style: .headline, color: .label))
        why.addArrangedSubview(label(isPad
            ? "The iPad needs no Wi-Fi password here. It just needs to be on the same Wi-Fi network as your iPhone, or share its own Personal Hotspot for the iPhone to join (not the iPhone’s hotspot)."
            : "CarPlay over Wi-Fi works like a car: iOS joins the Wi-Fi network you enter here for CarPlay, so use the network both devices are on. The password stays in this iPhone’s Keychain and can be forgotten in Settings.",
            style: .subheadline, color: .secondaryLabel))
        content.addArrangedSubview(why)

        let done = UIButton(type: .system)
        var config = UIButton.Configuration.filled()
        config.title = "Get started"
        config.cornerStyle = .large
        config.contentInsets = NSDirectionalEdgeInsets(top: 18, leading: 24, bottom: 18, trailing: 24)
        done.configuration = config
        done.addTarget(self, action: #selector(finish), for: .touchUpInside)
        done.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(done)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 28),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: done.topAnchor, constant: -16),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            content.centerXAnchor.constraint(equalTo: scroll.frameLayoutGuide.centerXAnchor),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -48),
            content.widthAnchor.constraint(lessThanOrEqualToConstant: 600),
            done.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            done.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            done.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16)
        ])
    }

    private func label(_ text: String, style: UIFont.TextStyle, color: UIColor) -> UILabel {
        let view = UILabel()
        view.text = text; view.numberOfLines = 0
        view.font = .preferredFont(forTextStyle: style)
        view.adjustsFontForContentSizeCategory = true
        view.textColor = color
        return view
    }
    private func step(_ number: String, _ title: String, _ detail: String) -> UIView {
        let badge = label(number, style: .headline, color: .white)
        badge.textAlignment = .center; badge.backgroundColor = .systemBlue
        badge.layer.cornerRadius = 18; badge.clipsToBounds = true
        badge.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([badge.widthAnchor.constraint(equalToConstant: 36), badge.heightAnchor.constraint(equalToConstant: 36)])
        let copy = UIStackView(arrangedSubviews: [label(title, style: .headline, color: .label),
                                                   label(detail, style: .subheadline, color: .secondaryLabel)])
        copy.axis = .vertical; copy.spacing = 4
        let row = UIStackView(arrangedSubviews: [badge, copy])
        row.alignment = .top; row.spacing = 14
        return row
    }
    @objc private func finish() { onDone?(); dismiss(animated: true) }
}

private extension UIFont {
    func withWeight(_ weight: UIFont.Weight) -> UIFont {
        let descriptor = fontDescriptor.addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight]])
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}
