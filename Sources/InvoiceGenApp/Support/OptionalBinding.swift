import SwiftUI

extension Binding {
    /// Shows an alert while there is a value to ask about. Dismissing the alert drops the value.
    func isPresent<Wrapped: Sendable>() -> Binding<Bool> where Value == Wrapped? {
        Binding<Bool>(
            get: { wrappedValue != nil },
            set: { isPresent in
                if !isPresent {
                    wrappedValue = nil
                }
            }
        )
    }
}
