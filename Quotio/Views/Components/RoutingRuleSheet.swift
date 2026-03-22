//
//  RoutingRuleSheet.swift
//  Quotio - Routing Rule Editor
//

import SwiftUI

struct RoutingRuleSheet: View {
    /// The rule being edited, or nil for a new rule
    let rule: ModelRoutingRule?
    /// Default priority for new rules
    let nextPriority: Int
    let onSave: (ModelRoutingRule) -> Void
    let onDismiss: () -> Void

    @State private var name: String = ""
    @State private var targetModel: String = ""
    @State private var priority: Int = 1
    @State private var enabled: Bool = true
    @State private var conditions: [ModelRoutingCondition] = []

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !targetModel.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(rule != nil ? "modelRouting.editRule".localized() : "modelRouting.addRule".localized())
                    .font(.headline)

                Spacer()

                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding()

            Divider()

            // Form
            Form {
                // Basic info section
                Section {
                    TextField("modelRouting.ruleName".localized(), text: $name)

                    TextField("modelRouting.targetModel".localized(), text: $targetModel)

                    Stepper(
                        value: $priority,
                        in: 1...999
                    ) {
                        HStack {
                            Text("modelRouting.priority".localized())
                            Spacer()
                            Text("\(priority)")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Toggle("modelRouting.ruleEnabled".localized(), isOn: $enabled)
                        .toggleStyle(.switch)
                } header: {
                    Text("modelRouting.ruleDetails".localized())
                }

                // Conditions section
                Section {
                    if conditions.isEmpty {
                        HStack {
                            Spacer()
                            VStack(spacing: 4) {
                                Text("modelRouting.noConditions".localized())
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Text("modelRouting.noConditionsDescription".localized())
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                    .multilineTextAlignment(.center)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 8)
                    } else {
                        ForEach($conditions) { $condition in
                            ConditionRow(condition: $condition)
                        }
                        .onDelete { indexSet in
                            conditions.remove(atOffsets: indexSet)
                        }
                    }

                    Button {
                        conditions.append(
                            ModelRoutingCondition(
                                type: "message-count",
                                operator: "greater-than",
                                value: ""
                            )
                        )
                    } label: {
                        Label("modelRouting.addCondition".localized(), systemImage: "plus.circle")
                            .font(.subheadline)
                            .foregroundStyle(.blue)
                    }
                    .buttonStyle(.plain)
                } header: {
                    Text("modelRouting.conditions".localized())
                }
            }
            .formStyle(.grouped)

            Divider()

            // Footer buttons
            HStack {
                Button("action.cancel".localized()) {
                    onDismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button(rule != nil ? "action.save".localized() : "action.add".localized()) {
                    let savedRule = ModelRoutingRule(
                        id: rule?.id ?? UUID(),
                        name: name.trimmingCharacters(in: .whitespaces),
                        conditions: conditions,
                        targetModel: targetModel.trimmingCharacters(in: .whitespaces),
                        priority: priority,
                        enabled: enabled
                    )
                    onSave(savedRule)
                    onDismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!isValid)
            }
            .padding()
        }
        .frame(width: 520, height: 560)
        .onAppear {
            if let rule {
                name = rule.name
                targetModel = rule.targetModel
                priority = rule.priority
                enabled = rule.isEnabled
                conditions = rule.conditions
            } else {
                priority = nextPriority
            }
        }
    }
}

// MARK: - Condition Row

private struct ConditionRow: View {
    @Binding var condition: ModelRoutingCondition

    /// All available condition types
    private var conditionTypes: [(value: String, label: String)] {
        [
            ("message-count", "modelRouting.condType.messageCount".localized()),
            ("last-message-length", "modelRouting.condType.lastMessageLength".localized()),
            ("total-message-length", "modelRouting.condType.totalMessageLength".localized()),
            ("last-message-contains", "modelRouting.condType.lastMessageContains".localized()),
            ("system-prompt-contains", "modelRouting.condType.systemPromptContains".localized()),
            ("has-tool-blocks", "modelRouting.condType.hasToolBlocks".localized()),
            ("has-code-blocks", "modelRouting.condType.hasCodeBlocks".localized()),
            ("requested-model-family", "modelRouting.condType.requestedModelFamily".localized()),
            ("always", "modelRouting.condType.always".localized()),
        ]
    }

    /// Operators available for the current condition type
    private var availableOperators: [(value: String, label: String)] {
        let category = operatorCategory(for: condition.type)
        switch category {
        case .numeric:
            return [
                ("greater-than", "modelRouting.op.greaterThan".localized()),
                ("less-than", "modelRouting.op.lessThan".localized()),
                ("equals", "modelRouting.op.equals".localized()),
            ]
        case .string:
            return [
                ("contains", "modelRouting.op.contains".localized()),
                ("matches", "modelRouting.op.matches".localized()),
            ]
        case .boolean:
            return [
                ("equals", "modelRouting.op.equals".localized()),
            ]
        case .none:
            return []
        }
    }

    private enum OperatorCategory {
        case numeric, string, boolean, none
    }

    private func operatorCategory(for type: String) -> OperatorCategory {
        switch type {
        case "message-count", "last-message-length", "total-message-length":
            return .numeric
        case "last-message-contains", "system-prompt-contains", "requested-model-family":
            return .string
        case "has-tool-blocks", "has-code-blocks":
            return .boolean
        case "always":
            return .none
        default:
            return .string
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Type picker
            Picker("modelRouting.conditionType".localized(), selection: $condition.type) {
                ForEach(conditionTypes, id: \.value) { item in
                    Text(item.label).tag(item.value)
                }
            }
            .onChange(of: condition.type) {
                // Reset operator when type changes
                let ops = availableOperators
                if !ops.isEmpty && !ops.contains(where: { $0.value == condition.operator }) {
                    condition.operator = ops[0].value
                }
            }

            // Operator picker (hidden for "always")
            if condition.type != "always" {
                Picker("modelRouting.conditionOperator".localized(), selection: $condition.operator) {
                    ForEach(availableOperators, id: \.value) { item in
                        Text(item.label).tag(item.value)
                    }
                }

                // Value field
                TextField("modelRouting.conditionValue".localized(), text: $condition.value)
            }
        }
        .padding(.vertical, 4)
    }
}
