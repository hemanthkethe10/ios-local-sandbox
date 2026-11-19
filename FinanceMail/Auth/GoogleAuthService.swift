import Foundation
import GoogleSignIn
import UIKit

@MainActor
final class GoogleAuthService: ObservableObject {
    @Published private(set) var userEmail: String?
    @Published private(set) var isSignedIn = false
    @Published var lastError: String?

    private let accessTokenKey = "gmail_access_token"
    private let accessTokenExpiryKey = "gmail_access_token_expiry"

    init() {
        restoreSession()
    }

    func configure() {
        guard AppConfig.isGoogleConfigured else { return }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: AppConfig.googleClientID)
    }

    func restoreSession() {
        configure()
        if let user = GIDSignIn.sharedInstance.currentUser {
            apply(user: user)
            return
        }
        GIDSignIn.sharedInstance.restorePreviousSignIn { [weak self] user, error in
            Task { @MainActor in
                if let user {
                    self?.apply(user: user)
                } else if let error {
                    self?.lastError = error.localizedDescription
                }
            }
        }
    }

    func signIn() {
        guard AppConfig.isGoogleConfigured else {
            lastError = "Add your Google iOS OAuth Client ID in Config.xcconfig and GoogleServiceConfig.plist."
            return
        }
        configure()
        guard let presenter = Self.topViewController() else {
            lastError = "Unable to find a view controller to present Google Sign-In."
            return
        }

        GIDSignIn.sharedInstance.signIn(
            withPresenting: presenter,
            hint: nil,
            additionalScopes: [AppConfig.gmailReadonlyScope]
        ) { [weak self] result, error in
            Task { @MainActor in
                if let error {
                    self?.lastError = error.localizedDescription
                    return
                }
                guard let user = result?.user else {
                    self?.lastError = "Sign-in returned no user."
                    return
                }
                self?.apply(user: user)
            }
        }
    }

    func signOut() {
        GIDSignIn.sharedInstance.signOut()
        KeychainStore.delete(accessTokenKey)
        KeychainStore.delete(accessTokenExpiryKey)
        userEmail = nil
        isSignedIn = false
    }

    func accessToken() async throws -> String {
        guard let user = GIDSignIn.sharedInstance.currentUser else {
            throw AuthError.notSignedIn
        }

        if let cached = KeychainStore.get(accessTokenKey),
           let expiryString = KeychainStore.get(accessTokenExpiryKey),
           let expiry = ISO8601DateFormatter().date(from: expiryString),
           expiry > Date().addingTimeInterval(60) {
            return cached
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            user.refreshTokensIfNeeded { refreshedUser, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let refreshedUser else {
                    continuation.resume(throwing: AuthError.tokenRefreshFailed)
                    return
                }
                Task { @MainActor in
                    self.storeToken(from: refreshedUser)
                }
                continuation.resume()
            }
        }

        guard let token = GIDSignIn.sharedInstance.currentUser?.accessToken.tokenString else {
            throw AuthError.tokenRefreshFailed
        }
        return token
    }

    func handle(url: URL) -> Bool {
        GIDSignIn.sharedInstance.handle(url)
    }

    private func apply(user: GIDGoogleUser) {
        userEmail = user.profile?.email
        isSignedIn = true
        storeToken(from: user)
        lastError = nil
    }

    private func storeToken(from user: GIDGoogleUser) {
        KeychainStore.set(user.accessToken.tokenString, forKey: accessTokenKey)
        KeychainStore.set(
            ISO8601DateFormatter().string(from: user.accessToken.expirationDate ?? Date().addingTimeInterval(3300)),
            forKey: accessTokenExpiryKey
        )
    }

    private static func topViewController(base: UIViewController? = nil) -> UIViewController? {
        let root = base ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController

        if let nav = root as? UINavigationController {
            return topViewController(base: nav.visibleViewController)
        }
        if let tab = root as? UITabBarController {
            return topViewController(base: tab.selectedViewController)
        }
        if let presented = root?.presentedViewController {
            return topViewController(base: presented)
        }
        return root
    }
}

enum AuthError: LocalizedError {
    case notSignedIn
    case tokenRefreshFailed

    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "Not signed in to Google."
        case .tokenRefreshFailed: return "Could not refresh Gmail access token."
        }
    }
}
