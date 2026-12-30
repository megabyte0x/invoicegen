/// The entries of the sidebar, in the order in which it shows them.
enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case dashboard
    case invoices
    case clients
    case projects
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .invoices: return "Invoices"
        case .clients: return "Clients"
        case .projects: return "Projects"
        case .settings: return "Business & Payments"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: return "chart.bar.doc.horizontal"
        case .invoices: return "doc.text"
        case .clients: return "person.2"
        case .projects: return "folder"
        case .settings: return "gearshape"
        }
    }
}
