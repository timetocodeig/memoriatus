import SwiftUI

enum Mode: String, CaseIterable {
    case classic = "Classic"
    case palace = "Memory Palace"
}

struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var mode: Mode = .classic
    @State private var expanded: Set<UUID> = []
    @State private var showAddApp = false
    @State private var addProfileApp: AppEntry? = nil
    @State private var testTarget: Store.Target? = nil
    @State private var search = ""
    @State private var editProfile: Store.Target? = nil
    @State private var confirmDeleteApp: AppEntry? = nil

    var body: some View {
        VStack(spacing: 0) {
            header
            if let error = store.loadError {
                Text(error)
                    .font(.callout)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.15))
            }
            if mode == .classic {
                statsBar
                classic
            } else {
                PalaceView { appID, profileID in
                    testTarget = store.target(appID: appID, profileID: profileID)
                }
                .overlay(alignment: .bottom) {
                    Text("W A S D to walk · drag to look · click a door to recall")
                        .font(.callout.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(.black.opacity(0.55))
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                        .padding(.bottom, 14)
                }
            }
        }
        .frame(minWidth: 860, minHeight: 600)
        .preferredColorScheme(.dark)
        .onAppear { store.loadIfNeeded() }
        .background(Color(red: 0.045, green: 0.035, blue: 0.04))
        .sheet(isPresented: $showAddApp) { AddAppSheet() }
        .sheet(item: $addProfileApp) { app in AddProfileSheet(app: app) }
        .sheet(item: $testTarget) { target in TestSheet(target: target) }
        .sheet(item: $editProfile) { target in EditProfileSheet(target: target) }
        .confirmationDialog("Delete this app and all its profiles?",
                            isPresented: Binding(get: { confirmDeleteApp != nil },
                                                 set: { if !$0 { confirmDeleteApp = nil } }),
                            titleVisibility: .visible) {
            Button("Delete app", role: .destructive) {
                if let app = confirmDeleteApp { store.deleteApp(app) }
                confirmDeleteApp = nil
            }
            Button("Cancel", role: .cancel) { confirmDeleteApp = nil }
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            Text("Memoriatus")
                .font(.system(size: 38, weight: .black, design: .serif))
                .foregroundStyle(LinearGradient(
                    colors: [Color(red: 0.92, green: 0.16, blue: 0.14),
                             Color(red: 0.98, green: 0.78, blue: 0.28)],
                    startPoint: .leading, endPoint: .trailing))
                .shadow(color: Color(red: 0.92, green: 0.16, blue: 0.14).opacity(0.55), radius: 12)
            Picker("", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 280)
            Spacer()
            Button("Test random") { testTarget = store.randomTarget(dueOnly: false) }
                .keyboardShortcut("t", modifiers: .command)
                .disabled(store.allTargets.isEmpty)
            Button("Due today (\(store.dueTargets.count))") { testTarget = store.randomTarget(dueOnly: true) }
                .disabled(store.dueTargets.isEmpty)
            Button("+ App") { showAddApp = true }
                .keyboardShortcut("n", modifiers: .command)
                .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .background(Color(red: 0.045, green: 0.035, blue: 0.04))
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [Color(red: 0.92, green: 0.16, blue: 0.14),
                                    Color(red: 0.98, green: 0.78, blue: 0.28)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(height: 4)
        }
    }

    private var statsBar: some View {
        HStack(spacing: 18) {
            Text("\(store.vault.apps.count) apps")
            Text("\(store.allTargets.count) profiles")
            Text("\(store.dueTargets.count) due today")
            if let best = store.allTargets.map(\.profile.streak).max(), best > 0 {
                Text("best streak \(best)")
            }
            Spacer()
            TextField("Search apps and profiles", text: $search)
                .textFieldStyle(.roundedBorder)
                .frame(width: 240)
        }
        .font(.callout.weight(.semibold))
        .foregroundColor(Color(red: 0.85, green: 0.78, blue: 0.62))
        .padding(.horizontal, 18).padding(.vertical, 8)
        .background(Color(red: 0.045, green: 0.035, blue: 0.04))
        .overlay(alignment: .bottom) {
            Color(red: 0.98, green: 0.78, blue: 0.28).opacity(0.35).frame(height: 1)
        }
    }

    private var visibleApps: [AppEntry] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return store.vault.apps }
        return store.vault.apps.filter { app in
            app.name.lowercased().contains(q)
                || app.profiles.contains { $0.name.lowercased().contains(q) || $0.email.lowercased().contains(q) }
        }
    }

    private var classic: some View {
        ScrollView {
            VStack(spacing: 14) {
                if store.vault.apps.isEmpty {
                    VStack(spacing: 10) {
                        Text("Nothing here yet.")
                            .font(.title2.weight(.bold))
                        Text("Add an app, add a profile with its password, then come back and prove you remember it. The password itself is never stored, only a hash that can check your answer.")
                            .multilineTextAlignment(.center)
                            .foregroundColor(Color(red: 0.85, green: 0.78, blue: 0.62))
                            .frame(maxWidth: 480)
                        Button("Add your first app") { showAddApp = true }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                    }
                    .padding(.top, 90)
                }
                ForEach(visibleApps) { app in
                    appCard(app)
                }
            }
            .padding(18)
            .frame(maxWidth: 780)
            .frame(maxWidth: .infinity)
        }
        .background(Color(red: 0.045, green: 0.035, blue: 0.04))
    }

    private func appCard(_ app: AppEntry) -> some View {
        let color = Palette.color(app.colorIndex)
        let isOpen = expanded.contains(app.id)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Circle().fill(color).frame(width: 26, height: 26)
                    .overlay(Circle().stroke(.black.opacity(0.15), lineWidth: 1))
                Text(app.name).font(.title3.weight(.bold)).foregroundColor(Color.white)
                Text("\(app.profiles.count) profile\(app.profiles.count == 1 ? "" : "s")")
                    .foregroundColor(Color(red: 0.85, green: 0.78, blue: 0.62))
                let due = app.profiles.filter { $0.isDue }.count
                if due > 0 {
                    Text("\(due) due")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color(red: 0.92, green: 0.16, blue: 0.14)).foregroundColor(.white)
                        .clipShape(Capsule())
                }
                Spacer()
                Button("+ Profile") { addProfileApp = app }
                Button(isOpen ? "Hide" : "Show") {
                    if isOpen { expanded.remove(app.id) } else { expanded.insert(app.id) }
                }
                Menu("…") {
                    Button("Delete app", role: .destructive) { confirmDeleteApp = app }
                }
                .frame(width: 44)
            }
            .padding(14)
            if isOpen {
                Divider()
                if app.profiles.isEmpty {
                    Text("No profiles yet. Add one and set its password.")
                        .foregroundColor(Color(red: 0.85, green: 0.78, blue: 0.62))
                        .padding(14)
                }
                ForEach(app.profiles) { profile in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.name).font(.body.weight(.semibold)).foregroundColor(Color.white)
                            if !profile.email.isEmpty {
                                Text(profile.email).font(.callout).foregroundColor(Color(red: 0.85, green: 0.78, blue: 0.62))
                            }
                        }
                        Spacer()
                        Text("streak \(profile.streak) · \(profile.dueLabel)")
                            .font(.callout).foregroundColor(Color(red: 0.85, green: 0.78, blue: 0.62))
                        Button("Test me") {
                            testTarget = Store.Target(app: app, profile: profile)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(color)
                        Menu("…") {
                            Button("Change password") {
                                editProfile = Store.Target(app: app, profile: profile)
                            }
                            Button("Delete profile", role: .destructive) {
                                store.deleteProfile(appID: app.id, profileID: profile.id)
                            }
                        }
                        .frame(width: 44)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    if profile.id != app.profiles.last?.id { Divider().padding(.leading, 14) }
                }
            }
        }
        .background(Color(red: 0.10, green: 0.08, blue: 0.09))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18)
            .stroke(color, lineWidth: 2.5))
        .shadow(color: color.opacity(0.75), radius: 14, x: 0, y: 0)
    }
}

struct AddAppSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add an app").font(.system(size: 24, weight: .black, design: .serif)).foregroundColor(.white)
            TextField("App or site name, e.g. GitHub", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Add") { save() }
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 380)
    }

    private func save() {
        store.addApp(name: name)
        dismiss()
    }
}

struct AddProfileSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let app: AppEntry
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var saving = false

    private var valid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !password.isEmpty && password == confirm
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New profile in \(app.name)").font(.system(size: 24, weight: .black, design: .serif)).foregroundColor(.white)
            TextField("Profile name", text: $name).textFieldStyle(.roundedBorder)
            TextField("Email or username (optional)", text: $email).textFieldStyle(.roundedBorder)
            SecureField("Password", text: $password).textFieldStyle(.roundedBorder)
            SecureField("Password again", text: $confirm).textFieldStyle(.roundedBorder)
            if !confirm.isEmpty && password != confirm {
                Text("Passwords do not match.").foregroundColor(.red).font(.callout)
            }
            Text("Only a salted hash is stored. Memoriatus can check your memory later, but it can never show you this password. If you forget it for good, reset it at \(app.name) and update the profile by deleting and re-adding it.")
                .font(.callout).foregroundColor(Color(red: 0.85, green: 0.78, blue: 0.62))
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button(saving ? "Hashing…" : "Save profile") { save() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!valid || saving)
            }
        }
        .padding(22)
        .frame(width: 420)
    }

    private func save() {
        saving = true
        let appID = app.id, n = name, e = email, p = password
        // Hashing is deliberately slow; keep it off the main thread by
        // precomputing the verifier in Store.addProfile's caller path.
        Task.detached(priority: .userInitiated) {
            let verifier = PasswordHash.makeVerifier(password: p)
            await MainActor.run {
                store.addProfile(appID: appID, name: n, email: e, verifier: verifier)
                dismiss()
            }
        }
    }
}

struct TestSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var target: Store.Target
    @State private var answer = ""
    @State private var result: Bool? = nil
    @State private var checking = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 16) {
            Circle().fill(Palette.color(target.app.colorIndex)).frame(width: 44, height: 44)
            Text(target.app.name).font(.system(size: 32, weight: .black, design: .serif)).foregroundColor(.white)
            Text(target.profile.name).font(.title3)
            if !target.profile.email.isEmpty {
                Text(target.profile.email).foregroundColor(Color(red: 0.85, green: 0.78, blue: 0.62))
            }
            Text("Type the password from memory.")
                .foregroundColor(Color(red: 0.85, green: 0.78, blue: 0.62))
            SecureField("Password", text: $answer)
                .textFieldStyle(.roundedBorder)
                .frame(width: 320)
                .focused($focused)
                .onSubmit(check)
                .disabled(result != nil || checking)
            if let result {
                Text(result ? "Correct. It comes back later." : "Wrong. It comes back today. The password stays hidden.")
                    .font(.headline)
                    .foregroundColor(result ? .green : .red)
            }
            HStack(spacing: 12) {
                Button("Close") { dismiss() }
                if result == nil {
                    Button(checking ? "Checking…" : "Check") { check() }
                        .buttonStyle(.borderedProminent)
                        .disabled(answer.isEmpty || checking)
                } else {
                    Button("Next random") { next() }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.allTargets.count < 2)
                }
            }
        }
        .padding(28)
        .frame(width: 460)
        .onAppear { focused = true }
    }

    private func check() {
        guard result == nil, !answer.isEmpty else { return }
        checking = true
        let profile = target.profile, guess = answer
        Task.detached(priority: .userInitiated) {
            let ok = PasswordHash.verify(password: guess, profile: profile)
            await MainActor.run {
                checking = false
                result = ok
                store.recordResult(appID: target.app.id, profileID: target.profile.id, correct: ok)
            }
        }
    }

    private func next() {
        if let next = store.allTargets.filter({ $0.id != target.id }).randomElement() {
            target = next
            answer = ""
            result = nil
            focused = true
        }
    }
}


struct EditProfileSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let target: Store.Target
    @State private var password = ""
    @State private var confirm = ""
    @State private var saving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New password for \(target.profile.name)").font(.title2.weight(.bold))
            Text("Use this after resetting the password at \(target.app.name). The streak resets, since it is a new password to learn.")
                .font(.callout).foregroundColor(Color(red: 0.85, green: 0.78, blue: 0.62))
            SecureField("New password", text: $password).textFieldStyle(.roundedBorder)
            SecureField("New password again", text: $confirm).textFieldStyle(.roundedBorder)
            if !confirm.isEmpty && password != confirm {
                Text("Passwords do not match.").foregroundColor(.red).font(.callout)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button(saving ? "Hashing…" : "Save") { save() }
                    .buttonStyle(.borderedProminent)
                    .disabled(password.isEmpty || password != confirm || saving)
            }
        }
        .padding(22)
        .frame(width: 420)
    }

    private func save() {
        saving = true
        let p = password, appID = target.app.id, profileID = target.profile.id
        Task.detached(priority: .userInitiated) {
            let verifier = PasswordHash.makeVerifier(password: p)
            await MainActor.run {
                store.changePassword(appID: appID, profileID: profileID, verifier: verifier)
                dismiss()
            }
        }
    }
}
