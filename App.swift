import AppKit
import SwiftUI

final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}

@MainActor final class Monitor: ObservableObject {
  @Published var summary: Summary?
  @Published var updated: Date?
  @Published var message = "Enter a key or explore a sample."
  @Published var loading = false
  @Published var demo = false
  private var key = ""
  private var resetTask: Task<Void, Never>?
  private func expireReading(_ reading: Summary) {
    resetTask?.cancel()
    resetTask = Task { [weak self] in
      let delay = max(0, reading.reset.timeIntervalSinceNow)
      do { try await Task.sleep(for: .seconds(delay)) } catch { return }
      guard let self, self.summary?.reset == reading.reset else { return }
      self.summary = nil
      self.refresh()
    }
  }
  private var generation = 0
  var connected: Bool { !key.isEmpty }
  init() {
    Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.refresh() }
    }
  }
  func disconnect() {
    resetTask?.cancel()
    generation += 1
    key = ""
    summary = nil
    updated = nil
    demo = false
    loading = false
    message = "Enter a key or explore a sample."
  }
  func sample() {
    disconnect()
    demo = true
    summary = .example
    message = "Sample data · No network requests"
  }
  func connect(_ value: String) {
    disconnect()
    key = value.trimmingCharacters(in: .whitespacesAndNewlines)
    refresh()
  }
  func refresh() {
    guard connected && !loading else { return }
    let id = generation
    let secret = key
    loading = true
    message = "Updating…"
    Task {
      let config = URLSessionConfiguration.ephemeral
      config.timeoutIntervalForRequest = 20
      config.urlCache = nil
      config.httpCookieStorage = nil
      let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
      defer {
        session.invalidateAndCancel()
        if id == generation { loading = false }
      }
      @MainActor func get(_ url: URL) async throws -> Data {
        guard id == generation else { throw CancellationError() }
        var request = URLRequest(url: url)
        request.setValue("Bearer " + secret, forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
          throw URLError(.badServerResponse)
        }
        return data
      }
      do {
        let data = try await get(URL(string: "https://api.venice.ai/api/v1/api_keys/rate_limits")!)
        let result = try reading(data, at: Date(), previous: summary)
        guard id == generation else { return }
        summary = result
        expireReading(result)
        updated = Date()
        message = "Updated " + Date().formatted(date: .abbreviated, time: .shortened)
      } catch {
        guard id == generation else { return }
        message = "Refresh failed. Check key, permissions and network."
        if let last = summary, last.expired(at: Date()) { summary = nil }
        if let updated, summary != nil {
          message += " Last reading " + updated.formatted(date: .abbreviated, time: .shortened)
        }
      }
    }
  }
}
struct Panel: View {
  @ObservedObject var monitor: Monitor
  @State private var key = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Label("VeniceBar", systemImage: "sun.horizon.fill").font(.headline)
        Spacer()
        Text(monitor.demo ? "SAMPLE" : "DIEM").font(.caption.bold()).foregroundStyle(.secondary)
      }
      if let value = monitor.summary {
        VStack(alignment: .leading, spacing: 10) {
          Text("Available DIEM").font(.callout).foregroundStyle(.secondary)
          Text(String(format: "%.4f", value.balance)).font(
            .system(size: 38, weight: .semibold, design: .rounded)
          ).monospacedDigit()
          Divider()
          LabeledContent("First balance", value: String(format: "%.4f", value.baseline))
          LabeledContent(
            "Since first reading", value: value.changeLabel)
          TimelineView(.periodic(from: .now, by: 1)) { context in
            LabeledContent("Next reset", value: value.countdown(context.date)).monospacedDigit()
          }
          Text(value.reset.formatted(date: .abbreviated, time: .shortened) + " local time").font(
            .caption
          ).foregroundStyle(.secondary)
        }.padding(16).background(Color.teal.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
        Text(
          "Balance changes include other activity and credits. The baseline resets each epoch or reconnect."
        ).font(.caption).foregroundStyle(.secondary)
      }
      if !monitor.connected && !monitor.demo {
        Text("Venice DIEM").font(.title2.bold())
        Text(
          "Use a dedicated Venice inference key with access to rate limits. The key stays in memory for this session."
        ).fixedSize(horizontal: false, vertical: true)
        SecureField("API key", text: $key)
        HStack {
          Button("Try sample") {
            key = ""
            monitor.sample()
          }
          Spacer()
          Button("Connect") {
            monitor.connect(key)
            key = ""
          }.buttonStyle(.borderedProminent).disabled(
            key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
      Text(monitor.message).font(.caption).foregroundStyle(.secondary).fixedSize(
        horizontal: false, vertical: true)
      Divider()
      HStack {
        if monitor.connected { Button("Refresh") { monitor.refresh() }.disabled(monitor.loading) }
        if monitor.demo || monitor.connected {
          Button(monitor.demo ? "Exit sample" : "Disconnect") { monitor.disconnect() }
        }
        Spacer()
        Button("Quit") { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
      }
    }.padding(20).frame(width: 350).tint(.teal)
  }
}
@main struct VeniceBarApp: App {
  @StateObject var monitor = Monitor()
  var body: some Scene {
    MenuBarExtra {
      Panel(monitor: monitor)
    } label: {
      Image(systemName: "sun.horizon.fill")
      if monitor.demo {
        Text("Sample")
      } else if let s = monitor.summary {
        Text(
          s.label + (monitor.message.hasPrefix("Refresh failed") || s.reset <= Date() ? " !" : ""))
      }
    }.menuBarExtraStyle(.window)
  }
}
