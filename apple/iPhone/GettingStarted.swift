import SwiftUI

/// Setup on iPhone: the splash, how this iPhone reaches Farcaster, then the recovery phrase.
struct GettingStarted<SignIn: View>: View {
    private enum Step: Hashable {
        case connection(ConnectionKind)
        case signIn
    }

    let session: PostingSession
    @ViewBuilder let signIn: () -> SignIn

    @State private var path: [Step] = []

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
                    signIn()
                }
            }
        }
        .tint(TethysStyle.action)
    }
}
