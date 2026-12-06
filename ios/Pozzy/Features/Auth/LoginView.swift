import SwiftUI

struct LoginView: View {
    @Environment(Auth.self) private var auth
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var field: Field?

    private enum Field { case email, password }

    private var canSubmit: Bool { !busy && !email.isEmpty && !password.isEmpty }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 10) {
                    Image(.mark)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 88, height: 88)
                        .accessibilityHidden(true)
                    Text("Pozzy")
                        .font(.largeTitle.bold())
                    Text("Sign in with your Pozzy account.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
                .padding(.bottom, 8)
                .listRowBackground(Color.clear)
            }

            Section {
                TextField("Email", text: $email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($field, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { field = .password }
                SecureField("Password", text: $password)
                    .textContentType(.password)
                    .focused($field, equals: .password)
                    .submitLabel(.go)
                    .onSubmit(signIn)
            } footer: {
                if let error {
                    Text(error).foregroundStyle(.red)
                }
            }

            Section {
                Button(action: signIn) {
                    HStack {
                        Spacer()
                        if busy { ProgressView() } else { Text("Sign in").fontWeight(.semibold) }
                        Spacer()
                    }
                }
                .disabled(!canSubmit)
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func signIn() {
        guard canSubmit else { return }
        busy = true
        error = nil
        Task {
            do {
                try await auth.signIn(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
            } catch {
                self.error = error.localizedDescription
            }
            busy = false
        }
    }
}
