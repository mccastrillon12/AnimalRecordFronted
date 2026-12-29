import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    private let appGroup = "group.com.animalRecord.animalRecord.shared"
    private let queueFile = "shared_files.json"
    private let processingQueue = DispatchQueue(label: "com.animalrecord.share.processing")
    private var didStartProcessing = false
    private let statusLabel = UILabel()
    private let doneButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        statusLabel.text = "Preparando archivo para Animal Record..."
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        doneButton.setTitle("Listo", for: .normal)
        doneButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        doneButton.isHidden = true
        doneButton.addTarget(
            self,
            action: #selector(closeExtension),
            for: .touchUpInside
        )

        let stack = UIStackView(arrangedSubviews: [statusLabel, doneButton])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            doneButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didStartProcessing else { return }
        didStartProcessing = true
        importAttachments()
    }

    private func importAttachments() {
        guard let extensionItems = extensionContext?.inputItems as? [NSExtensionItem]
        else {
            finish(importSucceeded: false)
            return
        }

        let providers = extensionItems.flatMap { $0.attachments ?? [] }
        let attachments = providers.compactMap { provider in
            supportedTypeIdentifier(for: provider).map { (provider, $0) }
        }
        guard attachments.count == 1, let (provider, identifier) = attachments.first else {
            finish(importSucceeded: false)
            return
        }
        loadAttachment(from: provider, typeIdentifier: identifier) { [weak self] file in
            guard let self else { return }
            self.processingQueue.async {
                let saved = file.map { self.persist([$0]) } ?? false
                DispatchQueue.main.async {
                    self.finish(importSucceeded: saved)
                }
            }
        }
    }

    private func supportedTypeIdentifier(for provider: NSItemProvider) -> String? {
        for identifier in provider.registeredTypeIdentifiers {
            guard let type = UTType(identifier) else { continue }
            if type.conforms(to: .pdf) {
                return identifier
            }
        }
        for identifier in provider.registeredTypeIdentifiers {
            guard let type = UTType(identifier) else { continue }
            if type.conforms(to: .image) {
                return identifier
            }
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier) {
            return UTType.pdf.identifier
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            return UTType.image.identifier
        }
        return nil
    }

    /// WhatsApp may vend an attachment either as a file representation or as
    /// an in-memory item. Try both forms so the import behaves consistently
    /// with Android's content URI flow.
    private func loadAttachment(
        from provider: NSItemProvider,
        typeIdentifier: String,
        completion: @escaping ([String: String]?) -> Void
    ) {
        provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) {
            [weak self] temporaryURL, _ in
            guard let self else {
                completion(nil)
                return
            }

            if let temporaryURL,
               let imported = self.copyToSharedContainer(
                   temporaryURL,
                   suggestedName: provider.suggestedName,
                   typeIdentifier: typeIdentifier
               ) {
                completion(imported)
                return
            }

            provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil) {
                [weak self] item, _ in
                guard let self else {
                    completion(nil)
                    return
                }

                if let url = item as? URL {
                    completion(
                        self.copyToSharedContainer(
                            url,
                            suggestedName: provider.suggestedName,
                            typeIdentifier: typeIdentifier
                        )
                    )
                    return
                }
                if let data = item as? Data {
                    completion(
                        self.writeToSharedContainer(
                            data,
                            suggestedName: provider.suggestedName,
                            typeIdentifier: typeIdentifier
                        )
                    )
                    return
                }
                if let image = item as? UIImage,
                   let data = image.jpegData(compressionQuality: 1) {
                    completion(
                        self.writeToSharedContainer(
                            data,
                            suggestedName: provider.suggestedName,
                            typeIdentifier: UTType.jpeg.identifier
                        )
                    )
                    return
                }
                completion(nil)
            }
        }
    }

    private func copyToSharedContainer(
        _ sourceURL: URL,
        suggestedName: String?,
        typeIdentifier: String
    ) -> [String: String]? {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroup
        ) else { return nil }

        let directory = container.appendingPathComponent("shared_files", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        let originalName = fileName(
            suggestedName: suggestedName,
            fallbackName: sourceURL.lastPathComponent,
            typeIdentifier: typeIdentifier
        )
        let destination = directory.appendingPathComponent(
            "\(UUID().uuidString)-\(originalName)"
        )

        let didAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess { sourceURL.stopAccessingSecurityScopedResource() }
        }

        do {
            try FileManager.default.copyItem(at: sourceURL, to: destination)
            return importedFile(
                at: destination,
                originalName: originalName,
                typeIdentifier: typeIdentifier
            )
        } catch {
            return nil
        }
    }

    private func writeToSharedContainer(
        _ data: Data,
        suggestedName: String?,
        typeIdentifier: String
    ) -> [String: String]? {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroup
        ) else { return nil }

        let directory = container.appendingPathComponent("shared_files", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let originalName = fileName(
            suggestedName: suggestedName,
            fallbackName: "",
            typeIdentifier: typeIdentifier
        )
        let destination = directory.appendingPathComponent(
            "\(UUID().uuidString)-\(originalName)"
        )

        do {
            try data.write(to: destination, options: .atomic)
            return importedFile(
                at: destination,
                originalName: originalName,
                typeIdentifier: typeIdentifier
            )
        } catch {
            return nil
        }
    }

    private func importedFile(
        at url: URL,
        originalName: String,
        typeIdentifier: String
    ) -> [String: String] {
        let type = UTType(typeIdentifier)
        return [
            "path": url.path,
            "name": originalName,
            "mimeType": type?.preferredMIMEType ??
                (type?.conforms(to: .pdf) == true ? "application/pdf" : "image/jpeg"),
        ]
    }

    private func fileName(
        suggestedName: String?,
        fallbackName: String,
        typeIdentifier: String
    ) -> String {
        let trimmedName = suggestedName?.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        var resolvedName: String
        if let trimmedName, !trimmedName.isEmpty {
            resolvedName = trimmedName
        } else {
            resolvedName = fallbackName.isEmpty
                ? defaultName(for: typeIdentifier)
                : fallbackName
        }

        if URL(fileURLWithPath: resolvedName).pathExtension.isEmpty,
           let fileExtension = UTType(typeIdentifier)?.preferredFilenameExtension {
            resolvedName += ".\(fileExtension)"
        }
        return resolvedName
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
    }

    private func persist(_ newFiles: [[String: String]]) -> Bool {
        guard !newFiles.isEmpty,
              let container = FileManager.default.containerURL(
                  forSecurityApplicationGroupIdentifier: appGroup
              )
        else { return false }

        let queueURL = container.appendingPathComponent(queueFile)
        var files: [[String: String]] = []
        if let data = try? Data(contentsOf: queueURL),
           let existingFiles = try? JSONSerialization.jsonObject(with: data)
               as? [[String: String]] {
            files = existingFiles
        }
        files.append(contentsOf: newFiles)

        do {
            let data = try JSONSerialization.data(withJSONObject: files)
            try data.write(to: queueURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private func finish(importSucceeded: Bool) {
        guard importSucceeded, let url = URL(string: "animalrecord-share://shared") else {
            statusLabel.text = "No se pudo guardar el archivo. Comparte una sola imagen o PDF e inténtalo de nuevo."
            doneButton.isHidden = false
            return
        }

        // A share extension cannot rely on iOS launching its containing app.
        statusLabel.text = "Archivo preparado. Abre Animal Record para completar la subida."
        doneButton.isHidden = false
        extensionContext?.open(url) { [weak self] opened in
            guard opened else { return }
            DispatchQueue.main.async { self?.closeExtension() }
        }
    }

    @objc private func closeExtension() {
        guard doneButton.isEnabled else { return }
        doneButton.isEnabled = false
        extensionContext?.completeRequest(returningItems: nil)
    }

    private func defaultName(for typeIdentifier: String) -> String {
        UTType(typeIdentifier)?.conforms(to: .pdf) == true ? "document.pdf" : "image"
    }
}
