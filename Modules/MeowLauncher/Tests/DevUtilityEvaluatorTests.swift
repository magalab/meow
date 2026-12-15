import Foundation
import Testing
@testable import MeowLauncher

struct DevUtilityEvaluatorTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_700_000_000) // 2023-11-14T22:13:20Z
    private let fixedUUID = UUID(uuidString: "550E8400-E29B-41D4-A716-446655440000")!
    private let utc = TimeZone(secondsFromGMT: 0)!

    private func makeEvaluator() -> DevUtilityEvaluator {
        let date = fixedDate
        let uuid = fixedUUID
        return DevUtilityEvaluator(
            now: { date },
            uuidGenerator: { uuid },
            timeZone: utc
        )
    }

    @Test func currentTimestampKeywordsReturnSecondsMillisecondsAndISO() {
        let evaluator = makeEvaluator()
        for keyword in ["now", "ts", "TIMESTAMP"] {
            let results = evaluator.evaluate(keyword)
            #expect(results.count == 3)
            #expect(results[0].copyText == "1700000000")
            #expect(results[1].copyText == "1700000000000")
            #expect(results[2].copyText == "2023-11-14T22:13:20Z")
        }
    }

    @Test func uuidReturnsLowercaseAndUppercase() {
        let results = makeEvaluator().evaluate("uuid")
        #expect(results.count == 2)
        #expect(results[0].copyText == "550e8400-e29b-41d4-a716-446655440000")
        #expect(results[1].copyText == "550E8400-E29B-41D4-A716-446655440000")
    }

    @Test func autoTimestampDetectsSecondsAndMilliseconds() {
        let evaluator = makeEvaluator()

        let secResults = evaluator.evaluate("1700000000")
        #expect(secResults.count == 2)
        #expect(secResults[0].copyText == "2023-11-14 22:13:20")
        #expect(secResults[1].copyText == "2023-11-14T22:13:20Z")

        let msResults = evaluator.evaluate("1700000000123")
        #expect(msResults.count == 2)
        #expect(msResults[0].copyText == "2023-11-14 22:13:20.123")
        #expect(msResults[1].copyText == "2023-11-14T22:13:20Z")

        // Short numbers should not trigger timestamp conversion.
        #expect(evaluator.evaluate("12345").isEmpty)
    }

    @Test func autoDateStringConvertsToTimestamp() {
        let evaluator = makeEvaluator()
        let results = evaluator.evaluate("2023-11-14 22:13:20")
        #expect(results.count == 2)
        #expect(results[0].copyText == "1700000000")
        #expect(results[1].copyText == "1700000000000")

        let isoResults = evaluator.evaluate("2023-11-14T22:13:20Z")
        #expect(isoResults.count == 2)
        #expect(isoResults[0].copyText == "1700000000")
    }

    @Test func base64EncodeAndDecodePreserveCase() {
        let evaluator = makeEvaluator()
        let encoded = evaluator.evaluate("b64 Hello Meow")
        #expect(encoded.count == 1)
        #expect(encoded[0].copyText == "SGVsbG8gTWVvdw==")

        // Handles missing padding and URL-safe Base64 as well.
        let decoded = evaluator.evaluate("b64d SGVsbG8gTWVvdw")
        #expect(decoded.count == 1)
        #expect(decoded[0].copyText == "Hello Meow")
    }

    @Test func urlEncodeAndDecode() {
        let evaluator = makeEvaluator()
        let encoded = evaluator.evaluate("url a=1&b=hello world")
        #expect(encoded.count == 1)
        #expect(encoded[0].copyText == "a%3D1%26b%3Dhello%20world")

        let decoded = evaluator.evaluate("urld a%3D1%26b%3Dhello%20world")
        #expect(decoded.count == 1)
        #expect(decoded[0].copyText == "a=1&b=hello world")
    }

    @Test func hashFunctionsProduceExpectedDigests() {
        let evaluator = makeEvaluator()

        let md5 = evaluator.evaluate("md5 hello")
        #expect(md5.first?.copyText == "5d41402abc4b2a76b9719d911017c592")

        let sha1 = evaluator.evaluate("sha1 hello")
        #expect(sha1.first?.copyText == "aaf4c61ddcc5e8a2dabede0f3b482cd9aea9434d")

        let sha256 = evaluator.evaluate("sha256 hello")
        #expect(sha256.first?.copyText == "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")
    }

    @Test func jwtAutoDecodesHeaderPayloadAndExpiry() {
        let header = #"{"alg":"HS256","typ":"JWT"}"#
        let payload = #"{"exp":1700003600,"sub":"panda"}"#
        let h64 = Data(header.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let p64 = Data(payload.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let token = "\(h64).\(p64).sig"

        let results = makeEvaluator().evaluate(token)
        #expect(results.count == 2)
        #expect(results[0].subtitle.contains("Valid until 2023-11-14 23:13:20"))
        #expect(results[0].copyText.contains(#""sub" : "panda""#))
        #expect(results[1].subtitle == "JWT Header")
    }

    @Test func hexAndBinaryConversionsWork() {
        let evaluator = makeEvaluator()

        let fromHex = evaluator.evaluate("0xff")
        #expect(fromHex.count == 2)
        #expect(fromHex[0].copyText == "255")
        #expect(fromHex[1].copyText == "0b11111111")

        #expect(evaluator.evaluate("hex 255").first?.copyText == "0xFF")
        #expect(evaluator.evaluate("bin 10").first?.copyText == "0b1010")
    }

    @Test func hexColorConvertsToRGBHSLAndSwiftUI() {
        let results = makeEvaluator().evaluate("#FF5733")
        #expect(results.count == 3)
        #expect(results[0].copyText == "rgb(255, 87, 51)")
        #expect(results[1].copyText == "hsl(11, 100%, 60%)")
        #expect(results[2].copyText == "Color(red: 1.000, green: 0.341, blue: 0.200)")
    }

    @Test func normalAppQueriesReturnEmpty() {
        let evaluator = makeEvaluator()
        #expect(evaluator.evaluate("safari").isEmpty)
        #expect(evaluator.evaluate("terminal").isEmpty)
        #expect(evaluator.evaluate("1 + 2").isEmpty)
    }
}
