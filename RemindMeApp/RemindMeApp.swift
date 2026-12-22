import RemindMe
import SwiftUI

@main
struct RemindMeApp: App {
    @UIApplicationDelegateAdaptor(RemindMeAppDelegate.self) private var appDelegate
    @State private var store: ReminderStore?
    @State private var startupError: String?

    init() {
        do {
            _store = State(initialValue: try ReminderStore.makeDefault())
            _startupError = State(initialValue: nil)
        } catch {
            _store = State(initialValue: nil)
            _startupError = State(initialValue: error.localizedDescription)
        }
    }

    var body: some Scene {
        WindowGroup {
            if let store {
                ReminderListView(store: store)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundStyle(.orange)
                    Text("Couldn't load reminders")
                        .font(.headline)
                    Text(startupError ?? "The reminder store could not be opened.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
            }
        }
    }
}
