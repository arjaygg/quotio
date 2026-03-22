//
//  ModelRoutingScreen.swift
//  Quotio - Model Routing Configuration
//

import SwiftUI

struct ModelRoutingScreen: View {
    @Environment(QuotaViewModel.self) private var viewModel
    @State private var modeManager = OperatingModeManager.shared

    @State private var isEnabled = false
    @State private var isDryRun = false
    @State private var rules: [ModelRoutingRule] = []
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var showAddRuleSheet = false
    @State private var editingRule: ModelRoutingRule?
    @State private var showDeleteConfirmation = false
    @State private var ruleToDelete: ModelRoutingRule?

    /// Check if API is available (proxy running for local, or connected for remote)
    private var isAPIAvailable: Bool {
        if modeManager.isLocalProxyMode {
            return viewModel.proxyManager.proxyStatus.running && viewModel.apiClient != nil
        } else {
            if case .connected = modeManager.connectionStatus {
                return viewModel.apiClient != nil
            }
            return false
        }
    }

    var body: some View {
        List {
            // Section 1: Status toggles
            statusSection

            // Section 2: Warning about mid-conversation switching
            if isEnabled {
                warningSection
            }

            // Section 3: Rules list
            rulesSection
        }
        .navigationTitle("modelRouting.title".localized())
        .toolbar {
            toolbarContent
        }
        .sheet(isPresented: $showAddRuleSheet) {
            RoutingRuleSheet(
                rule: nil,
                nextPriority: (rules.map(\.priority).max() ?? 0) + 1,
                onSave: { newRule in
                    var updated = rules
                    updated.append(newRule)
                    updated.sort { $0.priority < $1.priority }
                    Task { await saveRules(updated) }
                },
                onDismiss: {
                    showAddRuleSheet = false
                }
            )
        }
        .sheet(item: $editingRule) { rule in
            RoutingRuleSheet(
                rule: rule,
                nextPriority: rule.priority,
                onSave: { updatedRule in
                    var updated = rules
                    if let idx = updated.firstIndex(where: { $0.id == rule.id }) {
                        updated[idx] = updatedRule
                    }
                    updated.sort { $0.priority < $1.priority }
                    Task { await saveRules(updated) }
                },
                onDismiss: {
                    editingRule = nil
                }
            )
        }
        .confirmationDialog(
            "modelRouting.deleteRuleConfirm".localized(),
            isPresented: $showDeleteConfirmation,
            presenting: ruleToDelete
        ) { rule in
            Button("action.delete".localized(), role: .destructive) {
                var updated = rules
                updated.removeAll { $0.id == rule.id }
                Task { await saveRules(updated) }
            }
            Button("action.cancel".localized(), role: .cancel) {}
        } message: { rule in
            Text(String(format: "modelRouting.deleteRuleMessage".localized(), rule.name))
        }
        .task {
            await loadData()
        }
        .onChange(of: isAPIAvailable) {
            if isAPIAvailable {
                Task { await loadData() }
            }
        }
    }

    // MARK: - Data Loading

    private func loadData() async {
        guard let apiClient = viewModel.apiClient else {
            isLoading = false
            return
        }

        isLoading = true
        loadError = nil

        do {
            async let enabledTask = apiClient.getModelRoutingEnabled()
            async let rulesTask = apiClient.getModelRoutingRules()

            let enabledResponse = try await enabledTask
            let fetchedRules = try await rulesTask

            isEnabled = enabledResponse.enabled
            isDryRun = enabledResponse.dryRun
            rules = fetchedRules.sorted { $0.priority < $1.priority }
        } catch {
            loadError = error.localizedDescription
        }

        isLoading = false
    }

    private func setEnabled(_ enabled: Bool) async {
        guard let apiClient = viewModel.apiClient else { return }
        do {
            let response = try await apiClient.setModelRoutingEnabled(enabled: enabled)
            isEnabled = response.enabled
            isDryRun = response.dryRun
        } catch {
            // Revert on failure
            isEnabled = !enabled
            loadError = error.localizedDescription
        }
    }

    private func setDryRun(_ dryRun: Bool) async {
        guard let apiClient = viewModel.apiClient else { return }
        do {
            let response = try await apiClient.setModelRoutingEnabled(dryRun: dryRun)
            isEnabled = response.enabled
            isDryRun = response.dryRun
        } catch {
            // Revert on failure
            isDryRun = !dryRun
            loadError = error.localizedDescription
        }
    }

    private func saveRules(_ updatedRules: [ModelRoutingRule]) async {
        guard let apiClient = viewModel.apiClient else { return }
        do {
            try await apiClient.setModelRoutingRules(updatedRules)
            rules = updatedRules
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func toggleRuleEnabled(_ rule: ModelRoutingRule) {
        var updated = rules
        if let idx = updated.firstIndex(where: { $0.id == rule.id }) {
            let current = updated[idx]
            updated[idx] = ModelRoutingRule(
                id: current.id,
                name: current.name,
                conditions: current.conditions,
                targetModel: current.targetModel,
                priority: current.priority,
                enabled: !(current.enabled ?? true)
            )
        }
        Task { await saveRules(updated) }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button {
                showAddRuleSheet = true
            } label: {
                Image(systemName: "plus")
            }
            .help("modelRouting.addRule".localized())
            .disabled(!isEnabled || !isAPIAvailable)
        }
    }

    // MARK: - Status Section

    @ViewBuilder
    private var statusSection: some View {
        Section {
            if !isAPIAvailable {
                HStack(spacing: 8) {
                    Image(systemName: "network.slash")
                        .foregroundStyle(.secondary)
                    Text("modelRouting.apiUnavailable".localized())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } else if isLoading {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("modelRouting.loading".localized())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } else {
                // Enable toggle
                Toggle(isOn: Binding(
                    get: { isEnabled },
                    set: { newValue in
                        Task { await setEnabled(newValue) }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text("modelRouting.enableRouting".localized())
                                .fontWeight(.medium)
                            ExperimentalBadge()
                        }
                        Text("modelRouting.enableDescription".localized())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)

                // Dry-run toggle
                Toggle(isOn: Binding(
                    get: { isDryRun },
                    set: { newValue in
                        Task { await setDryRun(newValue) }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("modelRouting.dryRun".localized())
                            .fontWeight(.medium)
                        Text("modelRouting.dryRunDescription".localized())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .disabled(!isEnabled)

                // Disabled explanation
                if !isEnabled {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.blue)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("modelRouting.disabledNote".localized())
                                .font(.subheadline)
                                .fontWeight(.medium)
                            Text("modelRouting.disabledNoteDescription".localized())
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                // Error display
                if let loadError {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                        Text(loadError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    .padding(.vertical, 4)
                }
            }
        } header: {
            Label("modelRouting.status".localized(), systemImage: "gearshape")
        }
    }

    // MARK: - Warning Section

    @ViewBuilder
    private var warningSection: some View {
        Section {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("modelRouting.switchWarning".localized())
                        .font(.subheadline)
                        .fontWeight(.medium)
                    Text("modelRouting.switchWarningDescription".localized())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Rules Section

    @ViewBuilder
    private var rulesSection: some View {
        Section {
            if rules.isEmpty {
                ModelRoutingEmptyState(
                    isEnabled: isEnabled && isAPIAvailable,
                    onAdd: {
                        showAddRuleSheet = true
                    }
                )
            } else {
                ForEach(rules) { rule in
                    ModelRoutingRuleRow(
                        rule: rule,
                        isGlobalEnabled: isEnabled,
                        onToggle: {
                            toggleRuleEnabled(rule)
                        },
                        onEdit: {
                            editingRule = rule
                        },
                        onDelete: {
                            ruleToDelete = rule
                            showDeleteConfirmation = true
                        }
                    )
                }
                .onMove { source, destination in
                    var updated = rules
                    updated.move(fromOffsets: source, toOffset: destination)
                    // Re-assign priorities based on new order
                    for (index, _) in updated.enumerated() {
                        updated[index] = ModelRoutingRule(
                            id: updated[index].id,
                            name: updated[index].name,
                            conditions: updated[index].conditions,
                            targetModel: updated[index].targetModel,
                            priority: index + 1,
                            enabled: updated[index].enabled
                        )
                    }
                    Task { await saveRules(updated) }
                }
            }
        } header: {
            HStack {
                Label("modelRouting.rules".localized(), systemImage: "list.bullet.rectangle")

                if !rules.isEmpty {
                    Spacer()
                    Text("\(rules.count)")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.2))
                        .clipShape(Capsule())
                }
            }
        } footer: {
            Text("modelRouting.rulesFooter".localized())
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }
}

// MARK: - Empty State

struct ModelRoutingEmptyState: View {
    let isEnabled: Bool
    let onAdd: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.triangle.swap")
                .font(.system(size: 40))
                .foregroundStyle(.tertiary)

            VStack(spacing: 4) {
                Text("modelRouting.noRules".localized())
                    .font(.headline)
                    .foregroundStyle(.secondary)

                Text("modelRouting.noRulesDescription".localized())
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            }

            if isEnabled {
                Button {
                    onAdd()
                } label: {
                    Label("modelRouting.createFirstRule".localized(), systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            } else {
                Text("modelRouting.enableFirst".localized())
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}

// MARK: - Rule Row

struct ModelRoutingRuleRow: View {
    let rule: ModelRoutingRule
    let isGlobalEnabled: Bool
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var showDeleteConfirmation = false

    private var isEffectivelyEnabled: Bool {
        isGlobalEnabled && rule.isEnabled
    }

    /// Build a human-readable summary of the rule's conditions
    private var conditionsSummary: String {
        if rule.conditions.isEmpty {
            return "modelRouting.noConditions".localized()
        }
        let parts = rule.conditions.map { condition in
            "\(condition.type) \(condition.operator) \(condition.value)"
        }
        return parts.joined(separator: " AND ")
    }

    var body: some View {
        HStack(spacing: 12) {
            // Priority badge
            Text("\(rule.priority)")
                .font(.caption.bold())
                .frame(width: 24, height: 24)
                .background(isEffectivelyEnabled ? Color.blue.opacity(0.2) : Color.secondary.opacity(0.1))
                .foregroundStyle(isEffectivelyEnabled ? .blue : .secondary)
                .clipShape(Circle())

            // Rule info
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(rule.name)
                        .fontWeight(.medium)
                        .foregroundStyle(isEffectivelyEnabled ? .primary : .secondary)

                    if !rule.isEnabled {
                        Text("modelRouting.disabled".localized())
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.2))
                            .foregroundStyle(.secondary)
                            .clipShape(Capsule())
                    }
                }

                Text(conditionsSummary)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(2)

                HStack(spacing: 4) {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(isEffectivelyEnabled ? .green : .secondary)
                    Text(rule.targetModel)
                        .font(.caption)
                        .foregroundStyle(isEffectivelyEnabled ? .secondary : .tertiary)
                }
            }

            Spacer()

            // Toggle button
            Button {
                onToggle()
            } label: {
                Image(systemName: rule.isEnabled ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(rule.isEnabled && isGlobalEnabled ? .green : .secondary)
            }
            .buttonStyle(.plain)
            .disabled(!isGlobalEnabled)
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button {
                onEdit()
            } label: {
                Label("action.edit".localized(), systemImage: "pencil")
            }

            Button {
                onToggle()
            } label: {
                Label(
                    rule.isEnabled ? "modelRouting.disableRule".localized() : "modelRouting.enableRule".localized(),
                    systemImage: rule.isEnabled ? "xmark.circle" : "checkmark.circle"
                )
            }

            Divider()

            Button(role: .destructive) {
                showDeleteConfirmation = true
            } label: {
                Label("action.delete".localized(), systemImage: "trash")
            }
        }
        .confirmationDialog("modelRouting.deleteRuleConfirm".localized(), isPresented: $showDeleteConfirmation) {
            Button("action.delete".localized(), role: .destructive) {
                onDelete()
            }
            Button("action.cancel".localized(), role: .cancel) {}
        } message: {
            Text(String(format: "modelRouting.deleteRuleMessage".localized(), rule.name))
        }
    }
}
