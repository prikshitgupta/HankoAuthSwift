# HankoAuthSwift

A plug-and-play Swift Package for [Hanko](https://www.hanko.io/) authentication — email, password, passcode, and passkey flows — ready to drop into any iOS 17+ app.

## Features

- 🔐 **Complete Hanko Flow API** — login, sign-up, profile management
- 🔑 **Native Passkeys** — WebAuthn registration & sign-in via `AuthenticationServices`
- 🔒 **Keychain Storage** — secure token persistence
- 📱 **Observable ViewModels** — `@Observable` state for SwiftUI binding
- 🎯 **Delegate Callbacks** — `HankoAuthDelegate` for auth success/logout events
- 🧩 **Zero UI Coupling** — bring your own views, use the ViewModels

## Requirements

- iOS 17.0+
- Swift 5.9+
- Xcode 15+

## Installation

### Swift Package Manager

Add to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/prikshitgupta/HankoAuthSwift.git", from: "1.0.0")
]
```

Or in Xcode: **File → Add Package Dependencies** → paste the URL above.

## Quick Start

### 1. Configure

Call once at app launch (e.g. in your `App.init`):

```swift
import HankoAuthSwift

@main
struct MyApp: App {
    init() {
        HankoAuth.configure(
            url: URL(string: "https://your-hanko-instance.hanko.io")!,
            relyingPartyId: "your-domain.com"
        )
    }

    var body: some Scene {
        WindowGroup { ContentView() }
    }
}
```

### 2. Login

```swift
import HankoAuthSwift

struct LoginView: View {
    @State private var vm = HankoLoginViewModel()

    var body: some View {
        VStack {
            TextField("Email", text: $vm.email)
            
            if vm.showPasswordInput {
                SecureField("Password", text: $vm.password)
                Button("Sign In") { Task { await vm.submitPassword() } }
            } else {
                Button("Continue") { Task { await vm.submitEmail() } }
            }

            if vm.showPasscodeInput {
                TextField("Code", text: $vm.passcode)
                Button("Verify") { Task { await vm.submitPasscode() } }
            }

            if let error = vm.errorMessage {
                Text(error).foregroundStyle(.red)
            }
        }
        .task { await vm.initializeFlow() }
    }
}
```

### 3. Sign Up

```swift
@State private var vm = HankoSignUpViewModel()

// Set form fields
vm.name = "Jane"
vm.email = "jane@example.com"
vm.password = "securepassword"
vm.confirmPassword = "securepassword"

// Trigger sign-up
Task { await vm.signUp() }

// When showPasskeySetup becomes true:
Task { await vm.registerPasskey() }
```

### 4. Profile & Passkeys

```swift
@State private var vm = HankoProfileViewModel()

// Load profile data
Task { await vm.loadProfile() }

// Access user info
vm.email       // "jane@example.com"
vm.displayName // "Jane"
vm.passkeys    // [HankoWebAuthnCredential]

// Manage passkeys
Task { await vm.createPasskey() }
Task { await vm.deletePasskey(passkey) }

// Delete account
Task { await vm.deleteAccount() }
```

### 5. Delegate (Optional)

Receive auth events in your app coordinator:

```swift
class AppCoordinator: HankoAuthDelegate {
    func hankoAuthDidSucceed(token: String?, email: String?) {
        // Navigate to main app
    }

    func hankoAuthDidLogout() {
        // Navigate to login
    }

    func hankoAuthDidReceiveAppleCredential(_ credential: ASAuthorizationAppleIDCredential) {
        // Exchange Apple token with your backend
    }
}

// Wire it up
loginVM.delegate = coordinator
signUpVM.delegate = coordinator
profileVM.delegate = coordinator
```

### 6. Session State

Check auth state anywhere:

```swift
if HankoSessionManager.shared.isAuthenticated {
    // User is logged in
    let token = HankoSessionManager.shared.token
    let email = HankoSessionManager.shared.email
}

// Logout
HankoSessionManager.shared.logout()
```

## Architecture

```
HankoAuthSwift/
├── Core/
│   ├── HankoAuth.swift              # Configuration entry point
│   ├── HankoAuthDelegate.swift      # Auth event delegate protocol
│   ├── HankoClient.swift            # Flow API networking (actor)
│   ├── HankoKeychainStore.swift     # Secure token storage
│   ├── HankoPasskeyManager.swift    # WebAuthn passkey operations
│   └── HankoSessionManager.swift    # Observable auth state
├── ViewModels/
│   ├── HankoLoginViewModel.swift    # Login flow
│   ├── HankoSignUpViewModel.swift   # Registration flow
│   └── HankoProfileViewModel.swift  # Profile management
├── Models/
│   ├── HankoFlowState.swift         # Flow state + friendly errors
│   └── HankoModels.swift            # All API data types
├── Errors/
│   └── HankoError.swift             # Error types + user-friendly mappings
└── Helpers/
    ├── AnyCodable.swift             # Type-erased JSON encoding
    └── Base64URL.swift              # URL-safe Base64 encode/decode
```

## Configuration Options

```swift
HankoAuth.configure(
    url: URL(string: "https://...")!,     // Required: Hanko instance URL
    relyingPartyId: "your-domain.com",     // Required: WebAuthn RP ID
    keychainService: "com.myapp.auth",     // Optional: Keychain service ID
    enableLogging: true                     // Optional: debug logging (default: false)
)
```

## Error Handling

All errors are mapped to user-friendly messages:

```swift
do {
    try await client.executeAction(...)
} catch {
    // error.hankoUserMessage → "No internet connection. Please check your network."
    showAlert(error.hankoUserMessage)
}
```

The `HankoFlowState.friendlyError` property provides context-aware messages:
- "No account found with this email" (login identifier)
- "Incorrect password. Please try again." (password login)
- "An account with this email already exists" (registration)
- "Passkey verification failed" (WebAuthn)

## License

MIT License. See [LICENSE](LICENSE) for details.
