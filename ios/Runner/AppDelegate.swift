import Flutter
import UIKit
import WebKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private static let cookieChannelName = "tj.samad.samad_app/cookies"
  private static let getRawCookieHeaderMethod = "getRawCookieHeader"
  private static let printChannelName = "tj.samad.samad_app/print"
  private static let printHtmlMethod = "printHtml"
  private static let maxPrintHtmlBytes = 4 * 1024 * 1024
  private static let maxJobNameLength = 80
  private static let defaultJobName = "Samad Document"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()

    let cookieChannel = FlutterMethodChannel(
      name: Self.cookieChannelName,
      binaryMessenger: messenger
    )
    cookieChannel.setMethodCallHandler { [weak self] call, result in
      guard call.method == Self.getRawCookieHeaderMethod else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let self = self else {
        result(nil)
        return
      }
      let args = call.arguments as? [String: Any]
      let rawUrl = args?["url"] as? String
      self.handleGetRawCookieHeader(rawUrl: rawUrl, result: result)
    }

    let printChannel = FlutterMethodChannel(
      name: Self.printChannelName,
      binaryMessenger: messenger
    )
    printChannel.setMethodCallHandler { [weak self] call, result in
      guard call.method == Self.printHtmlMethod else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let self = self else {
        result(false)
        return
      }
      let args = call.arguments as? [String: Any]
      let html = args?["html"] as? String
      let jobName = args?["jobName"] as? String
      self.handlePrintHtml(html: html, jobName: jobName, result: result)
    }
  }

  private func handleGetRawCookieHeader(rawUrl: String?, result: @escaping FlutterResult) {
    guard let components = Self.validateCookieURL(rawUrl),
          let scheme = components.scheme?.lowercased(),
          let host = components.host?.lowercased() else {
      result(FlutterError(
        code: "INVALID_URL",
        message: "Unsupported or invalid URL for cookie lookup",
        details: nil
      ))
      return
    }

    let requestPath = components.path.isEmpty ? "/" : components.path
    let isSecureRequest = scheme == "https"
    let now = Date()

    DispatchQueue.main.async {
      WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
        var pairs: [String] = []
        pairs.reserveCapacity(cookies.count)

        // Never log URL or cookie values.
        for cookie in cookies {
          if let expiresDate = cookie.expiresDate, expiresDate <= now {
            continue
          }
          if cookie.isSecure && !isSecureRequest {
            continue
          }
          if !Self.domainMatches(host: host, cookieDomain: cookie.domain.lowercased()) {
            continue
          }
          let cookiePath = cookie.path.isEmpty ? "/" : cookie.path
          if !Self.pathMatches(requestPath: requestPath, cookiePath: cookiePath) {
            continue
          }
          guard Self.isSafeCookieToken(cookie.name, allowEmpty: false),
                Self.isSafeCookieToken(cookie.value, allowEmpty: true) else {
            continue
          }
          pairs.append("\(cookie.name)=\(cookie.value)")
        }

        result(pairs.isEmpty ? nil : pairs.joined(separator: "; "))
      }
    }
  }

  private func handlePrintHtml(
    html: String?,
    jobName: String?,
    result: @escaping FlutterResult
  ) {
    guard let html = html,
          !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      result(FlutterError(
        code: "INVALID_HTML",
        message: "Printable HTML must not be empty",
        details: nil
      ))
      return
    }

    guard html.utf8.count <= Self.maxPrintHtmlBytes else {
      result(FlutterError(
        code: "HTML_TOO_LARGE",
        message: "Printable HTML exceeds 4 MB limit",
        details: nil
      ))
      return
    }

    let safeJobName = Self.sanitizeJobName(jobName)

    DispatchQueue.main.async {
      guard UIPrintInteractionController.isPrintingAvailable else {
        result(false)
        return
      }

      let printController = UIPrintInteractionController.shared
      let printInfo = UIPrintInfo(dictionary: nil)
      printInfo.outputType = .general
      printInfo.jobName = safeJobName
      printController.printInfo = printInfo

      let formatter = UIMarkupTextPrintFormatter(markupText: html)
      printController.printFormatter = formatter

      let presented: Bool
      if UIDevice.current.userInterfaceIdiom == .pad,
         let hostView = Self.activeRootView() {
        let anchor = CGRect(
          x: hostView.bounds.midX,
          y: hostView.bounds.midY,
          width: 1,
          height: 1
        )
        presented = printController.present(
          from: anchor,
          in: hostView,
          animated: true,
          completionHandler: nil
        )
      } else {
        presented = printController.present(animated: true, completionHandler: nil)
      }
      result(presented)
    }
  }

  private static func validateCookieURL(_ rawUrl: String?) -> URLComponents? {
    guard let rawUrl = rawUrl, !rawUrl.isEmpty else {
      return nil
    }
    if rawUrl.unicodeScalars.contains(where: { scalar in
      scalar.value < 0x20 || scalar.value == 0x7f || CharacterSet.whitespacesAndNewlines.contains(scalar)
    }) {
      return nil
    }
    guard let components = URLComponents(string: rawUrl),
          let scheme = components.scheme?.lowercased(),
          let host = components.host,
          !host.isEmpty,
          components.user == nil,
          components.password == nil else {
      return nil
    }
    #if DEBUG
    guard scheme == "https" || scheme == "http" else { return nil }
    #else
    guard scheme == "https" else { return nil }
    #endif
    return components
  }

  private static func domainMatches(host: String, cookieDomain: String) -> Bool {
    guard !cookieDomain.isEmpty else { return false }
    if cookieDomain.hasPrefix(".") {
      let bareDomain = String(cookieDomain.dropFirst())
      return !bareDomain.isEmpty && (host == bareDomain || host.hasSuffix(cookieDomain))
    }
    return host == cookieDomain
  }

  private static func pathMatches(requestPath: String, cookiePath: String) -> Bool {
    if requestPath == cookiePath {
      return true
    }
    guard requestPath.hasPrefix(cookiePath) else {
      return false
    }
    if cookiePath.hasSuffix("/") {
      return true
    }
    let nextIndex = requestPath.index(requestPath.startIndex, offsetBy: cookiePath.count)
    return nextIndex < requestPath.endIndex && requestPath[nextIndex] == "/"
  }

  private static func isSafeCookieToken(_ value: String, allowEmpty: Bool) -> Bool {
    if value.isEmpty {
      return allowEmpty
    }
    return !value.unicodeScalars.contains(where: { scalar in
      scalar.value < 0x20 || scalar.value == 0x7f || scalar == ";"
    })
  }

  private static func sanitizeJobName(_ raw: String?) -> String {
    guard let raw = raw else { return defaultJobName }
    let invalid = CharacterSet.controlCharacters
      .union(CharacterSet(charactersIn: "\\/:*?\"<>|"))
    let filtered = String(raw.unicodeScalars.map { invalid.contains($0) ? Character(" ") : Character($0) })
    let collapsed = filtered
      .split(whereSeparator: { $0.isWhitespace })
      .joined(separator: " ")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if collapsed.isEmpty {
      return defaultJobName
    }
    return String(collapsed.prefix(maxJobNameLength)).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func activeRootView() -> UIView? {
    let windowScenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let activeScene = windowScenes.first(where: { $0.activationState == .foregroundActive }) ?? windowScenes.first
    let keyWindow = activeScene?.windows.first(where: { $0.isKeyWindow }) ?? activeScene?.windows.first
    return keyWindow?.rootViewController?.view
  }
}
