//
//  ContentRatingTests.swift
//  TheTVDBTests
//

import XCTest
import MetaZKit

class ContentRatingTests: XCTestCase {

    /// The name of the rating MetaZ picks
    private func rating(_ ratings: (country: String?, name: String?)...) -> String? {
        guard let value = Search.tvRating(from: ratings) else { return nil }
        let names = (MZTag.lookup(withIdentifier: MZRatingTagIdent) as? MZEnumTag)?.valueNames() as? [String]
        return names?[value.intValue]
    }

    func testUSRatingIsPreferred() {
        XCTAssertEqual(rating(("BR", "14"), ("CA", "PG"), ("US", "TV-14")), "TV-14")
        XCTAssertEqual(rating(("US", "TV-14"), ("CA", "PG"), ("BR", "14")), "TV-14")
    }

    func testCountryDecidesBetweenSameNames() {
        for (country, name, expected) in [("CA", "PG", "PG (CA-TV)"), ("CA", "14+", "14+"),
            ("GB", "12", "12 (UK)"), ("DE", "12", "FSK-12"), ("AU", "M", "M (AU-TV)"),
            ("IE", "MA", "MA (IE-TV)"), ("NZ", "G", "G (NZ-TV)")] {
            XCTAssertEqual(rating((country, name)), expected, "\(country) \(name)")
        }
    }

    func testUnknownRatingsAreSkipped() {
        XCTAssertEqual(rating(("US", ""), ("BR", "14"), ("CA", "PG")), "PG (CA-TV)")
        XCTAssertNil(rating(("BR", "14")))
        XCTAssertNil(rating((nil, "PG")))
        XCTAssertNil(rating())
    }
}
