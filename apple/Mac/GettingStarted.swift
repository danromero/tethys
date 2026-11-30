import SwiftUI

/// Setup on the Mac: the splash, how this Mac reaches Farcaster, then the recovery phrase.
struct GettingStarted: View {
    private enum Step: Hashable {
        case connection(ConnectionKind)
        case signIn
    }

    @Environment(AppState.self) private var state
    @State private var path: [Step] = []

    private var session: PostingSession { state.session }

    var body: some View {
        NavigationStack(path: $path) {
            WelcomeSplash(session: session) {
                path = [Connection.isSetByLaunch ? .signIn : .connection(.neynar)]
            }
            .navigationDestination(for: Step.self) { step in
                switch step {
                case .connection(let kind):
                    ConnectionForm(setup: kind, saved: session.savedConnection) { other in
                        path.append(.connection(other))
                    } finish: { choice in
                        try session.useConnection(choice)
                        path.append(.signIn)
                    }
                case .signIn:
                    SignInView()
                }
            }
        }
        .tint(TethysStyle.action)
        .onAppear { state.settingUp = true }
        .onDisappear { state.settingUp = false }
    }
}
