import Testing
@testable import Everna_BookScanner

private let fantasy = Book(id: "fantasy", title: "A fantasy", author: "Author", genres: [.fantasy])

@Test func favoriteGenreImprovesMatch() {
    let match = Recommendation.evaluate(fantasy, profile: ReadingProfile(loved: [.fantasy]), history: [])
    #expect(match.score == 66)
    #expect(match.reasons.count == 1)
}

@Test func avoidedGenreAddsCaution() {
    let book = Book(id: "mixed", title: "Mixed", author: "Author", genres: [.fantasy, .horror])
    let match = Recommendation.evaluate(book, profile: ReadingProfile(loved: [.fantasy], avoided: [.horror]), history: [])
    #expect(match.score == 45)
    #expect(match.reasons.count == 1)
    #expect(match.cautions.count == 1)
}

@Test func missingEvidenceIsNotAnInventedScore() {
    let unknown = Book(id: "unknown", title: "Unknown", author: "Author", genres: [])
    #expect(Recommendation.evaluate(unknown, profile: ReadingProfile(loved: [.fantasy]), history: []).score == nil)
    #expect(Recommendation.evaluate(fantasy, profile: ReadingProfile(loved: [.romance]), history: []).score == nil)
}

@Test func historyImprovesMatchButCannotScoreItself() {
    let profile = ReadingProfile(loved: [.fantasy])
    let similar = Book(id: "other", title: "Other", author: "Author", genres: [.fantasy])
    #expect(Recommendation.evaluate(fantasy, profile: profile, history: [RatedBook(book: similar, rating: 5)]).score == 82)
    #expect(Recommendation.evaluate(fantasy, profile: profile, history: [RatedBook(book: fantasy, rating: 5)]).score == 66)
    let importedCopy = Book(id: "import:copy", title: fantasy.title.uppercased(), author: fantasy.author, genres: fantasy.genres)
    #expect(Recommendation.evaluate(fantasy, profile: profile, history: [RatedBook(book: importedCopy, rating: 5)]).score == 66)
    #expect(Recommendation.evaluate(fantasy, profile: profile, history: [RatedBook(book: similar, rating: 1)]).score == 50)
}

@Test func scienceFictionDoesNotImplyNonfiction() {
    #expect(Genre.infer(from: ["Science fiction", "Fantasy fiction", "Fiction"]) == [.scienceFiction, .fantasy])
    #expect(Genre.infer(from: ["Romance", "Mystery and detective stories"]) == [.romance, .mystery])
}

@Test func csvSupportsQuotedCommasNewlinesAndEscapedQuotes() {
    let csv = "\u{feff}Title,Author,My Rating\r\n\"A book, part two\",Author,5\r\n\"The \"\"Best\"\"\nBook\",Writer,2\r\nUnrated,Writer,0\r\nInvalid,Writer,9"
    let imported = ReadingImport.parse(csv)
    #expect(imported.count == 2)
    #expect(imported[0].title == "A book, part two")
    #expect(imported[1].title == "The \"Best\"\nBook")
    #expect(imported[1].rating == 2)
    #expect(ReadingImport.parse("Title,Author\nBook,Author").isEmpty)
    #expect(ReadingImport.parse("Title,Rating\n\"Unclosed,5").isEmpty)
}

@Test func persistedProfileAndBooksRoundTrip() throws {
    let profile = ReadingProfile(name: "Alex", loved: [.fantasy, .mystery], avoided: [.horror])
    let decoded = try JSONDecoder().decode(ReadingProfile.self, from: JSONEncoder().encode(profile))
    #expect(decoded.name == profile.name)
    #expect(decoded.loved == profile.loved)
    #expect(decoded.avoided == profile.avoided)
}

import Foundation

@Test func olderProfilesKeepTheirPreferences() throws {
    let data = Data(#"{"name":"Alex","loved":["Fantasy"],"avoided":["Horror"]}"#.utf8)
    let profile = try JSONDecoder().decode(ReadingProfile.self, from: data)
    #expect(profile.name == "Alex")
    #expect(profile.loved == [.fantasy])
    #expect(profile.avoided == [.horror])
    #expect(profile.quizAnswers.isEmpty)
}

@Test func quizAnswersPersistAndIgnoreUnknownOptions() throws {
    let answers = ["door": "world", "setting": "future", "hook": "invalid", "unknown": "wonder"]
    let profile = ReadingProfile(quizAnswers: answers)
    let decoded = try JSONDecoder().decode(ReadingProfile.self, from: JSONEncoder().encode(profile))
    #expect(decoded.quizAnswers == answers)
    #expect(TasteQuiz.selections(answers).count == 2)
    #expect(TasteQuiz.affinities(answers)[.fantasy] == 2)
    #expect(TasteQuiz.style([:]) == "An open book")
    #expect(TasteQuiz.style(answers) == "The world wanderer")
}

@Test func quizNeedsRepeatedEvidenceAndRespectsAvoidedGenres() {
    let oneAnswer = ReadingProfile(quizAnswers: ["door": "world"])
    #expect(Recommendation.evaluate(fantasy, profile: oneAnswer, history: []).score == nil)
    let answers = ["door": "world", "setting": "future", "afterglow": "wonder"]
    let profile = ReadingProfile(quizAnswers: answers)
    let match = Recommendation.evaluate(fantasy, profile: profile, history: [])
    #expect(match.score == 56)
    #expect(match.reasons == ["Your story choices suggest an interest in Fantasy."])
    let avoided = ReadingProfile(avoided: [.fantasy], quizAnswers: answers)
    let avoidedMatch = Recommendation.evaluate(fantasy, profile: avoided, history: [])
    #expect(avoidedMatch.score == 29)
    #expect(avoidedMatch.reasons.isEmpty)
    let mixed = Book(id: "both", title: "Both", author: "Author", genres: [.fantasy, .scienceFiction])
    #expect(Recommendation.evaluate(mixed, profile: profile, history: []).score == 62)
}

@Test func quizCatalogHasUniqueStableIDsAndSupportedChoices() {
    #expect(Set(TasteQuiz.questions.map(\.id)).count == TasteQuiz.questions.count)
    for question in TasteQuiz.questions {
        #expect(question.options.count == 4)
        #expect(Set(question.options.map(\.id)).count == question.options.count)
        #expect(question.options.allSatisfy { !$0.genres.isEmpty })
    }
}
