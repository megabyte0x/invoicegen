import InvoiceCore
import SwiftUI

extension AppModel {
    /// Lets a control edit the value of an open draft. SwiftUI may still read a control after its
    /// draft is gone, and gets the last value then. Writing does nothing in that case.
    func draftBinding<Value>(
        _ draft: ReferenceWritableKeyPath<AppModel, DraftSession<Value>?>,
        fallback: Value
    ) -> Binding<Value> {
        Binding(
            get: { self[keyPath: draft]?.value ?? fallback },
            set: { self[keyPath: draft]?.value = $0 }
        )
    }
}
