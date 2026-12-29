import SwiftUI
import Everna_BookScanner

struct DiscoverView: View {
    @Environment(ReaderStore.self) private var store
    @State private var query = ""
    @State private var results: [Book] = []
    @State private var isLoading = false
    @State private var searched = false
    @State private var error: String?
    @State private var scanner = false
    @State private var searchTask: Task<Void, Never>?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    HStack {
                        Label("everna", systemImage: "leaf").font(.system(size: 28, weight: .semibold, design: .serif))
                        Spacer()
                        Text(String(store.profile.name.prefix(1)).uppercased()).font(.headline).frame(width: 44, height: 44).background(.white.opacity(0.8), in: Circle()).accessibilityLabel(store.profile.name)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Eyebrow(text: "A little intuition. A lot of you.")
                        Text("Is it your\nnext great read?").font(.system(size: 43, weight: .regular, design: .serif)).fixedSize(horizontal: false, vertical: true)
                        Text("Hello, \(store.profile.name). Let’s find a book you’ll be glad you brought home.").foregroundStyle(Palette.muted).lineSpacing(4)
                    }
                    VStack(alignment: .leading, spacing: 22) {
                        HStack(alignment: .top) {
                            Image(systemName: "viewfinder").font(.system(size: 44, weight: .ultraLight))
                            Spacer()
                            Text("YOUR BOOK\nCOMPASS").font(.system(size: 10, weight: .semibold, design: .monospaced)).tracking(2).multilineTextAlignment(.trailing).opacity(0.7)
                        }
                        Text("Before you buy,\nget a second opinion.").font(.system(size: 28, design: .serif))
                        Button { scanner = true } label: {
                            HStack { Label("Scan a book", systemImage: "barcode.viewfinder"); Spacer(); Image(systemName: "arrow.up.right") }
                                .font(.headline).padding(16).foregroundStyle(Palette.ink).background(Palette.paper, in: RoundedRectangle(cornerRadius: 14))
                        }
                        Text("Point your camera at the ISBN barcode.").font(.caption).opacity(0.8)
                    }.padding(24).foregroundStyle(.white).background(Palette.green, in: RoundedRectangle(cornerRadius: 26))
                    VStack(alignment: .leading, spacing: 12) {
                        Eyebrow(text: "Or judge a book by its title")
                        HStack {
                            Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                            TextField("Book title or ISBN", text: $query).submitLabel(.search).onSubmit(search)
                                .autocorrectionDisabled()
                            Button(action: search) { Image(systemName: "arrow.right.circle.fill").font(.title2) }
                                .accessibilityLabel("Search books").disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }.padding(17).background(.white, in: RoundedRectangle(cornerRadius: 16))
                    }
                    if isLoading { HStack { ProgressView(); Text("Looking through the stacks…").font(.subheadline) }.frame(maxWidth: .infinity).padding() }
                    else if let error {
                        ContentUnavailableView { Label("Couldn’t reach the catalog", systemImage: "wifi.exclamationmark") } description: { Text(error) } actions: { Button("Try again", action: search) }
                    } else if searched && results.isEmpty {
                        ContentUnavailableView("No books found", systemImage: "book.closed", description: Text("Try a shorter title or the 13-digit ISBN above the barcode."))
                    } else if !results.isEmpty {
                        Eyebrow(text: "Find your book · \(results.count) results")
                        ForEach(results) { book in NavigationLink { BookDetailView(book: book) } label: { BookRow(book: book) }.buttonStyle(.plain) }
                        Text("Book metadata and covers from Open Library.").font(.caption).foregroundStyle(Palette.muted)
                    } else {
                        HStack { Text("Your reading DNA").font(.system(size: 24, design: .serif)); Spacer(); Image(systemName: "sparkle").foregroundStyle(Palette.gold) }
                        Text(store.profile.loved.sorted { $0.rawValue < $1.rawValue }.map(\.rawValue).joined(separator: "  ·  "))
                            .font(.subheadline).foregroundStyle(Palette.green)
                        Text("Every book you rate helps make your next match more personal.").font(.subheadline).foregroundStyle(Palette.muted)
                    }
                }.padding(24)
            }.background(Palette.paper).toolbar(.hidden, for: .navigationBar)
                .sheet(isPresented: $scanner) { ISBNScannerSheet { isbn in query = isbn; scanner = false; search() } }
                .onDisappear { searchTask?.cancel(); isLoading = false }
        }
    }
    private func search() {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        searchTask?.cancel()
        let requestedQuery = query
        isLoading = true; error = nil; searched = true
        searchTask = Task { @MainActor in
            do {
                let books = try await BookSearch().search(requestedQuery)
                guard !Task.isCancelled else { return }
                results = books; isLoading = false
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription; isLoading = false; results = []
            }
        }
    }
}

struct BookCover: View {
    let book: Book
    var width: CGFloat = 58
    var body: some View {
        AsyncImage(url: book.coverURL) { image in image.resizable().scaledToFill() } placeholder: {
            ZStack {
                Palette.green.opacity(0.13)
                VStack(spacing: 7) { Image(systemName: "book.closed"); Text(book.title).font(.system(size: width > 100 ? 14 : 8, design: .serif)).lineLimit(4).multilineTextAlignment(.center) }.padding(8)
            }
        }.frame(width: width, height: width * 1.5).clipShape(RoundedRectangle(cornerRadius: 5))
            .accessibilityHidden(true)
    }
}

struct BookRow: View {
    @Environment(ReaderStore.self) private var store
    let book: Book
    var body: some View {
        HStack(spacing: 16) {
            BookCover(book: book)
            VStack(alignment: .leading, spacing: 6) {
                Text(book.title).font(.system(size: 19, weight: .medium, design: .serif)).lineLimit(2)
                Text(book.author).font(.caption).foregroundStyle(Palette.muted).lineLimit(1)
                let match = Recommendation.evaluate(book, profile: store.profile, history: store.history)
                Text(match.score.map { "\($0) / 100 taste match" } ?? "Let’s explore this one")
                    .font(.caption.weight(.semibold)).foregroundStyle(Palette.green)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Palette.muted)
        }.padding(14).background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 18))
    }
}

struct BookDetailView: View {
    @Environment(ReaderStore.self) private var store
    @State var book: Book
    @State private var tagging = false
    var body: some View {
        let match = Recommendation.evaluate(book, profile: store.profile, history: store.history)
        ScrollView {
            VStack(spacing: 24) {
                BookCover(book: book, width: 134).shadow(color: Palette.ink.opacity(0.15), radius: 14, y: 8).padding(.top, 14)
                VStack(spacing: 8) {
                    Text(book.title).font(.system(size: 30, design: .serif)).multilineTextAlignment(.center)
                    Text(book.author).foregroundStyle(Palette.muted)
                    if let year = book.year { Text("First published \(String(year))").font(.caption).foregroundStyle(Palette.muted) }
                    Text(book.genres.sorted { $0.rawValue < $1.rawValue }.map(\.rawValue).joined(separator: " · ")).font(.caption).foregroundStyle(Palette.green)
                }
                VStack(alignment: .leading, spacing: 18) {
                    Eyebrow(text: "The Everna take")
                    HStack(alignment: .firstTextBaseline) {
                        Text(match.score.map(String.init) ?? "—").font(.system(size: 56, weight: .regular, design: .serif))
                        Text(match.score == nil ? "More information needed" : "/ 100 taste match").font(.subheadline).foregroundStyle(Palette.muted)
                    }
                    Text(match.title).font(.system(size: 25, design: .serif))
                    ForEach(match.reasons, id: \.self) { Label($0, systemImage: "checkmark.circle").foregroundStyle(Palette.green) }
                    ForEach(match.cautions, id: \.self) { Label($0, systemImage: "info.circle").foregroundStyle(Palette.muted) }
                    Divider()
                    Text("A genre-based guide, not a prediction of enjoyment. The score reflects your quiz and rated books; it doesn’t assess writing quality, price, or content warnings.")
                        .font(.caption).foregroundStyle(Palette.muted).lineSpacing(3)
                }.padding(24).frame(maxWidth: .infinity, alignment: .leading).background(.white, in: RoundedRectangle(cornerRadius: 24))
                PrimaryButton(title: store.saved.contains(where: { $0.id == book.id }) ? "Saved to your shelf" : "Save for later", icon: "bookmark") { store.save(book) }
                VStack(spacing: 12) {
                    Text("Already read it?").font(.system(size: 23, design: .serif))
                    Text("Your honest rating helps shape future matches.").font(.caption).foregroundStyle(Palette.muted)
                    let rating = store.history.first(where: { $0.id == book.id })?.rating ?? 0
                    HStack(spacing: 18) {
                        ForEach(1...5, id: \.self) { value in
                            Button { store.rate(book, value) } label: { Image(systemName: value <= rating ? "star.fill" : "star").font(.title2).foregroundStyle(Palette.gold) }
                                .accessibilityLabel("Rate \(value) out of 5 stars")
                        }
                    }.padding(.vertical, 8)
                    if rating > 0 { Button("Remove rating") { store.rate(book, 0) }.font(.caption) }
                }.padding(.vertical)
                if book.id.hasPrefix("import:") {
                    Button("Add genre tags to this imported book") { tagging = true }
                    Text("Imported ratings influence your matches once you add their genres.").font(.caption).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                }
            }.padding(24)
        }.background(Palette.paper).navigationTitle("Your book match").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $tagging) {
                NavigationStack {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Text("Which genres fit this book?").font(.system(size: 30, design: .serif))
                            GenrePicker(selection: $book.genres)
                            PrimaryButton(title: "Save genres") { store.updateGenres(book, genres: book.genres); tagging = false }
                        }.padding(24)
                    }.background(Palette.paper).navigationTitle("Book genres").navigationBarTitleDisplayMode(.inline)
                }.interactiveDismissDisabled()
            }
    }
}
