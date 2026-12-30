import Foundation

/// Copies of invoices that repeat, made when they fall due.
public extension InvoiceBook {
    /// Adds a draft for every period that has passed and moves each source on to its next date.
    ///
    /// At most `perSourceMax` for each source. If a source is further behind than that, its next
    /// date is still in the past afterwards and the next run goes on from there.
    @discardableResult
    mutating func generateAutomaticInvoices(
        now: Date = Date(),
        calendar: Calendar = Calendar(identifier: .gregorian),
        perSourceMax: Int64 = Limits.automaticInvoicesPerRunMax
    ) -> [Invoice] {
        precondition(perSourceMax > 0)

        // Only the invoices from before the run are sources. A copy never makes copies.
        let sourcesCount = invoices.count
        for index in 0..<sourcesCount where invoices[index].autoGeneration.isEnabled {
            appendCopies(
                ofInvoiceAt: index,
                now: now,
                calendar: calendar,
                countMax: perSourceMax
            )
        }

        let generated = Array(invoices[sourcesCount...])
        precondition(generated.count <= sourcesCount * Int(perSourceMax))
        precondition(generated.allSatisfy { !$0.autoGeneration.isEnabled })
        return generated
    }

    private mutating func appendCopies(
        ofInvoiceAt index: Int,
        now: Date,
        calendar: Calendar,
        countMax: Int64
    ) {
        precondition(index < invoices.count)
        let source = invoices[index]
        var nextDate = source.autoGeneration.nextGenerationDate
        guard nextDate <= now else { return }

        for _ in 0..<countMax {
            guard nextDate <= now else { break }
            let number = nextInvoiceNumber(date: nextDate)
            invoices.append(source.automaticCopy(number: number, issueDate: nextDate, now: now))
            nextDate = InvoiceAutoGenerationSettings.nextGenerationDate(
                intervalDays: source.autoGeneration.intervalDays,
                from: nextDate,
                calendar: calendar
            )
        }
        invoices[index].autoGeneration.nextGenerationDate = nextDate
        invoices[index].updatedAt = now
    }
}

private extension Invoice {
    /// The copy is a draft with new identifiers, no payments, and as many days to pay as the
    /// source had.
    func automaticCopy(number: String, issueDate: Date, now: Date) -> Invoice {
        let paymentPeriodSeconds = max(0, dueDate.timeIntervalSince(self.issueDate))
        let copy = Invoice(
            number: number,
            clientId: clientId,
            projectId: projectId,
            issueDate: issueDate,
            dueDate: issueDate.addingTimeInterval(paymentPeriodSeconds),
            status: .draft,
            currencyCode: currencyCode,
            lineItems: lineItems.map { item in
                var itemCopy = item
                itemCopy.id = UUID()
                return itemCopy
            },
            payments: [],
            notes: notes,
            terms: terms,
            acceptedPaymentDetailIDs: acceptedPaymentDetailIDs,
            autoGeneration: .disabled,
            createdAt: now,
            updatedAt: now
        )
        precondition(copy.id != id)
        precondition(copy.lineItems.count == lineItems.count)
        return copy
    }
}
