import AppKit
import Charts
import Security
import ServiceManagement
import SwiftUI
import UserNotifications

enum KeyStore {
  static var query: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "io.github.cmadd21mm.venicebar",
      kSecAttrAccount as String: "venice-inference",
    ]
  }
  static func save(_ key: String) -> Bool {
    var item = query
    item[kSecValueData as String] = Data(key.utf8)
    item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
  }
  static func retrieve() -> String? {
    var q = query
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var result: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
      let data = result as? Data
    else { return nil }
    return String(data: data, encoding: .utf8)
  }
  static func forget() -> Bool { SecItemDelete(query as CFDictionary) == errSecSuccess }
}

final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}

@MainActor final class Monitor: ObservableObject {
  @Published var history = History()
  @Published var summary: Summary?
  @Published var updated: Date?
  @Published var message = "Enter a key or explore a sample."
  @Published var loading = false
  @Published var demo = false
  @Published var alert: LowBalance?
  @Published var alertStatus = ""
  @Published var lastGood: Summary?
  @Published var stale = false
  @Published var requesting = false
  func enable(_ threshold: Double) {
    guard connected, !requesting, threshold.isFinite, threshold > 0 else { return }
    let id = generation
    requesting = true
    Task {
      defer { if id == generation { requesting = false } }
      do {
        let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [
          .alert, .sound,
        ])
        guard id == generation else { return }
        if granted {
          alert = LowBalance(threshold: threshold, initial: summary)
          alertStatus = "Watching for the next drop to or below this level."
        } else {
          alertStatus = "Notifications are off in System Settings."
        }
      } catch { if id == generation { alertStatus = "Could not enable notifications." } }
    }
  }
  private func notify() {
    let content = UNMutableNotificationContent()
    content.title = "VeniceBar"
    content.body = "DIEM balance reached your low-balance threshold."
    content.sound = .default
    let request = UNNotificationRequest(
      identifier: UUID().uuidString, content: content, trigger: nil)
    let id = generation
    Task {
      guard id == generation, alert != nil else { return }
      do { try await UNUserNotificationCenter.current().add(request) } catch {
        if id == generation { alertStatus = "Notification delivery failed. Check System Settings." }
      }
    }
  }
  private var key = ""
  private var resetTask: Task<Void, Never>?
  private func expireReading(_ reading: Summary) {
    resetTask?.cancel()
    resetTask = Task { [weak self] in
      let delay = max(0, reading.reset.timeIntervalSinceNow)
      do { try await Task.sleep(for: .seconds(delay)) } catch { return }
      guard let self, self.summary?.reset == reading.reset else { return }
      self.stale = true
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
    history = History()
    generation += 1
    alert = nil
    alertStatus = ""
    requesting = false
    lastGood = nil
    stale = false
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
    let example = Summary.example
    summary = example
    let now = Date()
    for (i, value) in [10.0, 9.5, 9.4, 8.66, 8.4, 8.02, 7.36].enumerated() {
      history.record(
        Summary(balance: value, reset: example.reset, baseline: 10),
        at: now.addingTimeInterval(Double(i - 6) * 180))
    }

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
        history.record(result, at: Date())
        lastGood = result
        stale = false
        if alert?.crossed(result, at: Date()) == true { notify() }
        expireReading(result)
        updated = Date()
        message = "Updated " + Date().formatted(date: .abbreviated, time: .shortened)
      } catch {
        guard id == generation else { return }
        stale = true
        message = "Refresh failed. Check key, permissions and network."
        if let last = summary, last.expired(at: Date()) { summary = nil }

      }
    }
  }
}

private let night = Color(red: 0.115, green: 0.116, blue: 0.205)
private let peach = Color(red: 1, green: 0.762, blue: 0.545)
struct Lagoon: View {
  var body: some View {
    Canvas { context, size in
      context.scaleBy(x: size.width / 360, y: size.height / 165)
      let far = Color(red: 0.48, green: 0.29, blue: 0.40)
      let water = Color(red: 0.26, green: 0.25, blue: 0.41)
      func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color) {
        context.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(color))
      }
      func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        context.fill(
          Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
          with: .color(color))
      }
      func roof(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color) {
        var path = Path()
        path.move(to: CGPoint(x: x, y: y))
        path.addLine(to: CGPoint(x: x + w / 2, y: y - h))
        path.addLine(to: CGPoint(x: x + w, y: y))
        path.closeSubpath()
        context.fill(path, with: .color(color))
      }
      disc(249, 84, 31, Color(red: 1, green: 0.892, blue: 0.60))
      for i in 0..<30 {
        let x = CGFloat(i * 12)
        let h = CGFloat(7 + (i * 7) % 13)
        rect(x, 123 - h, 13, h, far)
        roof(x, 123 - h, 13, 5, far)
      }
      // Bell tower and belfry
      rect(298, 63, 15, 61, night)
      rect(296, 60, 19, 5, night)
      rect(297, 49, 17, 12, night)
      for i in 0..<3 { rect(299 + CGFloat(i * 5), 51, 3, 7, peach) }
      roof(295, 49, 21, 27, night)
      rect(305, 19, 1, 7, night)
      // Domes and the foreground palazzi
      for (x, y, r) in [(204.0, 105.0, 13.0), (229.0, 99.0, 18.0), (254.0, 106.0, 11.0)] {
        disc(x, y, r, night)
        rect(x - r, y, r * 2, 124 - y, night)
        rect(x - 2, y - r - 6, 4, 9, night)
        disc(x, y - r - 7, 2, night)
      }
      for i in 0..<18 {
        let x = CGFloat(149 + i * 12)
        let h = CGFloat(4 + (i * 5) % 11)
        rect(x, 124 - h, 12, h, night)
        if i % 3 != 0 { rect(x + 3, 120 - h, 2, 3, peach) }
      }
      rect(0, 123, 360, 42, water)
      for i in 0..<11 {
        let y = CGFloat(124 + i * 4)
        rect(CGFloat(236 + (i * 11) % 14), y, CGFloat(24 - i * 2), 1.6, peach.opacity(0.85))
        rect(CGFloat((i * 79) % 345), y, CGFloat(16 + (i * 7) % 24), 1.4, night.opacity(0.7))
      }
      for x in [28.0, 38.0, 72.0, 330.0, 347.0] { rect(x, 111, 2, 27, night) }
    }.background(
      LinearGradient(
        colors: [
          Color(red: 0.66, green: 0.59, blue: 0.79), Color(red: 0.98, green: 0.64, blue: 0.54),
          peach,
        ], startPoint: .top, endPoint: .bottom)
    ).accessibilityHidden(true)
  }
}
struct Panel: View {
  @ObservedObject var monitor: Monitor
  @State private var key = ""
  @State private var threshold = "2"
  @State private var remember = false
  @State private var deleting = false
  @State private var settingsMessage = ""
  @AppStorage("compact") private var compact = false

  var body: some View {
    ViewThatFits(in: .vertical) {
      content
      ScrollView { content }
    }.frame(width: 360).frame(maxHeight: max(300, (NSScreen.main?.visibleFrame.height ?? 910) - 90))
      .background(night)
  }
  private var content: some View {
    VStack(alignment: .leading, spacing: 0) {
      ZStack(alignment: .topLeading) {
        Lagoon()
        VStack(alignment: .leading, spacing: 2) {
          HStack {
            Text("VeniceBar").font(.system(size: 20, weight: .semibold, design: .serif))
            if monitor.demo { Text("SAMPLE").font(.caption.bold()).tracking(1) }
          }
          if let value = monitor.summary {
            Text(String(format: "%.4f", value.balance)).font(
              .system(size: 38, weight: .medium, design: .serif)
            ).monospacedDigit().lineLimit(1).minimumScaleFactor(0.45).frame(
              width: 175, alignment: .leading)
            Text(monitor.stale ? "LAST DIEM" : "AVAILABLE DIEM").font(.caption.bold()).tracking(1.3)
          }
        }.foregroundStyle(night).padding(.horizontal, 22).padding(.top, 16)
      }.frame(height: 165)
      VStack(alignment: .leading, spacing: 16) {
        if monitor.stale, let last = monitor.lastGood, let time = monitor.updated {
          VStack(alignment: .leading, spacing: 4) {
            Text("Last successful reading · " + last.label).font(.headline)
            Text(
              time.formatted(date: .abbreviated, time: .standard)
                + (monitor.summary == nil ? " · expired" : " · stale")
            ).font(.callout)
          }.foregroundStyle(peach).accessibilityElement(children: .combine)
        }
        if let value = monitor.summary {
          TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack {
              VStack(alignment: .leading, spacing: 5) {
                Text("Next reset").font(.headline)
                Text(value.reset.formatted(date: .abbreviated, time: .shortened) + " local time")
                  .font(
                    .caption
                  ).foregroundStyle(Color.white.opacity(0.76))
              }
              Spacer()
              Text(value.countdown(context.date)).font(
                .system(size: 24, weight: .medium, design: .monospaced)
              ).foregroundStyle(peach).accessibilityHidden(true)
            }
          }
          Divider()
          HStack {
            Text("First balance")
            Spacer()
            Text(String(format: "%.4f DIEM", value.baseline)).monospacedDigit()
          }
          HStack {
            Text("Since first reading")
            Spacer()
            Text(value.changeLabel).monospacedDigit()
          }
          if monitor.history.points.count > 1 {
            VStack(alignment: .leading, spacing: 6) {
              Text("Session · up to seven days").font(.caption.bold())
              Chart(monitor.history.points, id: \.time) { p in
                LineMark(
                  x: .value("Time", p.time), y: .value("DIEM", p.amount),
                  series: .value("Reset", p.reset)
                ).foregroundStyle(peach)
              }.chartYScale(domain: .automatic(includesZero: false)).frame(height: 76)
              if !monitor.stale, let time = monitor.history.depletion {
                Text(
                  "At this pace · empty around " + time.formatted(date: .omitted, time: .shortened)
                ).foregroundStyle(peach).font(.caption)
              }
            }
          }
          Text("Includes other activity and credits. The baseline resets each epoch or reconnect.")
            .font(.caption).foregroundStyle(Color.white.opacity(0.76))
        }
        if monitor.connected || monitor.demo {
          HStack {
            Text("Alert at DIEM").font(.callout)
            TextField("2", text: $threshold).frame(width: 64).disabled(
              monitor.alert != nil || monitor.requesting || monitor.demo)
            Spacer()
            if monitor.alert != nil {
              Button("Turn off") {
                monitor.alert = nil
                monitor.alertStatus = ""
              }
            } else {
              Button("Enable") { if let n = Double(threshold) { monitor.enable(n) } }.disabled(
                monitor.demo || monitor.requesting
                  || !(Double(threshold).map { $0.isFinite && $0 > 0 } ?? false))
            }
          }
          Text(
            monitor.demo
              ? "Alerts are disabled in the sample."
              : monitor.alertStatus.isEmpty
                ? "Optional local notification for this session." : monitor.alertStatus
          ).font(.caption).fixedSize(horizontal: false, vertical: true)
        }
        if !monitor.connected && !monitor.demo {
          Text("Venice DIEM").font(.title2.bold())
          Text(
            "Use a dedicated Venice inference key with access to rate limits. Saving in the login Keychain is optional."
          ).fixedSize(horizontal: false, vertical: true)
          SecureField("API key", text: $key)
          Toggle("Save this key in Keychain", isOn: $remember)
          HStack {
            Button("Use saved key") {
              guard let saved = KeyStore.retrieve(), !saved.isEmpty else {
                settingsMessage = "Saved key unavailable."
                return
              }
              key = ""
              settingsMessage = ""
              monitor.connect(saved)
            }
            Button("Forget saved key") { deleting = true }.confirmationDialog(
              "Remove the saved Venice key?", isPresented: $deleting
            ) {
              Button("Remove", role: .destructive) {
                settingsMessage = KeyStore.forget() ? "Removed." : "Could not remove a saved key."
              }
            }
          }
          HStack {
            Button("Try sample") {
              key = ""
              monitor.sample()
            }
            Spacer()
            Button("Connect") {
              settingsMessage = ""
              if remember {
                settingsMessage =
                  KeyStore.save(key.trimmingCharacters(in: .whitespacesAndNewlines))
                  ? "Saved in Keychain."
                  : "Key not saved. Forget an existing key before replacing it."
                remember = false
              }
              monitor.connect(key)
              key = ""
            }.buttonStyle(.borderedProminent).disabled(
              key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          }
        }
        if !monitor.demo {
          DisclosureGroup("Preferences") {
            Toggle("Show only the menu bar icon", isOn: $compact)
            Button("Toggle launch at login") {
              do {
                let service = SMAppService.mainApp
                if service.status == .enabled {
                  try service.unregister()
                  settingsMessage = "Launch at login off."
                } else {
                  try service.register()
                  settingsMessage =
                    service.status == .enabled
                    ? "Launch at login on." : "Check Login Items in System Settings."
                }
              } catch { settingsMessage = "Move VeniceBar to Applications and check Login Items." }
            }
          }
          if !settingsMessage.isEmpty { Text(settingsMessage).font(.caption) }
        }
        Text(monitor.message).font(.caption).foregroundStyle(Color.white.opacity(0.76)).fixedSize(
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
      }.padding(22)
    }.frame(width: 360).background(night).foregroundStyle(Color.white).environment(
      \.colorScheme, .dark)
  }
}
@main struct VeniceBarApp: App {
  @StateObject var monitor = Monitor()
  @AppStorage("compact") private var compact = false
  var body: some Scene {
    MenuBarExtra {
      Panel(monitor: monitor)
    } label: {
      Image(systemName: "sun.horizon.fill")
      if monitor.demo {
        Text("Sample")
      } else if !compact, let s = monitor.summary {
        Text(
          s.label + (monitor.message.hasPrefix("Refresh failed") || s.reset <= Date() ? " !" : ""))
      }
    }.menuBarExtraStyle(.window)
  }
}
