import SwiftUI

/// Keeps the detail side of a list in step with the selection and the open draft. Selecting an
/// entity or starting a new one shows the detail, and deleting the last one goes back to the list.
struct DetailPresentationModifier: ViewModifier {
    @Binding var isPresentingDetail: Bool
    var selectedID: UUID?
    var draftID: UUID?
    var activateSelection: () -> Void

    func body(content: Content) -> some View {
        content
            .onAppear {
                if selectedID != nil || draftID != nil {
                    isPresentingDetail = true
                }
                activateSelection()
            }
            .onChange(of: selectedID) { _, id in
                if id != nil {
                    isPresentingDetail = true
                    activateSelection()
                } else if draftID == nil {
                    isPresentingDetail = false
                }
            }
            .onChange(of: draftID) { _, id in
                if id != nil {
                    isPresentingDetail = true
                } else if selectedID == nil {
                    isPresentingDetail = false
                }
            }
    }
}

struct EntityListRow: View {
    var title: String
    var subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.runeyPrimary)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(Color.runeyMuted)
        }
        .padding(.vertical, 4)
    }
}

/// The button below a list.
struct NewEntityButton: View {
    var title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "plus")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .padding()
    }
}

struct EmptyStateView: View {
    var title: String
    var subtitle: String
    var systemImage: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 32))
                .foregroundStyle(Color.runeyMuted)
                .frame(width: 56, height: 56)
                .background(Color.runeyBorder.opacity(0.3), in: Circle())

            Text(title)
                .font(.headline)
                .foregroundStyle(Color.runeyPrimary)

            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(Color.runeyMuted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
        .padding()
    }
}
