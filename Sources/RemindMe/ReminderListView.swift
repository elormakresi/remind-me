import SwiftUI

public struct ReminderListView: View {
    @ObservedObject private var store: ReminderStore
    @State private var editorRoute: EditorRoute?
    @State private var actionError: String?

    public init(store: ReminderStore) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            List {
                if let issue = store.notificationIssue {
                    Section {
                        Label(issue, systemImage: "bell.badge")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }

                let upcoming = store.reminders
                    .filter { !$0.isCompleted }
                    .sorted { $0.dueAt < $1.dueAt }
                let completed = store.reminders
                    .filter(\.isCompleted)
                    .sorted { $0.dueAt > $1.dueAt }

                if upcoming.isEmpty && completed.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "checklist")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("Nothing to remember yet")
                            .font(.headline)
                        Text("Add a reminder and choose when you want a nudge.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
                    .listRowSeparator(.hidden)
                }

                if !upcoming.isEmpty {
                    Section("Upcoming") {
                        ForEach(upcoming) { reminder in
                            reminderRow(reminder)
                                .swipeActions(edge: .leading) {
                                    Button {
                                        perform { try await store.setCompleted(reminder, isCompleted: true) }
                                    } label: {
                                        Label("Done", systemImage: "checkmark")
                                    }
                                    .tint(.green)
                                }
                                .contextMenu {
                                    Button {
                                        editorRoute = .edit(reminder)
                                    } label: {
                                        Label("Edit", systemImage: "pencil")
                                    }
                                    Button {
                                        perform { try await store.snooze(reminder) }
                                    } label: {
                                        Label("Snooze 1 hour", systemImage: "clock.arrow.circlepath")
                                    }
                                }
                        }
                        .onDelete { offsets in delete(upcoming, at: offsets) }
                    }
                }

                if !completed.isEmpty {
                    Section("Completed") {
                        ForEach(completed) { reminder in
                            reminderRow(reminder)
                                .swipeActions(edge: .leading) {
                                    Button {
                                        perform { try await store.setCompleted(reminder, isCompleted: false) }
                                    } label: {
                                        Label("Reopen", systemImage: "arrow.uturn.backward")
                                    }
                                    .tint(.orange)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        perform { try await store.delete(reminder) }
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                        .onDelete { delete(completed, at: $0) }
                    }
                }
            }
            .navigationTitle("Reminders for My Wife")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        editorRoute = .create
                    } label: {
                        Label("New reminder", systemImage: "plus")
                    }
                }
            }
            .sheet(item: $editorRoute) { route in
                switch route {
                case .create:
                    ReminderEditorView(store: store)
                case let .edit(reminder):
                    ReminderEditorView(store: store, reminder: reminder)
                }
            }
            .alert("Couldn't update reminder", isPresented: Binding(
                get: { actionError != nil },
                set: { if !$0 { actionError = nil } }
            )) {
                Button("OK", role: .cancel) { actionError = nil }
            } message: {
                Text(actionError ?? "")
            }
        }
    }

    @ViewBuilder
    private func reminderRow(_ reminder: Reminder) -> some View {
        HStack(spacing: 12) {
            Button {
                perform {
                    try await store.setCompleted(reminder, isCompleted: !reminder.isCompleted)
                }
            } label: {
                Image(systemName: reminder.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(reminder.isCompleted ? .green : .secondary)
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(reminder.isCompleted ? "Reopen reminder" : "Complete reminder")

            Button {
                editorRoute = .edit(reminder)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(reminder.title)
                        .foregroundStyle(reminder.isCompleted ? .secondary : .primary)
                        .strikethrough(reminder.isCompleted)
                    Text(reminder.dueAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if !reminder.note.isEmpty {
                        Text(reminder.note)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    if reminder.repeatsUntilCompleted && !reminder.isCompleted {
                        Text("Repeats every \(reminder.repeatInterval.title) until completed (within iOS's queue limit)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let issue = store.notificationIssues[reminder.id] {
                        Text(issue)
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .lineLimit(3)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens reminder details")
        }
        .padding(.vertical, 3)
    }

    private func delete(_ reminders: [Reminder], at offsets: IndexSet) {
        for index in offsets {
            let reminder = reminders[index]
            perform { try await store.delete(reminder) }
        }
    }

    private func perform(_ action: @escaping () async throws -> Void) {
        Task {
            do {
                try await action()
            } catch {
                actionError = error.localizedDescription
            }
        }
    }

    private enum EditorRoute: Identifiable {
        case create
        case edit(Reminder)

        var id: String {
            switch self {
            case .create: return "create"
            case let .edit(reminder): return reminder.id.uuidString
            }
        }
    }
}

private struct ReminderEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: ReminderStore
    private let reminder: Reminder?
    @State private var title: String
    @State private var note: String
    @State private var dueAt: Date
    @State private var repeatsUntilCompleted: Bool
    @State private var repeatInterval: ReminderRepeatInterval
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(store: ReminderStore, reminder: Reminder? = nil) {
        self.store = store
        self.reminder = reminder
        _title = State(initialValue: reminder?.title ?? "")
        _note = State(initialValue: reminder?.note ?? "")
        _dueAt = State(initialValue: reminder?.dueAt ?? ReminderTimePreset.inOneHour.date())
        _repeatsUntilCompleted = State(initialValue: reminder?.repeatsUntilCompleted ?? true)
        _repeatInterval = State(initialValue: reminder?.repeatInterval ?? .fifteenMinutes)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Remember") {
                    TextField("What should you remember?", text: $title)
                    TextField("Add a note (optional)", text: $note, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("Remind me") {
                    DatePicker(
                        "Date and time",
                        selection: $dueAt,
                        in: Date().addingTimeInterval(60)...,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    HStack {
                        ForEach(ReminderTimePreset.allCases) { preset in
                            Button(preset.title) {
                                dueAt = preset.date()
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)
                        }
                    }
                    .buttonStyle(.plain)
                }

                Section("Follow-up notifications") {
                    Toggle("Repeat until completed", isOn: $repeatsUntilCompleted)
                    if repeatsUntilCompleted {
                        Picker("Repeat every", selection: $repeatInterval) {
                            ForEach(ReminderRepeatInterval.allCases) { interval in
                                Text(interval.title).tag(interval)
                            }
                        }
                        Text("Queues up to 63 follow-ups per reminder (fewer if other reminders use iOS's 64-notification pending limit). Follow-ups stop when the queue runs out or you mark the reminder complete. iOS can delay or suppress delivery.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(reminder == nil ? "New reminder" : "Edit reminder")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(isSaving || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        var updated = reminder ?? Reminder(title: title, dueAt: dueAt)
        updated.title = title
        updated.note = note
        updated.dueAt = dueAt
        updated.repeatsUntilCompleted = repeatsUntilCompleted
        updated.repeatInterval = repeatInterval
        Task {
            do {
                try await store.save(updated)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSaving = false
            }
        }
    }
}
