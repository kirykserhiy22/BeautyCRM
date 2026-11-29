//
//  ClientSearchTests.swift
//  BeautyCRMTests
//

import XCTest
@testable import BeautyCRM

final class ClientSearchTests: XCTestCase {

    private let names = ["Тетяна Ковток", "Яна", "Без імені 10", "Без імені 2", "Без Імені 3", "Анна-Марія Яновська", "Євгенія"]

    private func search(_ query: String) -> [String] {
        ClientSearch.matches(names, query: query) { $0 }
    }

    func testWordStartOnly() {
        XCTAssertEqual(search("Яна"), ["Яна"], "Тетяну не знаходить")
        XCTAssertEqual(search("ян"), ["Анна-Марія Яновська", "Яна"])
        XCTAssertEqual(search("марія"), ["Анна-Марія Яновська"])
        XCTAssertEqual(search("ков"), ["Тетяна Ковток"])
    }

    func testAllMatchesInNaturalOrder() {
        XCTAssertEqual(search("без імені"), ["Без імені 2", "Без Імені 3", "Без імені 10"])
    }

    func testSpacesIgnored() {
        XCTAssertEqual(search("Євгенія  "), ["Євгенія"])
        XCTAssertEqual(search("   "), [])
        XCTAssertEqual(ClientSearch.normalized("  Євгенія   Коваль "), "Євгенія Коваль")
    }
}
