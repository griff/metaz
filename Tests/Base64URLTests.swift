//
//  Base64URLTests.swift
//  MetaZTests
//

import XCTest
import MetaZKit

class Base64URLTests: XCTestCase {

    func testEncodingIsSafeInURLs() {
        // Plain base64 is "+/+/+w=="
        XCTAssertEqual(Data([0xfb, 0xff, 0xbf, 0xfb]).base64URLEncodedString(), "-_-_-w")
    }

    func testDecodingRestoresThePadding() {
        XCTAssertEqual(Data(base64URLEncoded: "-_-_-w"), Data([0xfb, 0xff, 0xbf, 0xfb]))
    }

    func testDecodingInvalidText() {
        XCTAssertNil(Data(base64URLEncoded: "not base64!"))
    }
}
