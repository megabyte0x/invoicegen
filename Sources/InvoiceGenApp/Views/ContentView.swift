import SwiftUI

/// The main window: the sidebar, one section, and the alerts that belong to the window.
struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var sceneID = UUID()

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebar
        } detail: {
            detail
                .searchable(text: $model.searchText, placement: .toolbar)
                .toolbar { toolbarContent }
        }
        .background(WindowCloseGuard(model: model))
        .modifier(FocusedDraftCancellationAlert(model: model))
        .modifier(StoreReplacementFeedbackAlert(model: model, sceneID: sceneID))
        .alert("Local Invoice", isPresented: $model.errorMessage.isPresent()) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .modifier(PendingNavigationAlert(model: model))
    }

    private var sidebar: some View {
        List(selection: sidebarSelection) {
            Section("Workspace") {
                ForEach(AppSection.allCases) { section in
                    Label {
                        Text(section.title)
                    } icon: {
                        Image(systemName: section.systemImage)
                            .foregroundStyle(.secondary)
                    }
                    .tag(section)
                }
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 280)
        .navigationTitle("Local Invoice")
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            if columnVisibility == .detailOnly {
                Button("Workspace") {
                    columnVisibility = .all
                }
                .help("Show Workspace")
            }
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                model.requestNavigation(to: .newInvoice)
            } label: {
                Label("New Invoice", systemImage: "plus")
            }
            .help("New Invoice")
        }
    }

    private var sidebarSelection: Binding<AppSection?> {
        Binding(
            get: { model.selectedSection },
            set: { section in
                guard let section else { return }
                model.requestNavigation(to: .section(section))
            }
        )
    }

    @ViewBuilder
    private var detail: some View {
        switch model.selectedSection {
        case .dashboard:
            DashboardView()
        case .invoices:
            InvoicesView()
        case .clients:
            ClientsView()
        case .projects:
            ProjectsView()
        case .settings:
            SettingsView(sceneID: sceneID, presentation: .workspace)
                .onAppear {
                    if model.settingsDraft == nil {
                        model.beginEditingSettings()
                    }
                    model.activeDraftRoute = .settings
                }
        }
    }
}

/// Asks what to do with unsaved changes before the person leaves them.
private struct PendingNavigationAlert: ViewModifier {
    @ObservedObject var model: AppModel
    @State private var coordinator = PendingNavigationAlertCoordinator()

    func body(content: Content) -> some View {
        content
            .alert(title, isPresented: isPresented) {
                Button(isClosingWindow ? "Save and Close" : "Save and Continue") {
                    coordinator.beginActionDrivenDismissal()
                    saveAndContinueNavigation()
                }
                Button(
                    isClosingWindow ? "Discard and Close" : "Discard Changes",
                    role: .destructive
                ) {
                    coordinator.beginActionDrivenDismissal()
                    model.discardDirtyDraftsAndContinue()
                }
                Button(isClosingWindow ? "Keep Editing" : "Stay Here", role: .cancel) {
                    model.cancelPendingNavigation()
                }
            } message: {
                Text("Your changes have not been saved.")
            }
            .onChange(of: model.pendingNavigation, initial: true) { _, pendingNavigation in
                coordinator.synchronize(hasPendingNavigation: pendingNavigation != nil)
            }
            .onChange(of: coordinator.dismissalGeneration) { _, _ in
                let effect = coordinator.resolveDismissal(
                    hasPendingNavigation: model.pendingNavigation != nil
                )
                if effect == .cancelPendingNavigation {
                    model.cancelPendingNavigation()
                }
            }
    }

    private var title: String {
        isClosingWindow ? "Save changes before closing?" : "Save changes before leaving?"
    }

    private var isPresented: Binding<Bool> {
        Binding(
            get: { coordinator.isPresented },
            set: { coordinator.presentationChanged(to: $0) }
        )
    }

    private var isClosingWindow: Bool {
        model.pendingNavigation == .closeWindow
    }

    /// If the draft cannot be saved, the person stays where they are and sees why. If it can, the
    /// navigation starts over, because another draft may have changes too.
    private func saveAndContinueNavigation() {
        let intent = model.pendingNavigation
        let draftKind = model.dirtyDraftRequiringDecision
        let submission = draftKind.map { model.submitDraft($0) }
        model.cancelPendingNavigation()
        if let intent, submission == .saved {
            model.requestNavigation(to: intent)
        }
    }
}
