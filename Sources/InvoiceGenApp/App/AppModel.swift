import Foundation
import InvoiceCore
import SwiftUI

/// Everything the windows show, and the only place that writes the store.
///
/// Editors never change the book. They change a draft, and committing a draft makes a changed copy
/// of the book, saves it, and only then puts it in the place of the old one. If saving fails, what
/// is on the screen and what is on disk are still the same.
@MainActor
final class AppModel: ObservableObject {
    @Published var book: InvoiceBook
    @Published var selectedSection: AppSection = .dashboard
    @Published var selectedInvoiceID: UUID?
    @Published var selectedClientID: UUID?
    @Published var selectedProjectID: UUID?
    @Published var searchText = ""
    @Published var errorMessage: String?
    @Published var invoiceDraft: DraftSession<Invoice>?
    @Published var clientDraft: DraftSession<Client>?
    @Published var projectDraft: DraftSession<Project>?
    @Published var settingsDraft: DraftSession<WorkspaceSettingsDraft>?
    @Published var activeDraftRoute: DraftKind?
    @Published var pendingNavigation: NavigationIntent?
    @Published var dirtyDraftRequiringDecision: DraftKind?
    @Published var draftCommandTargetPendingCancellation: DraftCommandTarget?
    @Published var pendingStoreReplacement: PendingStoreReplacement?
    @Published var storeReplacementFeedback: StoreReplacementFeedback?
    @Published var contextualReturnSection: AppSection?
    @Published var editorIssues: [EditorIssue] = []
    @Published var focusedEditorField: EditorField?
    @Published var transientEditorInputIssues: [EditorField: String] = [:]
    @Published private(set) var storeReplacementGeneration = 0
    @Published private(set) var automaticGenerationCheckScheduledFor: Date?

    let store: LocalInvoiceStore
    /// False after the store could not be read. Nothing is saved in that state, because the book
    /// is empty then and the file on disk is not.
    private(set) var loadedStoreSuccessfully: Bool
    private var automaticGenerationCheckTask: Task<Void, Never>?

    init(store: LocalInvoiceStore = LocalInvoiceStore()) {
        self.store = store
        do {
            self.book = try store.load()
            self.loadedStoreSuccessfully = true
        } catch {
            self.book = .empty
            self.loadedStoreSuccessfully = false
            self.errorMessage = error.localizedDescription
        }
        runScheduledAutomaticGenerationCheck(now: Date())
    }

    deinit {
        automaticGenerationCheckTask?.cancel()
    }

    func presentEditorIssues(_ issues: [EditorIssue]) {
        precondition(!issues.isEmpty, "there is something to present")
        editorIssues = issues
        focusedEditorField = issues.first?.field
    }

    func clearEditorIssues() {
        editorIssues = []
        focusedEditorField = nil
    }

    func requestDraftCancellation(_ target: DraftCommandTarget) {
        guard isDraftDirty(target.kind) else {
            target.cancel()
            return
        }

        draftCommandTargetPendingCancellation = target
    }

    func exportStore(to destinationURL: URL) {
        do {
            try store.exportStore(to: destinationURL)
            errorMessage = "Exported local store backup to \(destinationURL.path)"
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Saving

extension AppModel {
    func save(now: Date = Date()) {
        do {
            try saveChange(now: now) { _ in }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Changes a copy of the book, saves it, and shows it once it is on disk.
    func saveChange(
        now: Date = Date(),
        _ change: (inout InvoiceBook) -> Void
    ) throws {
        guard loadedStoreSuccessfully else {
            throw AppPersistenceError.storeWasNotLoaded
        }

        try refreshBookIfStoreChanged()
        var candidate = book
        change(&candidate)
        candidate.generateAutomaticInvoices(now: now)
        candidate.refreshInvoiceStatuses(now: now)
        try store.save(candidate)
        book = candidate
        errorMessage = nil
        scheduleAutomaticGenerationCheck(now: now)
    }

    /// The command line tool may have written the store since the app last did. Every change
    /// starts from what is on disk now, so that it adds to that work and does not replace it. If
    /// both changed the same entity, the person in front of the app wins.
    func refreshBookIfStoreChanged() throws {
        guard loadedStoreSuccessfully else { return }
        if let bookOnDisk = try store.loadIfChanged() {
            book = bookOnDisk
        }
    }
}

// MARK: - Automatic invoices

extension AppModel {
    /// Longest sleep between two checks. A date in a store can be thousands of years away, and
    /// 584 years are already more nanoseconds than an integer holds. Waking once a day also notices when someone sets
    /// the clock.
    private static let automaticGenerationDelaySecondsMax: TimeInterval = 86_400

    /// Shortest sleep after a failed save. The invoice is still due then, so without a pause the
    /// app would try again at once, for ever, and show the same alert each time.
    static let automaticGenerationRetrySeconds: TimeInterval = 3_600

    func runScheduledAutomaticGenerationCheck(now: Date = Date()) {
        do {
            try persistAutomaticInvoicesIfNeeded(now: now)
            scheduleAutomaticGenerationCheck(now: now)
        } catch {
            errorMessage = error.localizedDescription
            scheduleAutomaticGenerationCheck(
                now: now,
                delaySecondsMin: Self.automaticGenerationRetrySeconds
            )
        }
    }

    private func persistAutomaticInvoicesIfNeeded(now: Date) throws {
        guard loadedStoreSuccessfully else { return }

        try refreshBookIfStoreChanged()
        var candidate = book
        let generatedInvoices = candidate.generateAutomaticInvoices(now: now)
        guard !generatedInvoices.isEmpty else { return }

        precondition(candidate.invoices.count > book.invoices.count)
        candidate.refreshInvoiceStatuses(now: now)
        try store.save(candidate)
        book = candidate
        errorMessage = nil
    }

    private func scheduleAutomaticGenerationCheck(
        now: Date = Date(),
        delaySecondsMin: TimeInterval = 0
    ) {
        precondition(delaySecondsMin <= Self.automaticGenerationDelaySecondsMax)
        clearScheduledAutomaticGenerationCheck()
        guard loadedStoreSuccessfully else { return }
        guard let nextGenerationDate = nextAutomaticGenerationDate() else { return }

        let delaySeconds = max(delaySecondsMin, nextGenerationDate.timeIntervalSince(now))
        let delay = Duration.seconds(min(delaySeconds, Self.automaticGenerationDelaySecondsMax))
        automaticGenerationCheckScheduledFor = nextGenerationDate
        automaticGenerationCheckTask = Task { [weak self] in
            // Sleeping only fails when the task is cancelled, which the next line looks at.
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.runScheduledAutomaticGenerationCheck()
        }
    }

    private func clearScheduledAutomaticGenerationCheck() {
        automaticGenerationCheckTask?.cancel()
        automaticGenerationCheckTask = nil
        automaticGenerationCheckScheduledFor = nil
    }

    private func nextAutomaticGenerationDate() -> Date? {
        book.invoices
            .filter(\.autoGeneration.isEnabled)
            .map(\.autoGeneration.nextGenerationDate)
            .min()
    }
}

// MARK: - Replacing the whole store

/// Several windows can ask for this. The request, the question and the answer stay with the window
/// (the scene) that asked first.
extension AppModel {
    func requestStoreReplacement(_ request: StoreReplacementRequest, from sceneID: UUID) {
        guard pendingStoreReplacement == nil else { return }
        pendingStoreReplacement = PendingStoreReplacement(sceneID: sceneID, request: request)
    }

    func cancelStoreReplacement(from sceneID: UUID) {
        guard pendingStoreReplacement?.sceneID == sceneID else { return }
        pendingStoreReplacement = nil
    }

    func dismissStoreReplacementFeedback(from sceneID: UUID) {
        guard storeReplacementFeedback?.sceneID == sceneID else { return }
        storeReplacementFeedback = nil
    }

    func confirmStoreReplacement(from sceneID: UUID) {
        guard let pending = pendingStoreReplacement else { return }
        guard pending.sceneID == sceneID else { return }
        pendingStoreReplacement = nil

        let message: String
        var isError = false
        do {
            message = try replaceStore(pending.request)
        } catch {
            message = error.localizedDescription
            isError = true
        }
        storeReplacementFeedback = StoreReplacementFeedback(
            sceneID: sceneID,
            message: message,
            isError: isError
        )
        precondition(pendingStoreReplacement == nil)
    }

    /// Returns the sentence that tells the person what happened.
    private func replaceStore(_ request: StoreReplacementRequest) throws -> String {
        switch request {
        case .reloadFromDisk:
            applySuccessfulStoreReplacement(try store.load())
            return "Reloaded the local store from disk."
        case .sampleData:
            let sample = InvoiceBook.sample()
            try store.save(sample)
            applySuccessfulStoreReplacement(sample)
            return "Replaced the local store with sample data."
        case let .backup(url):
            applySuccessfulStoreReplacement(try store.restoreStore(from: url))
            return "Restored local store from \(url.path)"
        }
    }

    private func applySuccessfulStoreReplacement(_ replacement: InvoiceBook) {
        book = replacement
        loadedStoreSuccessfully = true
        errorMessage = nil

        // Everything below refers to entities of the old book.
        invoiceDraft = nil
        clientDraft = nil
        projectDraft = nil
        settingsDraft = nil
        selectedInvoiceID = nil
        selectedClientID = nil
        selectedProjectID = nil
        activeDraftRoute = nil
        pendingNavigation = nil
        dirtyDraftRequiringDecision = nil
        contextualReturnSection = nil
        draftCommandTargetPendingCancellation = nil
        clearEditorIssues()
        transientEditorInputIssues.removeAll()
        searchText = ""
        selectedSection = .dashboard

        scheduleAutomaticGenerationCheck()
        storeReplacementGeneration &+= 1
        precondition(!hasDirtyDraft)
    }
}
