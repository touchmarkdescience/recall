import AppIntents
import Flutter

struct RecallShortcutResult {
  let status: String
  var confirmation = ""
  var alerts = ""

  init(_ result: Any?) {
    if let saved = result as? [String: String], let message = saved["confirmation"] {
      status = "saved"
      confirmation = message
      alerts = saved["alerts"] ?? ""
    } else {
      status = result as? String ?? "failed"
    }
  }
}

@MainActor
final class RecallShortcutBridge {
  static let shared = RecallShortcutBridge()
  private var channel: FlutterMethodChannel?

  func attach(to messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "recall/assistant", binaryMessenger: messenger)
  }

  func create(_ details: String) async throws -> RecallShortcutResult {
    // Siri can launch a cold Flutter app. Retry only before a handler accepts
    // the request, so a slow server response cannot cause a duplicate save.
    for _ in 0..<40 {
      try Task.checkCancellation()
      if let channel {
        let response: RecallShortcutResult? = await withCheckedContinuation { continuation in
          channel.invokeMethod("create", arguments: details) { result in
            if (result as AnyObject) === FlutterMethodNotImplemented {
              continuation.resume(returning: nil)
            } else {
              continuation.resume(returning: RecallShortcutResult(result))
            }
          }
        }
        if let response { return response }
      }
      try await Task.sleep(nanoseconds: 100_000_000)
    }
    return RecallShortcutResult("starting")
  }
}

@available(iOS 16.0, *)
struct CreateInRecallIntent: AppIntent {
  static let title: LocalizedStringResource = "Create in Recall"
  static let description = IntentDescription("Save a follow-up, reminder, or meeting in Recall.")
  static let openAppWhenRun = true

  @Parameter(title: "Details", requestValueDialog: "What would you like to add to Recall?")
  var details: String

  @MainActor
  func perform() async throws -> some IntentResult & ProvidesDialog {
    var response = try await RecallShortcutBridge.shared.create(details)
    if response.status == "clarify" {
      let clarified = try await $details.requestValue(
        "Please repeat what to save and include the date and time, with AM or PM, if you want an alert."
      )
      response = try await RecallShortcutBridge.shared.create(clarified)
    }
    let dialog: IntentDialog
    switch response.status {
    case "saved":
      switch response.alerts {
      case "off":
        dialog = "\(response.confirmation) Phone alerts are turned off."
      case "check":
        dialog = "\(response.confirmation) Open Recall to check your phone alerts."
      default:
        dialog = "\(response.confirmation)"
      }
    case "signIn":
      dialog = "Open Recall and sign in before using this shortcut."
    case "clarify":
      dialog = "I couldn't find a clear action or time. Nothing was saved."
    case "busy":
      dialog = "Recall is already saving a request. Try again in a moment."
    case "starting":
      dialog = "Recall is still opening. Try again in a moment."
    default:
      dialog = "I couldn't verify the save. Check Recall before trying again."
    }
    return .result(dialog: dialog)
  }
}

@available(iOS 16.0, *)
struct RecallShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: CreateInRecallIntent(),
      phrases: [
        "Create in \(.applicationName)",
        "Add an action in \(.applicationName)"
      ],
      shortTitle: "Create in Recall",
      systemImageName: "plus.circle"
    )
  }
}
