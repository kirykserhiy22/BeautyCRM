//
//  ClientSearch.swift
//  BeautyCRM
//
//  Пошук клієнта за іменем у формі запису: зайві пробіли не враховуються,
//  збіг — за початком слова («Яна» → Яна Коваль, але не Тетяна), без різниці в регістрі.
//

import Foundation


enum ClientSearch {

    // «  Євгенія   Коваль » → «Євгенія Коваль»
    static func normalized(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // Кожне слово запиту — початок якогось слова імені; порядок як у телефонній книзі (2 перед 10)
    static func matches<T>(_ items: [T], query: String, name: (T) -> String) -> [T] {

        let words = words(of: query)
        guard !words.isEmpty else { return [] }

        return items
            .filter { item in
                let nameWords = self.words(of: name(item))
                return words.allSatisfy { word in nameWords.contains { $0.hasPrefix(word) } }
            }
            .sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
    }

    private static func words(of text: String) -> [String] {
        text
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace || $0 == "-" })
            .map(String.init)
    }
}
