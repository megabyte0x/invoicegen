import InvoiceCore
import SwiftUI

struct ProjectsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var isPresentingDetail = false

    var body: some View {
        AdaptiveMasterDetailView(
            hasDetail: isPresentingDetail,
            back: { isPresentingDetail = false }
        ) {
            projectList
        } detail: {
            if model.projectDraft != nil {
                ProjectEditorView()
            } else {
                ProjectEmptyStateView()
            }
        }
        .navigationTitle("Projects")
        .modifier(DetailPresentationModifier(
            isPresentingDetail: $isPresentingDetail,
            selectedID: model.selectedProjectID,
            draftID: model.projectDraft?.value.id,
            activateSelection: activateSelectedProjectIfNeeded
        ))
    }

    private var projectList: some View {
        List(selection: projectSelection) {
            ForEach(filteredProjects) { project in
                EntityListRow(title: project.name, subtitle: clientName(of: project))
                    .tag(project.id)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            NewEntityButton(title: "New Project") {
                isPresentingDetail = true
                model.requestNavigation(to: .newProject)
            }
        }
    }

    private var filteredProjects: [Project] {
        let query = model.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.book.projects
            .filter { project in
                guard !query.isEmpty else { return true }
                return project.name.localizedCaseInsensitiveContains(query)
                    || project.summary.localizedCaseInsensitiveContains(query)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func clientName(of project: Project) -> String {
        model.book.clients.first { $0.id == project.clientId }?.name ?? "No client"
    }

    private var projectSelection: Binding<UUID?> {
        Binding(
            get: { isPresentingDetail ? model.selectedProjectID : nil },
            set: { id in
                guard let id else { return }
                isPresentingDetail = true
                guard model.projectDraft?.value.id != id else { return }
                model.requestNavigation(to: .project(id))
            }
        )
    }

    /// Opens the selected project, or the first one, unless that would replace unsaved changes.
    private func activateSelectedProjectIfNeeded() {
        if model.projectDraft != nil {
            model.activeDraftRoute = .project
        }
        guard let id = model.selectedProjectID ?? filteredProjects.first?.id else { return }
        guard model.projectDraft?.value.id != id else { return }
        guard model.projectDraft?.isDirty != true else { return }
        model.beginEditingProject(id: id)
    }
}

struct ProjectEmptyStateView: View {
    var body: some View {
        EmptyStateView(
            title: "Select a project",
            subtitle: "Projects group invoiceable work by client.",
            systemImage: "folder.fill"
        )
    }
}
