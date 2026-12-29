import SwiftUI
import Everna_BookScanner

@main
struct EvernaApp: App {
    @State private var store = ReaderStore()
    var body: some Scene {
        WindowGroup { RootView().environment(store).preferredColorScheme(.light) }
    }
}

@Observable @MainActor
final class ReaderStore {
    var profile = ReadingProfile()
    var hasProfile = false
    var saved: [Book] = []
    var history: [RatedBook] = []
    var persistenceError: String?
    private let key = "everna.reader.v1"

    init() {
        guard let data = UserDefaults.standard.data(forKey: key) else { return }
        do {
            let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
            profile = snapshot.profile; hasProfile = snapshot.hasProfile
            saved = snapshot.saved; history = snapshot.history
        } catch { persistenceError = "Your saved profile couldn’t be opened. Please restart before making changes." }
    }
    func persist() {
        do {
            let snapshot = Snapshot(profile: profile, hasProfile: hasProfile, saved: saved, history: history)
            UserDefaults.standard.set(try JSONEncoder().encode(snapshot), forKey: key)
        } catch { persistenceError = "Your changes couldn’t be saved. Please try again." }
    }
    func save(_ book: Book) {
        if saved.contains(where: { $0.id == book.id }) { saved.removeAll { $0.id == book.id } }
        else { saved.append(book) }
        persist()
    }
    func rate(_ book: Book, _ rating: Int) {
        history.removeAll { $0.id == book.id }
        if rating > 0 { history.append(RatedBook(book: book, rating: rating)) }
        persist()
    }
    func updateGenres(_ book: Book, genres: Set<Genre>) {
        if let i = history.firstIndex(where: { $0.id == book.id }) { history[i].book.genres = genres }
        if let i = saved.firstIndex(where: { $0.id == book.id }) { saved[i].genres = genres }
        persist()
    }
    func importCSV(_ text: String) -> Int {
        let ratings = ReadingImport.parse(text)
        for item in ratings {
            let existing = history.first { $0.book.title.caseInsensitiveCompare(item.title) == .orderedSame && $0.book.author.caseInsensitiveCompare(item.author) == .orderedSame }
            let book = existing?.book ?? Book(id: "import:\(item.title.lowercased())|\(item.author.lowercased())", title: item.title, author: item.author, genres: [])
            history.removeAll { $0.id == book.id }
            history.append(RatedBook(book: book, rating: item.rating))
        }
        persist()
        return ratings.count
    }
    func reset() {
        profile = ReadingProfile(); hasProfile = false; saved = []; history = []
        UserDefaults.standard.removeObject(forKey: key)
    }
    private struct Snapshot: Codable {
        var profile: ReadingProfile; var hasProfile: Bool; var saved: [Book]; var history: [RatedBook]
    }
}

enum Palette {
    static let paper = Color(red: 0.97, green: 0.96, blue: 0.92)
    static let ink = Color(red: 0.15, green: 0.22, blue: 0.18)
    static let green = Color(red: 0.22, green: 0.36, blue: 0.28)
    static let muted = Color(red: 0.43, green: 0.45, blue: 0.40)
    static let gold = Color(red: 0.74, green: 0.49, blue: 0.25)
}

struct PrimaryButton: View {
    var title: String
    var icon: String = "arrow.right"
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack { Text(title); Spacer(); Image(systemName: icon) }
                .font(.headline).padding(19).foregroundStyle(.white)
                .background(Palette.green, in: RoundedRectangle(cornerRadius: 18))
        }
    }
}

struct Eyebrow: View {
    var text: String
    var body: some View { Text(text.uppercased()).font(.system(size: 11, weight: .bold, design: .monospaced)).tracking(2).foregroundStyle(Palette.muted) }
}

struct RootView: View {
    @Environment(ReaderStore.self) private var store
    var body: some View {
        Group {
            if store.hasProfile {
                TabView {
                    DiscoverView().tabItem { Label("Discover", systemImage: "sparkles") }
                    LibraryView().tabItem { Label("My shelf", systemImage: "books.vertical") }
                    ProfileView().tabItem { Label("My taste", systemImage: "person.crop.circle") }
                }.tint(Palette.green)
            } else { OnboardingView(isEditing: false) }
        }
        .foregroundStyle(Palette.ink)
        .alert("Couldn’t save your profile", isPresented: Binding(get: { store.persistenceError != nil }, set: { if !$0 { store.persistenceError = nil } })) {
            Button("OK") { store.persistenceError = nil }
        } message: { Text(store.persistenceError ?? "") }
    }
}

struct OnboardingView: View {
    @Environment(ReaderStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var isEditing: Bool
    @State private var step = 0
    @State private var name = ""
    @State private var loved: Set<Genre> = []
    @State private var avoided: Set<Genre> = []
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack {
                    Label("everna", systemImage: "leaf").font(.system(size: 29, weight: .semibold, design: .serif))
                    Spacer()
                    if isEditing { Button("Cancel") { dismiss() } }
                }.padding(.top, 24)
                HStack(spacing: 6) { ForEach(0..<3) { index in Capsule().fill(index <= step ? Palette.green : Palette.green.opacity(0.12)).frame(height: 4) } }
                Eyebrow(text: "Your next chapter · 0\(step + 1)")
                Text(step == 0 ? "A good book.\nA better match." : step == 1 ? "Where do you\nlove to get lost?" : "What’s not\nyour thing?")
                    .font(.system(size: 42, weight: .regular, design: .serif)).fixedSize(horizontal: false, vertical: true)
                Text(step == 0 ? "Meet your personal book compass. Find stories that feel like you, before you buy." : step == 1 ? "Choose the genres you reach for. Your reading history can help refine these later." : "Pick genres you usually skip. Mixed-genre books will show both the good fit and the tradeoffs.")
                    .foregroundStyle(Palette.muted).lineSpacing(5)
                if step == 0 {
                    Image(systemName: "books.vertical").font(.system(size: 76, weight: .ultraLight)).foregroundStyle(Palette.green).frame(maxWidth: .infinity).padding(26)
                    TextField("What should we call you?", text: $name).textContentType(.givenName).padding(18).background(.white, in: RoundedRectangle(cornerRadius: 16))
                    Label("Your profile stays on this device. Cloud accounts are coming later.", systemImage: "lock.shield").font(.footnote).foregroundStyle(Palette.muted)
                } else {
                    GenrePicker(selection: step == 1 ? $loved : $avoided, disabled: step == 2 ? loved : [])
                }
                PrimaryButton(title: step == 2 ? "Find my next read" : "Continue") {
                    if step < 2 { withAnimation { step += 1 } }
                    else {
                        store.profile = ReadingProfile(name: name.trimmingCharacters(in: .whitespacesAndNewlines), loved: loved, avoided: avoided.subtracting(loved))
                        store.hasProfile = true; store.persist(); dismiss()
                    }
                }.disabled(step == 0 && name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || step == 1 && loved.isEmpty)
                    .opacity(step == 0 && name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || step == 1 && loved.isEmpty ? 0.5 : 1)
                if step > 0 { Button("Back") { withAnimation { step -= 1 } }.frame(maxWidth: .infinity) }
            }.padding(26)
        }.background(Palette.paper).tint(Palette.green)
            .onAppear { name = store.profile.name; loved = store.profile.loved; avoided = store.profile.avoided }
    }
}

struct GenrePicker: View {
    @Binding var selection: Set<Genre>
    var disabled: Set<Genre> = []
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            ForEach(Genre.allCases) { genre in
                Button {
                    if selection.contains(genre) { selection.remove(genre) } else { selection.insert(genre) }
                } label: {
                    HStack {
                        Text(genre.rawValue).font(.subheadline.weight(.medium))
                        Spacer(minLength: 2)
                        Image(systemName: selection.contains(genre) ? "checkmark.circle.fill" : "plus.circle").font(.caption)
                    }.padding(15).frame(maxWidth: .infinity, minHeight: 58)
                        .background(selection.contains(genre) ? Palette.green : .white, in: RoundedRectangle(cornerRadius: 15))
                        .foregroundStyle(selection.contains(genre) ? .white : Palette.ink)
                }.disabled(disabled.contains(genre)).opacity(disabled.contains(genre) ? 0.35 : 1)
                    .accessibilityAddTraits(selection.contains(genre) ? .isSelected : [])
            }
        }
    }
}
