import SwiftUI
import UniformTypeIdentifiers
import Everna_BookScanner

struct LibraryView: View {
    @Environment(ReaderStore.self) private var store
    @State private var showRated = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Eyebrow(text: "Stories worth keeping")
                    Text("Your little library.").font(.system(size: 35, design: .serif))
                    Picker("Shelf", selection: $showRated) {
                        Text("Saved · \(store.saved.count)").tag(false)
                        Text("Rated · \(store.history.count)").tag(true)
                    }.pickerStyle(.segmented)
                    let books = showRated ? store.history.map(\.book) : store.saved
                    if books.isEmpty {
                        ContentUnavailableView(showRated ? "Your taste starts here" : "Make room for your next favorite", systemImage: "books.vertical", description: Text(showRated ? "Search for a book you’ve read and give it a rating, or import your reading history in My taste." : "Scan or search for a book, then save it here for later."))
                    }
                    ForEach(books) { book in
                        NavigationLink { BookDetailView(book: book) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                BookRow(book: book)
                                if showRated, let rating = store.history.first(where: { $0.id == book.id })?.rating {
                                    Text("\(rating) / 5 stars\(book.genres.isEmpty ? " · Add genres to personalize matches" : "")").font(.caption).foregroundStyle(Palette.muted).padding(.horizontal, 14)
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                }.padding(24)
            }.background(Palette.paper).navigationTitle("My shelf").navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct ProfileView: View {
    @Environment(ReaderStore.self) private var store
    @State private var quiz = false
    @State private var importer = false
    @State private var importMessage: String?
    @State private var resetConfirmation = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    Eyebrow(text: "One of a kind. Just like your shelf.")
                    Text("\(store.profile.name)’s\nreading DNA").font(.system(size: 36, design: .serif))
                    VStack(alignment: .leading, spacing: 16) {
                        if !TasteQuiz.selections(store.profile.quizAnswers).isEmpty {
                            Label(TasteQuiz.style(store.profile.quizAnswers), systemImage: "sparkles").font(.system(size: 24, design: .serif))
                            Text("Your story choices, captured in a reading portrait.").font(.caption).foregroundStyle(Palette.muted)
                            Divider()
                        }
                        Label("Your comfort zone", systemImage: "heart").font(.headline)
                        Text(genreList(store.profile.loved)).foregroundStyle(Palette.green)
                        Divider()
                        Label("Usually a pass", systemImage: "minus.circle").font(.headline)
                        Text(store.profile.avoided.isEmpty ? "Open to everything else" : genreList(store.profile.avoided)).foregroundStyle(Palette.muted)
                        Button("Retake the taste quiz") { quiz = true }.font(.subheadline.weight(.semibold)).padding(.top, 6)
                    }.padding(22).frame(maxWidth: .infinity, alignment: .leading).background(.white, in: RoundedRectangle(cornerRadius: 22))
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Bring your books along.").font(.system(size: 27, design: .serif))
                        Text("Your reading history tells a story, too.").foregroundStyle(Palette.muted)
                        Divider()
                        HStack { Text("g").font(.system(size: 36, design: .serif)); VStack(alignment: .leading) { Text("Goodreads").font(.headline); Text("Import a library CSV").font(.caption).foregroundStyle(Palette.muted) }; Spacer(); Button("Import") { importer = true }.buttonStyle(.bordered) }
                        Text("Export your library from Goodreads on the web, then select the CSV here. Ratings of 1–5 are imported; unrated books are skipped. Add genre tags to imported books on your Rated shelf to use them in matches.").font(.caption).foregroundStyle(Palette.muted)
                        Link("Open Goodreads export", destination: URL(string: "https://www.goodreads.com/review/import")!).font(.caption.weight(.semibold))
                        Divider()
                        HStack { Image(systemName: "text.book.closed").font(.title); VStack(alignment: .leading) { Text("Fable").font(.headline); Text("Manual ratings available").font(.caption).foregroundStyle(Palette.muted) }; Spacer() }
                        Text("Direct sync isn’t available in this version. Search for books you’ve read on Fable and rate them here to teach Everna your taste.").font(.caption).foregroundStyle(Palette.muted)
                    }.padding(22).background(.white, in: RoundedRectangle(cornerRadius: 22))
                    VStack(alignment: .leading, spacing: 12) {
                        Label("A profile that stays with you", systemImage: "lock.shield").font(.headline)
                        Text("This prototype stores your name, preferences, and library on this device. It does not create an online account or sync between devices. Searches are sent to Open Library; cover images are loaded from their servers. Your profile and ratings are not sent.").font(.caption).foregroundStyle(Palette.muted).lineSpacing(3)
                        Button("Delete my local profile", role: .destructive) { resetConfirmation = true }.font(.subheadline).padding(.top, 8)
                    }
                }.padding(24)
            }.background(Palette.paper).navigationTitle("My taste").navigationBarTitleDisplayMode(.inline)
                .sheet(isPresented: $quiz) { OnboardingView(isEditing: true) }
                .fileImporter(isPresented: $importer, allowedContentTypes: [.commaSeparatedText], allowsMultipleSelection: false) { result in
                    do {
                        guard let url = try result.get().first else { return }
                        let accessing = url.startAccessingSecurityScopedResource()
                        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                        guard size <= 10_000_000 else { importMessage = "Choose a CSV smaller than 10 MB."; return }
                        let text = try String(contentsOf: url, encoding: .utf8)
                        let count = store.importCSV(text)
                        importMessage = count == 0 ? "No rated books found. Use a CSV with Title, Author, and My Rating (or Rating) columns and ratings from 1 to 5." : "Imported \(count) ratings. Open My shelf → Rated to add genre tags. Reimporting the same titles updates their ratings."
                    } catch { importMessage = "Couldn’t import this file. \(error.localizedDescription)" }
                }
                .alert("Reading history", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) { Button("OK") { importMessage = nil } } message: { Text(importMessage ?? "") }
                .confirmationDialog("Delete your profile and all saved books and ratings from this device?", isPresented: $resetConfirmation, titleVisibility: .visible) {
                    Button("Delete local profile", role: .destructive) { store.reset() }
                }
        }
    }
    private func genreList(_ genres: Set<Genre>) -> String { genres.sorted { $0.rawValue < $1.rawValue }.map(\.rawValue).joined(separator: " · ") }
}
