import XCTest
@testable import QingLiao

final class SSEParserTests: XCTestCase {

    func testLineClassification() {
        XCTAssertEqual(SSEParser.classify("data: {\"a\":1}"), .data("{\"a\":1}"))
        XCTAssertEqual(SSEParser.classify("data:[DONE]"), .done)
        XCTAssertEqual(SSEParser.classify("data: [DONE]"), .done)
        XCTAssertEqual(SSEParser.classify(""), .ignore)
        XCTAssertEqual(SSEParser.classify(": keep-alive"), .ignore)
        XCTAssertEqual(SSEParser.classify("event: message"), .ignore)
        XCTAssertEqual(SSEParser.classify("data: "), .ignore)
    }

    func testDecodeContentDelta() {
        let chunk = OpenAIChunkDecoder.decode("{\"choices\":[{\"delta\":{\"content\":\"你好\"}}]}")
        XCTAssertEqual(chunk?.contentDelta, "你好")
        XCTAssertNil(chunk?.reasoningDelta)
        XCTAssertNil(chunk?.usage)
    }

    func testDecodeReasoningDelta() {
        let chunk = OpenAIChunkDecoder.decode("{\"choices\":[{\"delta\":{\"reasoning_content\":\"先想一下\"}}]}")
        XCTAssertNil(chunk?.contentDelta)
        XCTAssertEqual(chunk?.reasoningDelta, "先想一下")
    }

    func testDecodeFinishAndUsage() {
        let json = """
        {"choices":[{"delta":{},"finish_reason":"stop"}],"usage":{"prompt_tokens":120,"completion_tokens":35,"total_tokens":155,"prompt_tokens_details":{"cached_tokens":64}}}
        """
        let chunk = OpenAIChunkDecoder.decode(json)
        XCTAssertEqual(chunk?.finishReason, "stop")
        let usage = chunk?.usage
        XCTAssertEqual(usage?.promptTokens, 120)
        XCTAssertEqual(usage?.completionTokens, 35)
        XCTAssertEqual(usage?.cachedTokens, 64)
        XCTAssertEqual(usage?.totalTokens, 155)
        XCTAssertEqual(usage?.source, "provider")
    }

    func testDecodeUsageFallbackFields() {
        let json = """
        {"choices":[],"usage":{"prompt_tokens":10,"completion_tokens":2,"prompt_cache_hit_tokens":4}}
        """
        let chunk = OpenAIChunkDecoder.decode(json)
        XCTAssertEqual(chunk?.usage?.cachedTokens, 4)
        XCTAssertEqual(chunk?.usage?.totalTokens, 12)
    }

    func testDecodeInvalidJSONReturnsNil() {
        XCTAssertNil(OpenAIChunkDecoder.decode("not json"))
        XCTAssertNil(OpenAIChunkDecoder.decode("{\"foo\":1}")?.contentDelta)
    }

    func testErrorMapping() {
        XCTAssertEqual(OpenAICompatibleClient.mapHTTPError(status: 401, body: ""), .unauthorized(""))
        XCTAssertEqual(OpenAICompatibleClient.mapHTTPError(status: 403, body: ""), .forbidden(""))
        XCTAssertEqual(OpenAICompatibleClient.mapHTTPError(status: 404, body: ""), .notFound(""))
        XCTAssertEqual(OpenAICompatibleClient.mapHTTPError(status: 429, body: ""), .rateLimited(""))
        XCTAssertEqual(OpenAICompatibleClient.mapHTTPError(status: 500, body: ""), .server(500, ""))
        let context = OpenAICompatibleClient.mapHTTPError(status: 400, body: "{\"error\":{\"message\":\"This model's maximum context length is 8192 tokens\"}}")
        XCTAssertTrue(context.isContextOverflow)
        let generic = OpenAICompatibleClient.mapHTTPError(status: 400, body: "bad temperature")
        XCTAssertFalse(generic.isContextOverflow)
        XCTAssertTrue(LLMError.unauthorized("").userMessage.contains("401"))
    }

    func testNormalizeBaseURL() {
        XCTAssertEqual(OpenAICompatibleClient.normalizeBaseURL("https://api.deepseek.com/v1/")?.absoluteString, "https://api.deepseek.com/v1")
        XCTAssertNil(OpenAICompatibleClient.normalizeBaseURL(""))
        XCTAssertNil(OpenAICompatibleClient.normalizeBaseURL("ftp://example.com"))
        XCTAssertNil(OpenAICompatibleClient.normalizeBaseURL("not a url"))
    }
}
