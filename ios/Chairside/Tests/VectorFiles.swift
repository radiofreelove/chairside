import Foundation
import XCTest

@testable import Chairside

/// One JSON object from a file in `test_vectors/`.
///
/// Every read either gives a value of exactly the requested kind or fails the
/// test that asked for it.
struct VectorObject {
  /// The decoded object itself.
  let raw: [String: Any]

  /// Wraps `value`, which must be a JSON object.
  init(_ value: Any?, file: StaticString = #filePath, line: UInt = #line) throws {
    raw = try XCTUnwrap(value as? [String: Any], "Expected an object", file: file, line: line)
  }

  /// Opens the file called `name` from the test bundle.
  init(file name: String) throws {
    let bundle = Bundle(for: ChairsideCoreParityTests.self)
    let url = try XCTUnwrap(
      bundle.url(forResource: name, withExtension: "json"), "\(name).json is missing")
    try self.init(JSONSerialization.jsonObject(with: Data(contentsOf: url)))
  }

  /// A required value of the kind `Value`.
  func value<Value>(
    _ key: String, as kind: Value.Type = Value.self,
    file: StaticString = #filePath, line: UInt = #line
  ) throws -> Value {
    try XCTUnwrap(raw[key] as? Value, "\(key) is missing or wrong", file: file, line: line)
  }

  /// Text that may be null or missing.
  func optionalText(_ key: String) -> String? { raw[key] as? String }

  /// A required string.
  func text(_ key: String) throws -> String { try value(key) }

  /// A required list of strings.
  func texts(_ key: String) throws -> [String] { try value(key) }

  /// A required whole number.
  func integer(_ key: String) throws -> Int { try value(key) }

  /// A required number.
  func number(_ key: String) throws -> Double {
    let number: NSNumber = try value(key)
    return number.doubleValue
  }

  /// A required list of numbers.
  func numbers(_ key: String) throws -> [Double] {
    let numbers: [NSNumber] = try value(key)
    return numbers.map(\.doubleValue)
  }

  /// A required true or false.
  func flag(_ key: String) throws -> Bool { try value(key) }

  /// A required object.
  func object(_ key: String) throws -> VectorObject { try VectorObject(raw[key]) }

  /// A required list of objects.
  func objects(_ key: String) throws -> [VectorObject] {
    let items: [Any] = try value(key)
    return try items.map { try VectorObject($0) }
  }

  /// The object that `key` holds, written as JSON again.
  func json(_ key: String) throws -> Data {
    try JSONSerialization.data(withJSONObject: object(key).raw)
  }

  /// The moment that `key` holds.
  func moment(_ key: String) throws -> Date { try date(of: text(key)) }

  /// The public keys of a file, by key id.
  func trustedKeys() throws -> [String: Data] {
    let keys: [String: String] = try value("trusted_keys")
    return try keys.mapValues { try XCTUnwrap(StrictBase64.decode($0)) }
  }

  private func date(of text: String) throws -> Date {
    let timestamp = try XCTUnwrap(ChairsideTimestamp(text), "\(text) is not a timestamp")
    return Date(timeIntervalSince1970: TimeInterval(timestamp.secondsSince1970))
  }
}

/// The bytes that `hex` writes.
func bytes(ofHex hex: String) throws -> Data {
  let digits = try hex.map { try XCTUnwrap($0.hexDigitValue, "\($0) is not a hex digit") }
  XCTAssertTrue(digits.count.isMultiple(of: 2), "Odd hex length")
  return Data(
    stride(from: 0, to: digits.count - 1, by: 2).map { UInt8(digits[$0] * 16 + digits[$0 + 1]) })
}

/// The JSON object that `value` is stored as.
func storedObject(_ value: some Encodable) throws -> NSDictionary {
  let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
  return try XCTUnwrap(object as? NSDictionary)
}
