import Foundation

/// SSE 行分类：`data: ...` / `[DONE]` / 忽略（空行、注释、event 等）。
enum SSEParser {
    enum Line: Equatable, Sendable {
        case data(String)
        case done
        case ignore
    }

    static func classify(_ line: String) -> Line {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .ignore }
        if trimmed.hasPrefix(":") { return .ignore }
        guard trimmed.hasPrefix("data:") else { return .ignore }
        let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" { return .done }
        if payload.isEmpty { return .ignore }
        return .data(String(payload))
    }
}

/// 单个流式分片解码后的增量。
struct StreamChunk: Equatable, Sendable {
    var contentDelta: String?
    var reasoningDelta: String?
    var finishReason: String?
    var usage: TokenUsage?
}

/// 解析 OpenAI-compatible 的 chat.completion.chunk JSON。
enum OpenAIChunkDecoder {
    static func decode(_ data: String) -> StreamChunk? {
        guard let raw = try? JSONSerialization.jsonObject(with: Data(data.utf8)),
              let object = raw as? [String: Any] else {
            return nil
        }
        var chunk = StreamChunk()

        if let choices = object["choices"] as? [[String: Any]], let first = choices.first {
            if let delta = first["delta"] as? [String: Any] {
                if let content = delta["content"] as? String, !content.isEmpty {
                    chunk.contentDelta = content
                }
                if let reasoning = delta["reasoning_content"] as? String, !reasoning.isEmpty {
                    chunk.reasoningDelta = reasoning
                } else if let reasoning = delta["reasoning"] as? String, !reasoning.isEmpty {
                    chunk.reasoningDelta = reasoning
                }
            }
            if let finish = first["finish_reason"] as? String, !finish.isEmpty {
                chunk.finishReason = finish
            }
        }

        if let usage = object["usage"] as? [String: Any] {
            let prompt = intValue(usage["prompt_tokens"])
            let completion = intValue(usage["completion_tokens"])
            var cached = 0
            if let details = usage["prompt_tokens_details"] as? [String: Any] {
                cached = intValue(details["cached_tokens"])
            }
            if cached == 0 {
                cached = intValue(usage["prompt_cache_hit_tokens"])
            }
            if cached == 0 {
                cached = intValue(usage["cache_read_input_tokens"])
            }
            let total = intValue(usage["total_tokens"])
            if prompt > 0 || completion > 0 {
                chunk.usage = TokenUsage(
                    promptTokens: prompt,
                    completionTokens: completion,
                    cachedTokens: max(0, min(cached, prompt)),
                    totalTokens: total > 0 ? total : prompt + completion,
                    source: "provider"
                )
            }
        }

        return chunk
    }

    private static func intValue(_ any: Any?) -> Int {
        if let value = any as? Int { return value }
        if let value = any as? Double { return Int(value) }
        if let value = any as? NSNumber { return value.intValue }
        return 0
    }
}
