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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isEditing: Bool
    @State private var step = 0
    @State private var name = ""
    @State private var loved: Set<Genre> = []
    @State private var avoided: Set<Genre> = []
    @State private var answers: [String: String] = [:]
    @State private var loaded = false
    private var avoidStep: Int { TasteQuiz.questions.count + 2 }
    private var reviewStep: Int { avoidStep + 1 }
    private var question: TasteQuestion? {
        let index = step - 2
        return TasteQuiz.questions.indices.contains(index) ? TasteQuiz.questions[index] : nil
    }
    private var canContinue: Bool {
        if step == 0 { return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if step == 1 { return !loved.isEmpty }
        if let question { return question.options.contains { $0.id == answers[question.id] } }
        return true
    }
    private var title: String {
        if let question { return question.title }
        switch step {
        case 0: return "Every reader\nhas a story."
        case 1: return "Where do you\nlove to get lost?"
        case avoidStep: return "What’s not\nyour thing?"
        default: return "Meet your\nreading self."
        }
    }
    private var subtitle: String {
        if let question { return question.detail }
        switch step {
        case 0: return "A few small choices. A more personal book compass. Discover the stories you’re drawn to in about two minutes."
        case 1: return "Choose at least one favorite. Then we’ll look beyond the genre labels."
        case avoidStep: return "Choose any genres you usually skip, or continue with none. These preferences take priority over your story choices."
        default: return "A snapshot of your curiosity, with room to evolve. Review your choices before saving."
        }
    }
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    HStack {
                        Label("everna", systemImage: "leaf").font(.system(size: 29, weight: .semibold, design: .serif))
                        Spacer()
                        if isEditing { Button("Cancel") { dismiss() } }
                    }.padding(.top, 24).id("top")
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Eyebrow(text: step == reviewStep ? "Your reading portrait" : "Find your reading rhythm")
                            Spacer()
                            Text("\(step + 1) / \(reviewStep + 1)").font(.caption.monospacedDigit()).foregroundStyle(Palette.muted)
                        }
                        ProgressView(value: Double(step + 1), total: Double(reviewStep + 1))
                            .accessibilityLabel("Quiz progress")
                    }
                    Text(title).font(.system(size: 39, design: .serif)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Text(subtitle).foregroundStyle(Palette.muted).lineSpacing(4)
                    if step == 0 {
                        Image(systemName: "book.pages").font(.system(size: 70, weight: .ultraLight)).foregroundStyle(Palette.green).frame(maxWidth: .infinity).padding(20).accessibilityHidden(true)
                        TextField("What should we call you?", text: $name).textContentType(.givenName).submitLabel(.next)
                            .onSubmit { if canContinue { advance() } }
                            .padding(18).background(.white, in: RoundedRectangle(cornerRadius: 16))
                        Label("Your answers stay on this device. There are no right or wrong choices.", systemImage: "lock.shield").font(.footnote).foregroundStyle(Palette.muted)
                    } else if step == 1 || step == avoidStep {
                        GenrePicker(selection: step == 1 ? $loved : $avoided, disabled: step == avoidStep ? loved : [])
                    } else if let question {
                        VStack(spacing: 12) {
                            ForEach(question.options) { option in
                                optionCard(option, question: question)
                            }
                        }
                        Text("Choose the one that feels most like you.").font(.caption).foregroundStyle(Palette.muted)
                    } else {
                        review
                    }
                    PrimaryButton(title: step == reviewStep ? "Save my reading taste" : step == avoidStep ? "Reveal my reading style" : step == 0 ? "Let’s begin" : "Continue") {
                        if step == reviewStep {
                            store.profile = ReadingProfile(name: name.trimmingCharacters(in: .whitespacesAndNewlines), loved: loved, avoided: avoided.subtracting(loved), quizAnswers: answers)
                            store.hasProfile = true
                            store.persist()
                            dismiss()
                        } else { advance() }
                    }.disabled(!canContinue).opacity(canContinue ? 1 : 0.5)
                    if step > 0 { Button("Back") { move(to: step - 1) }.frame(maxWidth: .infinity) }
                }.padding(26)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: step) { _, _ in proxy.scrollTo("top", anchor: .top) }
        }
        .background(Palette.paper).tint(Palette.green)
        .onChange(of: loved) { _, newValue in avoided.subtract(newValue) }
        .onAppear {
            guard !loaded else { return }
            name = store.profile.name; loved = store.profile.loved; avoided = store.profile.avoided
            answers = store.profile.quizAnswers
            loaded = true
        }
    }
    private func advance() { move(to: step + 1) }
    private func move(to newStep: Int) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { step = newStep }
    }
    private func optionCard(_ option: TasteOption, question: TasteQuestion) -> some View {
        let selected = answers[question.id] == option.id
        return Button { answers[question.id] = option.id } label: {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: option.symbol).font(.title3).frame(width: 26).padding(.top, 2).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(option.title).font(.headline)
                    Text(option.detail).font(.subheadline).lineSpacing(3).opacity(0.85)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").accessibilityHidden(true)
            }.padding(18).foregroundStyle(selected ? .white : Palette.ink)
                .background(selected ? Palette.green : .white, in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
    private var review: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "sparkles").font(.title).foregroundStyle(Palette.gold)
                Eyebrow(text: "Your reading style")
                Text(TasteQuiz.style(answers)).font(.system(size: 29, design: .serif))
                Text("Inspired by your story choices. This is a playful portrait, not a fixed label.").font(.subheadline).foregroundStyle(Palette.muted)
            }.padding(22).frame(maxWidth: .infinity, alignment: .leading).background(.white, in: RoundedRectangle(cornerRadius: 22))
            reviewRow("Your favorite genres", value: genreNames(loved), step: 1)
            ForEach(Array(TasteQuiz.questions.enumerated()), id: \.element.id) { index, question in
                reviewRow(question.title.replacingOccurrences(of: "\n", with: " "), value: question.options.first { $0.id == answers[question.id] }?.title ?? "Not answered", step: index + 2)
            }
            reviewRow("Usually a pass", value: avoided.isEmpty ? "No genres excluded" : genreNames(avoided), step: avoidStep)
            Text("Repeated story choices give related genres a small boost in your matches. Your avoided genres take priority. Book metadata doesn’t tell us pacing, writing quality, or content warnings.").font(.footnote).foregroundStyle(Palette.muted)
        }
    }
    private func reviewRow(_ title: String, value: String, step: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Button("Edit") { move(to: step) }.font(.subheadline).accessibilityLabel("Edit \(title)")
            }
            Text(value).font(.subheadline).foregroundStyle(Palette.muted)
            Divider()
        }
    }
    private func genreNames(_ genres: Set<Genre>) -> String {
        genres.map(\.rawValue).sorted().joined(separator: " · ")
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
