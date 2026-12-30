import Foundation
import InvoiceCore

/// A draft begins from a new or a stored entity, and ends when it is committed or cancelled.
extension AppModel {
    func commitDraft(_ kind: DraftKind, now: Date = Date()) throws {
        switch kind {
        case .invoice: try commitInvoiceDraft(now: now)
        case .client: try commitClientDraft(now: now)
        case .project: try commitProjectDraft(now: now)
        case .settings: try commitSettingsDraft(now: now)
        }
    }

    func cancelDraft(_ kind: DraftKind) {
        switch kind {
        case .invoice: cancelInvoiceDraft()
        case .client: cancelClientDraft()
        case .project: cancelProjectDraft()
        case .settings: cancelSettingsDraft()
        }
        precondition(!draftExists(for: kind))
    }

    /// Drops a draft without going anywhere, and what was typed into its fields with it.
    func discardDraft(_ kind: DraftKind) {
        switch kind {
        case .invoice: invoiceDraft = nil
        case .client: clientDraft = nil
        case .project: projectDraft = nil
        case .settings: settingsDraft = nil
        }
        clearTransientEditorInputIssues(for: kind)
        if activeDraftRoute == kind {
            activeDraftRoute = nil
        }
        precondition(!isDraftDirty(kind))
    }

    func draftExists(for kind: DraftKind) -> Bool {
        switch kind {
        case .invoice: return invoiceDraft != nil
        case .client: return clientDraft != nil
        case .project: return projectDraft != nil
        case .settings: return settingsDraft != nil
        }
    }

    /// Text that is not a valid number yet is only in its field and not in the draft, but it is
    /// still something the person would lose.
    func isDraftDirty(_ kind: DraftKind) -> Bool {
        if transientEditorInputIssues.keys.contains(where: { $0.draftKind == kind }) {
            return true
        }
        switch kind {
        case .invoice: return invoiceDraft?.isDirty == true
        case .client: return clientDraft?.isDirty == true
        case .project: return projectDraft?.isDirty == true
        case .settings: return settingsDraft?.isDirty == true
        }
    }

    var dirtyDraftKinds: [DraftKind] {
        DraftKind.allCases.filter { isDraftDirty($0) }
    }

    var hasDirtyDraft: Bool {
        !dirtyDraftKinds.isEmpty
    }

    /// Everything that keeps a draft from being saved, in reading order: first what is wrong with
    /// the values, then the fields whose text is not a value at all.
    func submissionIssues(for kind: DraftKind) -> [EditorIssue] {
        var issues: [EditorIssue]
        switch kind {
        case .invoice:
            issues = invoiceDraft.map { EditorValidator.invoiceIssues(for: $0.value, in: book) }
                ?? []
        case .client:
            issues = clientDraft.map { EditorValidator.clientIssues(for: $0.value) } ?? []
        case .project:
            issues = projectDraft.map { EditorValidator.projectIssues(for: $0.value) } ?? []
        case .settings:
            issues = settingsDraft.map { EditorValidator.settingsIssues(for: $0.value) } ?? []
        }
        for issue in transientInputIssues(for: kind)
        where !issues.contains(where: { $0.field == issue.field }) {
            issues.append(issue)
        }
        return issues
    }

    private func requireNoIssues(for kind: DraftKind) throws {
        // Whether a number is taken depends on the invoices that are on disk now.
        try refreshBookIfStoreChanged()
        let issues = submissionIssues(for: kind)
        guard issues.isEmpty else {
            throw EditorCommitError(issues: issues)
        }
    }

    private func beginDraft(_ kind: DraftKind, in section: AppSection) {
        precondition(draftExists(for: kind))
        clearTransientEditorInputIssues(for: kind)
        activeDraftRoute = kind
        selectedSection = section
    }

    private func finishCommit(_ kind: DraftKind) {
        clearTransientEditorInputIssues(for: kind)
        activeDraftRoute = kind
        precondition(!isDraftDirty(kind), "a committed draft equals what is stored")
    }

    /// The saved entity, as the book has it after saving, which may have changed its status.
    private func committed<Entity: Identifiable>(
        _ entity: Entity,
        in entities: [Entity]
    ) throws -> Entity {
        guard let committed = entities.first(where: { $0.id == entity.id }) else {
            throw AppPersistenceError.committedEntityMissing
        }
        return committed
    }
}

// MARK: - Invoice

extension AppModel {
    func beginNewInvoice(now: Date = Date()) {
        let invoice = newInvoice(now: now)
        invoiceDraft = DraftSession(origin: .new, baseline: invoice, value: invoice)
        beginDraft(.invoice, in: .invoices)
        selectedInvoiceID = nil
    }

    func beginEditingInvoice(id: UUID) {
        guard let invoice = book.invoices.first(where: { $0.id == id }) else { return }
        invoiceDraft = DraftSession(origin: .persisted, baseline: invoice, value: invoice)
        beginDraft(.invoice, in: .invoices)
        selectedInvoiceID = id
    }

    func commitInvoiceDraft(now: Date = Date()) throws {
        guard var session = invoiceDraft else { return }
        try requireNoIssues(for: .invoice)

        try saveChange(now: now) { $0.invoices.replaceOrInsertFirst(session.value) }
        session.markCommitted(try committed(session.value, in: book.invoices))
        invoiceDraft = session
        finishCommit(.invoice)
        selectedInvoiceID = session.value.id
    }

    func cancelInvoiceDraft() {
        guard let session = invoiceDraft else { return }
        discardDraft(.invoice)
        selectedSection = .invoices
        selectedInvoiceID = session.origin == .persisted ? session.baseline.id : nil
    }

    private func newInvoice(now: Date) -> Invoice {
        // The store is not validated when it is read, so the days may be anything. An absurd
        // number of days would stop the calendar arithmetic. Saving asks for them to be corrected.
        let termsDays = book.businessProfile.paymentTermsDays
        let dueDays = min(max(Limits.paymentTermsDaysMin, termsDays), Limits.paymentTermsDaysMax)
        return Invoice(
            number: book.nextInvoiceNumber(date: now),
            clientId: book.clients.first?.id,
            issueDate: now,
            dueDate: Calendar.current.date(byAdding: .day, value: Int(dueDays), to: now) ?? now,
            currencyCode: book.businessProfile.currencyCode,
            lineItems: [
                InvoiceLineItem(title: "Professional services", quantity: 1, unitPriceMinorUnits: 0)
            ],
            terms: "Net \(dueDays)."
        )
    }
}

// MARK: - Client

extension AppModel {
    func beginNewClient() {
        let client = Client(name: "New Client")
        clientDraft = DraftSession(origin: .new, baseline: client, value: client)
        beginDraft(.client, in: .clients)
        selectedClientID = nil
    }

    func beginEditingClient(id: UUID) {
        guard let client = book.clients.first(where: { $0.id == id }) else { return }
        clientDraft = DraftSession(origin: .persisted, baseline: client, value: client)
        beginDraft(.client, in: .clients)
        selectedClientID = id
    }

    func commitClientDraft(now: Date = Date()) throws {
        guard var session = clientDraft else { return }
        try requireNoIssues(for: .client)

        var client = session.value
        client.updatedAt = now
        try saveChange(now: now) { $0.clients.replaceOrInsertFirst(client) }
        session.markCommitted(try committed(client, in: book.clients))
        clientDraft = session
        finishCommit(.client)
        selectedClientID = client.id
    }

    func cancelClientDraft() {
        guard let session = clientDraft else { return }
        discardDraft(.client)
        selectedSection = .clients
        selectedClientID = session.origin == .persisted ? session.baseline.id : nil
    }
}

// MARK: - Project

extension AppModel {
    func beginNewProject() {
        let project = Project(
            clientId: book.clients.first?.id,
            name: "New Project",
            currencyCode: book.businessProfile.currencyCode
        )
        projectDraft = DraftSession(origin: .new, baseline: project, value: project)
        beginDraft(.project, in: .projects)
        selectedProjectID = nil
    }

    func beginEditingProject(id: UUID) {
        guard let project = book.projects.first(where: { $0.id == id }) else { return }
        projectDraft = DraftSession(origin: .persisted, baseline: project, value: project)
        beginDraft(.project, in: .projects)
        selectedProjectID = id
    }

    func commitProjectDraft(now: Date = Date()) throws {
        guard var session = projectDraft else { return }
        try requireNoIssues(for: .project)

        var project = session.value
        project.updatedAt = now
        try saveChange(now: now) { $0.projects.replaceOrInsertFirst(project) }
        session.markCommitted(try committed(project, in: book.projects))
        projectDraft = session
        finishCommit(.project)
        selectedProjectID = project.id
    }

    func cancelProjectDraft() {
        guard let session = projectDraft else { return }
        discardDraft(.project)
        selectedSection = .projects
        selectedProjectID = session.origin == .persisted ? session.baseline.id : nil
    }
}

// MARK: - Business and payments

/// The settings window shows these next to whatever the main window edits, so unlike the other
/// drafts they do not take over the route or the section.
extension AppModel {
    func beginEditingSettings() {
        clearTransientEditorInputIssues(for: .settings)
        let settings = WorkspaceSettingsDraft(book: book)
        settingsDraft = DraftSession(origin: .persisted, baseline: settings, value: settings)
    }

    func commitSettingsDraft(now: Date = Date()) throws {
        guard var session = settingsDraft else { return }
        try requireNoIssues(for: .settings)

        let detailIDsSeen = Set(session.baseline.paymentAcceptanceDetails.map(\.id))
        try saveChange(now: now) { book in
            // The draft holds the whole list. A detail that it never had was added elsewhere.
            let detailsAdded = book.paymentAcceptanceDetails.filter { detail in
                !detailIDsSeen.contains(detail.id)
            }
            book.businessProfile = session.value.businessProfile
            book.paymentAcceptanceDetails = session.value.paymentAcceptanceDetails + detailsAdded
        }
        session.markCommitted(WorkspaceSettingsDraft(book: book))
        settingsDraft = session
        clearTransientEditorInputIssues(for: .settings)
    }

    func cancelSettingsDraft() {
        discardDraft(.settings)
    }

    func addPaymentAcceptanceDetail(kind: PaymentAcceptanceKind) {
        if settingsDraft == nil {
            beginEditingSettings()
        }
        precondition(settingsDraft != nil)
        settingsDraft?.value.paymentAcceptanceDetails.append(
            PaymentAcceptanceDetail(kind: kind, label: kind.labelDefault)
        )
    }
}

private extension PaymentAcceptanceKind {
    var labelDefault: String {
        switch self {
        case .bankDetails: return "Bank account"
        case .cryptocurrency: return "Crypto wallet"
        }
    }
}

private extension Array where Element: Identifiable {
    /// A new entity goes first, where the person who just made it sees it.
    mutating func replaceOrInsertFirst(_ element: Element) {
        if let index = firstIndex(where: { $0.id == element.id }) {
            self[index] = element
        } else {
            insert(element, at: 0)
        }
        precondition(contains { $0.id == element.id })
    }
}
