import Foundation

public enum Genre: String, CaseIterable, Codable, Identifiable, Sendable {
    case fantasy = "Fantasy", romance = "Romance", mystery = "Mystery"
    case thriller = "Thriller", scienceFiction = "Science fiction", historical = "Historical fiction"
    case literary = "Literary fiction", horror = "Horror", memoir = "Memoir", nonfiction = "Nonfiction"
    public var id: String { rawValue }

    public static func infer(from subjects: [String]) -> Set<Genre> {
        let aliases: [Genre: [String]] = [
            .fantasy: ["fantasy", "fantasy fiction", "magic", "fairy tales"], .romance: ["romance", "romance fiction", "love stories"],
            .mystery: ["mystery", "detective", "detective and mystery stories", "mystery and detective stories", "mystery fiction"], .thriller: ["thriller", "thrillers", "suspense", "suspense fiction"],
            .scienceFiction: ["science fiction", "sci-fi", "space opera"],
            .historical: ["historical fiction"], .literary: ["literary fiction"],
            .horror: ["horror", "horror fiction", "horror tales", "ghost stories"], .memoir: ["memoir", "memoirs", "autobiography", "autobiographies"],
            .nonfiction: ["nonfiction", "non-fiction", "self-help", "science", "history", "biography"]
        ]
        return Set(allCases.filter { genre in
            subjects.contains { subject in
                let normalized = subject.lowercased().replacingOccurrences(of: "_", with: " ")
                return (aliases[genre] ?? []).contains { alias in
                    normalized == alias || normalized.hasPrefix(alias + " --") || normalized.hasPrefix(alias + ",")
                }
            }
        })
    }
}

public struct Book: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var author: String
    public var genres: Set<Genre>
    public var coverID: Int?
    public var year: Int?
    public init(id: String, title: String, author: String, genres: Set<Genre>, coverID: Int? = nil, year: Int? = nil) {
        self.id = id; self.title = title; self.author = author; self.genres = genres
        self.coverID = coverID; self.year = year
    }
    public var coverURL: URL? {
        coverID.flatMap { URL(string: "https://covers.openlibrary.org/b/id/\($0)-M.jpg") }
    }
}

public struct ReadingProfile: Codable, Sendable {
    public var name: String
    public var loved: Set<Genre>
    public var avoided: Set<Genre>
    public var quizAnswers: [String: String]
    public init(name: String = "", loved: Set<Genre> = [], avoided: Set<Genre> = [], quizAnswers: [String: String] = [:]) {
        self.name = name; self.loved = loved; self.avoided = avoided
        self.quizAnswers = quizAnswers
    }
    private enum CodingKeys: String, CodingKey { case name, loved, avoided, quizAnswers }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = try values.decode(String.self, forKey: .name)
        loved = try values.decode(Set<Genre>.self, forKey: .loved)
        avoided = try values.decode(Set<Genre>.self, forKey: .avoided)
        quizAnswers = try values.decodeIfPresent([String: String].self, forKey: .quizAnswers) ?? [:]
    }
}

public struct RatedBook: Identifiable, Codable, Sendable {
    public var book: Book
    public var rating: Int
    public var id: String { book.id }
    public init(book: Book, rating: Int) { self.book = book; self.rating = rating }
}

public struct Recommendation: Sendable {
    public let score: Int?
    public let title: String
    public let reasons: [String]
    public let cautions: [String]

    public static func evaluate(_ book: Book, profile: ReadingProfile, history: [RatedBook]) -> Self {
        guard !book.genres.isEmpty else {
            return .init(score: nil, title: "A little more to discover", reasons: [], cautions: ["This book has too little genre information to assess your taste. Read a sample before deciding."])
        }
        let loved = book.genres.intersection(profile.loved).subtracting(profile.avoided)
        let avoided = book.genres.intersection(profile.avoided)
        let relevant = history.filter {
            let sameTitleAndAuthor = $0.book.title.caseInsensitiveCompare(book.title) == .orderedSame
                && $0.book.author.caseInsensitiveCompare(book.author) == .orderedSame
            return $0.book.id != book.id && !sameTitleAndAuthor
                && !$0.book.genres.isDisjoint(with: book.genres) && (1...5).contains($0.rating)
        }
        let affinities = TasteQuiz.affinities(profile.quizAnswers)
        let quizGenres = book.genres.subtracting(profile.avoided).filter { affinities[$0, default: 0] >= 2 }
        guard !loved.isEmpty || !avoided.isEmpty || !relevant.isEmpty || !quizGenres.isEmpty else {
            return .init(score: nil, title: "Outside your usual shelf", reasons: [], cautions: ["We don’t have a preference for these genres yet. Rate a few similar books to help us learn."])
        }
        var score = 50 + min(32, loved.count * 16) - min(42, avoided.count * 21)
        var reasons = loved.sorted { $0.rawValue < $1.rawValue }.map { "\($0.rawValue) is one of your favorite genres." }
        var cautions = avoided.sorted { $0.rawValue < $1.rawValue }.map { "Includes \($0.rawValue.lowercased()), which you prefer to avoid." }
        if !quizGenres.isEmpty {
            score += min(12, quizGenres.reduce(0) { $0 + affinities[$1, default: 0] * 2 })
            let labels = quizGenres.map(\.rawValue).sorted().joined(separator: ", ")
            reasons.append("Your story choices suggest an interest in \(labels).")
        }
        if !relevant.isEmpty {
            let average = Double(relevant.reduce(0) { $0 + $1.rating }) / Double(relevant.count)
            score += Int((average - 3) * 8)
            let explanation = "You rated \(relevant.count) similar \(relevant.count == 1 ? "book" : "books") an average of \(String(format: "%.1f", average))/5."
            if average >= 3 { reasons.append(explanation) } else { cautions.append(explanation) }
        }
        score = min(95, max(5, score))
        return .init(score: score, title: score >= 65 ? "Looks like your kind of book" : score >= 45 ? "Try a chapter first" : "Consider borrowing first", reasons: reasons, cautions: cautions)
    }
}

public enum BookSearchError: LocalizedError {
    case unavailable
    public var errorDescription: String? { "The book catalog is unavailable right now. Please try again." }
}

public struct BookSearch: Sendable {
    public init() {}
    public func search(_ query: String) async throws -> [Book] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let compact = trimmed.replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "")
        let isISBN = [10, 13].contains(compact.count) && compact.allSatisfy { $0.isNumber || $0 == "X" || $0 == "x" }
        var components = URLComponents(string: "https://openlibrary.org/search.json")!
        components.queryItems = [URLQueryItem(name: isISBN ? "isbn" : "title", value: isISBN ? compact : trimmed),
                                URLQueryItem(name: "limit", value: "20"),
                                URLQueryItem(name: "fields", value: "key,title,author_name,subject,cover_i,first_publish_year")]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 20
        request.setValue("EvernaBookScanner/0.1 (iOS reading companion)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw BookSearchError.unavailable }
        return try JSONDecoder().decode(Response.self, from: data).docs.map {
            Book(id: $0.key, title: $0.title, author: $0.author_name?.joined(separator: ", ") ?? "Unknown author",
                 genres: Genre.infer(from: $0.subject ?? []), coverID: $0.cover_i, year: $0.first_publish_year)
        }
    }
    private struct Response: Decodable { let docs: [Document] }
    private struct Document: Decodable {
        let key: String; let title: String; let author_name: [String]?; let subject: [String]?
        let cover_i: Int?; let first_publish_year: Int?
    }
}

public struct ImportedRating: Sendable {
    public let title: String
    public let author: String
    public let rating: Int
}

public enum ReadingImport {
    /// Handles quoted commas, escaped quotes, and multiline fields in Goodreads-style CSV.
    public static func parse(_ text: String) -> [ImportedRating] {
        var rows: [[String]] = [], row: [String] = [], field = "", quoted = false
        let characters = Array(text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\u{feff}", with: ""))
        var i = 0
        while i < characters.count {
            let c = characters[i]
            if c == "\"" {
                if quoted && i + 1 < characters.count && characters[i + 1] == "\"" { field.append("\""); i += 1 }
                else { quoted.toggle() }
            } else if c == "," && !quoted { row.append(field); field = "" }
            else if c == "\n" && !quoted { row.append(field); rows.append(row); row = []; field = "" }
            else { field.append(c) }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        guard !quoted, let header = rows.first else { return [] }
        let keys = header.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        guard let titleIndex = keys.firstIndex(of: "title"), let ratingIndex = keys.firstIndex(of: "my rating") ?? keys.firstIndex(of: "rating") else { return [] }
        let authorIndex = keys.firstIndex(of: "author")
        return rows.dropFirst().compactMap { values in
            guard values.indices.contains(titleIndex), values.indices.contains(ratingIndex),
                  let rating = Int(values[ratingIndex].trimmingCharacters(in: .whitespaces)), (1...5).contains(rating) else { return nil }
            let title = values[titleIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            return ImportedRating(title: title, author: authorIndex.flatMap { values.indices.contains($0) ? values[$0] : nil } ?? "", rating: rating)
        }
    }
}
