import SwiftUI

/// The Pipeline tab (handoff 15f / 15p; web network.16ahead.com/pipeline):
/// contacts grouped into the same 8 stages the contact editor's status uses,
/// one lane at a time on the phone, with Move on every contact. Health rings
/// on top match the web's: late-stage momentum, closed won, early-stage volume.
struct PipelineView: View {
    @ObservedObject var store: ContactStore
    /// Opens the Contacts tab filtered to a stage.
    let onShowInContacts: (String) -> Void
    @State private var path: [String] = []
    @State private var stage: String?
    @State private var moving: Set<String> = []
    @State private var moved: String?
    @State private var moveError: String?

    private static let early = ["Lead Generation", "Qualification"]
    private static let late = ["Negotiation", "Closing", "Post-Sale", "Closed Won"]

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle("Pipeline")
                .refreshable { await store.refresh() }
                .task { await store.loadIfNeeded() }
                .navigationDestination(for: String.self) { contactId in
                    ContactDetailView(contactId: contactId, store: store)
                }
                .alert("Couldn't move", isPresented: Binding(get: { moveError != nil }, set: { if !$0 { moveError = nil } })) {
                    Button("OK") { moveError = nil }
                } message: {
                    Text(moveError ?? "")
                }
        }
    }

    // MARK: - Data

    /// Contacts per stage, in stage order. Contacts with no status or a
    /// status outside the 8 stages aren't in the pipeline (same as the web).
    private var lanes: [(name: String, contacts: [ContactSummary])] {
        let byStatus = Dictionary(grouping: store.contacts.filter { !$0.isSelf }, by: \.status)
        return PipelineStage.all.map { name in
            (name, (byStatus[name] ?? []).sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending })
        }
    }

    private func currentStage(_ lanes: [(name: String, contacts: [ContactSummary])]) -> String {
        if let stage { return stage }
        return lanes.first { !$0.contacts.isEmpty }?.name ?? PipelineStage.all[0]
    }

    // MARK: - Views

    @ViewBuilder
    private var content: some View {
        let lanes = self.lanes
        let total = lanes.reduce(0) { $0 + $1.contacts.count }
        if !store.hasLoadedOnce && store.isLoading {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if total == 0 {
            emptyState
        } else {
            let selected = currentStage(lanes)
            let lane = lanes.first { $0.name == selected }?.contacts ?? []
            List {
                Section {
                    meters(lanes: lanes, total: total)
                        .listRowSeparator(.hidden)
                    stagePicker(lanes: lanes, selected: selected)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                }
                Section {
                    if lane.isEmpty {
                        Text("No contacts in \(selected) yet. Use Move on a contact to bring them here.")
                            .font(.subheadline)
                            .foregroundStyle(RT.muted)
                            .padding(.vertical, 8)
                    }
                    ForEach(lane) { contact in
                        row(contact)
                    }
                } header: {
                    HStack {
                        Text("\(selected) · \(lane.count)")
                        Spacer()
                        if !lane.isEmpty {
                            Button("See in Contacts") { onShowInContacts(selected) }
                                .font(.footnote.weight(.semibold))
                        }
                    }
                    .textCase(nil)
                }
                if !store.errorMessage.isEmpty {
                    Text(store.errorMessage).font(.footnote).foregroundStyle(RT.tintRed.fg)
                }
            }
            .listStyle(.plain)
        }
    }

    private func meters(lanes: [(name: String, contacts: [ContactSummary])], total: Int) -> some View {
        let count = { (names: [String]) in lanes.filter { names.contains($0.name) }.reduce(0) { $0 + $1.contacts.count } }
        let pct = { (n: Int) in total == 0 ? 0 : Double(n) / Double(total) * 100 }
        let late = count(Self.late), won = count(["Closed Won"]), early = count(Self.early)
        return HStack(spacing: 10) {
            PipelineMeter(label: "Late-stage momentum", value: pct(late), detail: "\(late) in Negotiation or later", color: Self.tierColor(pct(late)))
            PipelineMeter(label: "Closed won", value: pct(won), detail: "\(won) closed won", color: Self.tierColor(pct(won)))
            PipelineMeter(label: "Early-stage volume", value: pct(early), detail: "\(early) in Lead Generation or Qualification", color: RT.blue)
        }
        .padding(.vertical, 4)
    }

    /// Ring color: green 70%+, amber 40%+, red below (the web's tiers).
    private static func tierColor(_ value: Double) -> Color {
        value >= 70 ? RT.tintGreen.fg : value >= 40 ? RT.tintYellow.fg : RT.tintRed.fg
    }

    private func stagePicker(lanes: [(name: String, contacts: [ContactSummary])], selected: String) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(lanes, id: \.name) { lane in
                        let isOn = lane.name == selected
                        let tint = RT.statusTint(lane.name)
                        Button {
                            withAnimation(.snappy) { stage = lane.name }
                        } label: {
                            HStack(spacing: 6) {
                                Text(lane.name)
                                Text("\(lane.contacts.count)")
                                    .monospacedDigit()
                                    .opacity(0.75)
                            }
                            .font(.system(size: 14, weight: .bold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .foregroundStyle(isOn ? tint.fg : RT.muted)
                            .background(isOn ? tint.bg : RT.surface, in: Capsule())
                            .overlay(Capsule().strokeBorder(isOn ? tint.fg.opacity(0.35) : .clear, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .id(lane.name)
                        .accessibilityLabel("\(lane.name), \(lane.contacts.count) contacts")
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }
            .onAppear { proxy.scrollTo(selected, anchor: .center) }
            .onChange(of: selected) { _, value in withAnimation { proxy.scrollTo(value, anchor: .center) } }
        }
    }

    private func row(_ contact: ContactSummary) -> some View {
        HStack(spacing: 8) {
            NavigationLink(value: contact.contactId) {
                // ContactRow without its status pill: every row in a lane has the same one.
                HStack(spacing: 12) {
                    RTAvatar(initials: contact.initials, logoURL: contact.logoUrl.flatMap(URL.init(string:)), size: 40, tint: RT.statusTint(contact.status))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(contact.displayName.isEmpty ? "Unnamed contact" : contact.displayName)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(RT.text)
                            .lineLimit(1)
                        if !contact.subtitle.isEmpty {
                            Text(contact.subtitle)
                                .font(.system(size: 13))
                                .foregroundStyle(RT.muted)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            if moving.contains(contact.contactId) {
                ProgressView().frame(width: 72)
            } else {
                Menu {
                    Picker("Move to", selection: Binding(
                        get: { contact.status },
                        set: { move(contact, to: $0) }
                    )) {
                        ForEach(PipelineStage.all, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                } label: {
                    HStack(spacing: 2) {
                        Text("Move")
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    }
                    .font(.system(size: 14, weight: .bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .foregroundStyle(RT.text)
                    .background(RT.surface, in: Capsule())
                }
                .accessibilityLabel("Move \(contact.displayName) to another stage")
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if moved == contact.contactId {
                Text("Moved").font(.caption2.bold()).foregroundStyle(RT.tintGreen.fg).offset(y: 10)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "chart.bar.doc.horizontal")
                .font(.system(size: 40))
                .foregroundStyle(RT.muted)
            Text("Nothing in your pipeline yet")
                .font(.title3.bold())
            Text("Give a contact a stage, like Lead Generation, Engagement or Proposal, and they show up here so you can see what's moving.")
                .font(.subheadline)
                .foregroundStyle(RT.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button("Go to contacts") { onShowInContacts("") }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Actions

    private func move(_ contact: ContactSummary, to status: String) {
        guard status != contact.status, !moving.contains(contact.contactId) else { return }
        moving.insert(contact.contactId)
        Task {
            defer { moving.remove(contact.contactId) }
            do {
                try await store.setStatus(id: contact.contactId, status: status)
                withAnimation(.snappy) { stage = status }
                moved = contact.contactId
                try? await Task.sleep(for: .seconds(2))
                if moved == contact.contactId { moved = nil }
            } catch {
                moveError = error.localizedDescription
            }
        }
    }
}

/// One health ring with its percentage and label.
private struct PipelineMeter: View {
    let label: String
    let value: Double
    let detail: String
    let color: Color

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(RT.surface2, lineWidth: 6)
                Circle()
                    .trim(from: 0, to: max(value > 0 ? 0.02 : 0, min(1, value / 100)))
                    .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(value > 0 && value < 1 ? String(format: "%.1f%%", value) : "\(Int(value.rounded()))%")
                    .font(.system(size: 14, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(RT.text)
            }
            .frame(width: 58, height: 58)
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(RT.muted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RT.surface, in: RoundedRectangle(cornerRadius: RT.panelRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(Int(value.rounded())) percent, \(detail)")
    }
}
