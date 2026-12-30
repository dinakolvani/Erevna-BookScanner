import Foundation

public struct TasteOption: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let symbol: String
    public let genres: Set<Genre>
}

public struct TasteQuestion: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let options: [TasteOption]
}

public enum TasteQuiz {
    public static let questions: [TasteQuestion] = [
        .init(id: "door", title: "One door opens.\nWhere does it lead?", detail: "Follow your curiosity. Which story would you step into first?", options: [
            .init(id: "world", title: "Somewhere impossible", detail: "A hidden city, strange rules, a world to discover.", symbol: "sparkles", genres: [.fantasy, .scienceFiction]),
            .init(id: "secret", title: "A room full of secrets", detail: "Someone knows more than they’re saying.", symbol: "key", genres: [.mystery, .thriller]),
            .init(id: "connection", title: "A life tangled with another", detail: "A chance encounter that changes everything.", symbol: "heart", genres: [.romance, .literary]),
            .init(id: "truth", title: "A story that really happened", detail: "An extraordinary life or an idea worth exploring.", symbol: "globe", genres: [.memoir, .nonfiction])
        ]),
        .init(id: "hook", title: "What makes you\nturn one more page?", detail: "It’s late. You promised yourself one chapter. What keeps you reading?", options: [
            .init(id: "puzzle", title: "One missing piece", detail: "I need to connect the clues before the reveal.", symbol: "puzzlepiece", genres: [.mystery]),
            .init(id: "danger", title: "Something is closing in", detail: "The stakes rise, and nobody feels safe.", symbol: "bolt", genres: [.thriller, .horror]),
            .init(id: "people", title: "People who feel real", detail: "I care what they choose, and who they become.", symbol: "person.2", genres: [.literary, .memoir, .romance]),
            .init(id: "discovery", title: "A new way to see things", detail: "A surprising idea sends my mind wandering.", symbol: "lightbulb", genres: [.scienceFiction, .nonfiction])
        ]),
        .init(id: "setting", title: "Choose your\nliterary escape.", detail: "If you could spend a whole afternoon inside a book…", options: [
            .init(id: "past", title: "Walk through another century", detail: "Lives shaped by a world very different from mine.", symbol: "clock", genres: [.historical]),
            .init(id: "future", title: "Travel beyond the familiar", detail: "Invented worlds and possibilities without limits.", symbol: "moon.stars", genres: [.fantasy, .scienceFiction]),
            .init(id: "everyday", title: "Find the extraordinary nearby", detail: "Everyday lives, complicated hearts, quiet revelations.", symbol: "cup.and.saucer", genres: [.literary, .romance, .memoir]),
            .init(id: "shadows", title: "Follow a path into the shadows", detail: "An unsettling place with something to hide.", symbol: "eye", genres: [.horror, .mystery, .thriller])
        ]),
        .init(id: "afterglow", title: "The last page.\nWhat stays with you?", detail: "Choose the feeling you’d most like to carry into your day.", options: [
            .init(id: "wonder", title: "A little more wonder", detail: "The world feels bigger than it did before.", symbol: "star", genres: [.fantasy, .scienceFiction]),
            .init(id: "warmth", title: "A connection that lingers", detail: "I’m still thinking about the people I met.", symbol: "heart.text.square", genres: [.romance, .literary, .memoir]),
            .init(id: "surprise", title: "The thrill of a perfect reveal", detail: "I want to go back and spot what I missed.", symbol: "exclamationmark.bubble", genres: [.mystery, .thriller]),
            .init(id: "perspective", title: "A different perspective", detail: "I understand a life, an era, or an idea better.", symbol: "book", genres: [.nonfiction, .historical, .memoir])
        ])
    ]

    public static func selections(_ answers: [String: String]) -> [TasteOption] {
        questions.compactMap { question in question.options.first { $0.id == answers[question.id] } }
    }

    public static func affinities(_ answers: [String: String]) -> [Genre: Int] {
        var counts: [Genre: Int] = [:]
        for option in selections(answers) {
            for genre in option.genres { counts[genre, default: 0] += 1 }
        }
        return counts
    }

    public static func style(_ answers: [String: String]) -> String {
        let counts = affinities(answers)
        let ranked = Genre.allCases.sorted {
            if counts[$0, default: 0] != counts[$1, default: 0] { return counts[$0, default: 0] > counts[$1, default: 0] }
            return $0.rawValue < $1.rawValue
        }
        guard let first = ranked.first, counts[first, default: 0] > 0 else { return "An open book" }
        if ranked.filter({ counts[$0] == counts[first] }).count > 2 { return "The eclectic explorer" }
        switch first {
        case .fantasy, .scienceFiction: return "The world wanderer"
        case .mystery, .thriller: return "The clue collector"
        case .romance, .literary: return "The connection seeker"
        case .memoir, .nonfiction: return "The perspective seeker"
        case .historical: return "The time traveler"
        case .horror: return "The midnight reader"
        }
    }
}
