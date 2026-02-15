//
//  HankoAuthDelegate.swift
//  HankoAuthSwift
//
//  Delegate protocol for auth flow callbacks
//

import AuthenticationServices

/// Delegate for receiving auth flow events from HankoAuthSwift ViewModels.
///
/// Implement this in your app to handle authentication success, logout, and Apple Sign-In.
@MainActor
public protocol HankoAuthDelegate: AnyObject {
    /// Called when login or sign-up completes successfully.
    func hankoAuthDidSucceed(token: String?, email: String?)

    /// Called when the user signs out.
    func hankoAuthDidLogout()

    /// Called to handle Apple Sign-In credential exchange with Hanko (third-party flow).
    func hankoAuthDidReceiveAppleCredential(_ credential: ASAuthorizationAppleIDCredential)
}

/// Default implementations — all optional.
public extension HankoAuthDelegate {
    func hankoAuthDidSucceed(token: String?, email: String?) {}
    func hankoAuthDidLogout() {}
    func hankoAuthDidReceiveAppleCredential(_ credential: ASAuthorizationAppleIDCredential) {}
}
