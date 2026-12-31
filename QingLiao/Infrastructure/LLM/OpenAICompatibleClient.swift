import Foundation

/// OpenAI-compatible 客户端：`GET {base}/models`、`POST {base}/chat/completions`（SSE 流式）。
/// 不做自动重试计费请求；只有未产生内容前的参数降级重试（stream_options / 采样参数），最多各一次。
final class OpenAICompatibleClient: @unchecked Sendable {
    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = 120
            configuration.timeoutIntervalForResource = 900
            configuration.waitsForConnectivity = false
            self.session = URLSession(configuration: configuration)
        }
    }

    /// 按用户输入原样使用（仅去尾部 `/`），不自动补 `/v1`。
    static func normalizeBaseURL(_ raw: String) -> URL? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasSuffix("/") { value.removeLast() }
        guard !value.isEmpty, let url = URL(string: value),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else {
            return nil
        }
        return url
    }

    // MARK: - 模型列表

    func fetchModels(baseURL: String, apiKey: String?) async throws -> [RemoteModel] {
        guard let base = Self.normalizeBaseURL(baseURL), let url = URL(string: base.absoluteString + "/models") else {
            throw LLMError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let apiKey, !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw Self.mapTransportError(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw LLMError.network("无效响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw Self.mapHTTPError(status: http.statusCode, body: String(data: data, encoding: .utf8) ?? "")
        }

        struct ModelsResponse: Decodable {
            struct Item: Decodable { let id: String }
            let data: [Item]?
        }
        guard let decoded = try? JSONDecoder().decode(ModelsResponse.self, from: data) else {
            throw LLMError.decoding("模型列表不是预期的 data[].id 结构")
        }
        var seen = Set<String>()
        var models: [RemoteModel] = []
        for item in decoded.data ?? [] {
            let id = item.id.trimmingCharacters(in: .whitespacesAndNewlines)
            if id.isEmpty || seen.contains(id) { continue }
            seen.insert(id)
            models.append(RemoteModel(id: id))
        }
        return models.sorted { $0.id.localizedCaseInsensitiveCompare($1.id) == .orderedAscending }
    }

    // MARK: - 流式对话

    func streamChat(_ request: ChatCompletionRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await self.runStream(
                        request: request,
                        allowStreamOptions: request.streamOptions,
                        allowSampling: true,
                        continuation: continuation
                    )
                    continuation.finish()
                } catch {
                    if Task.isCancelled {
                        continuation.finish(throwing: LLMError.cancelled)
                    } else {
                        continuation.finish(throwing: error)
                    }
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private func runStream(
        request: ChatCompletionRequest,
        allowStreamOptions: Bool,
        allowSampling: Bool,
        continuation: AsyncThrowingStream<StreamEvent, Error>.Continuation
    ) async throws {
        guard let base = Self.normalizeBaseURL(request.baseURL),
              let url = URL(string: base.absoluteString + "/chat/completions") else {
            throw LLMError.invalidURL
        }

        var payload: [String: Any] = [
            "model": request.model,
            "messages": request.messages.map { ["role": $0.role, "content": $0.content] },
            "stream": true
        ]
        if allowStreamOptions {
            payload["stream_options"] = ["include_usage": true]
        }
        if request.sendTemperature, allowSampling, let temperature = request.temperature {
            payload["temperature"] = temperature
        }
        if request.sendTopP, allowSampling, let topP = request.topP {
            payload["top_p"] = topP
        }
        if request.sendPenalties, allowSampling, let presence = request.presencePenalty {
            payload["presence_penalty"] = presence
        }
        if request.sendPenalties, allowSampling, let frequency = request.frequencyPenalty {
            payload["frequency_penalty"] = frequency
        }
        if let maxTokens = request.maxTokens {
            payload["max_tokens"] = maxTokens
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if let apiKey = request.apiKey, !apiKey.isEmpty {
            urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        do {
            urlRequest.httpBody = try JSONSerialization.data(withJSONObject: payload)
        } catch {
            throw LLMError.decoding("请求体无法编码")
        }

        let bytes: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytes, response) = try await session.bytes(for: urlRequest)
        } catch {
            throw Self.mapTransportError(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw LLMError.network("无效响应")
        }

        guard (200..<300).contains(http.statusCode) else {
            var body = ""
            do {
                for try await line in bytes.lines {
                    body += line
                    body += "\n"
                    if body.count > 4000 { break }
                }
            } catch {
                // 读取错误正文失败时保持空 body
            }
            if http.statusCode == 400 {
                if allowStreamOptions {
                    try await runStream(request: request, allowStreamOptions: false, allowSampling: allowSampling, continuation: continuation)
                    return
                }
                let hasSampling = request.temperature != nil || request.topP != nil || request.presencePenalty != nil || request.frequencyPenalty != nil
                if allowSampling, hasSampling {
                    try await runStream(request: request, allowStreamOptions: allowStreamOptions, allowSampling: false, continuation: continuation)
                    return
                }
            }
            throw Self.mapHTTPError(status: http.statusCode, body: body)
        }

        do {
            for try await line in bytes.lines {
                if Task.isCancelled { throw LLMError.cancelled }
                switch SSEParser.classify(line) {
                case .ignore:
                    continue
                case .done:
                    return
                case .data(let data):
                    guard let chunk = OpenAIChunkDecoder.decode(data) else { continue }
                    if let reasoning = chunk.reasoningDelta, !reasoning.isEmpty {
                        continuation.yield(.reasoning(reasoning))
                    }
                    if let content = chunk.contentDelta, !content.isEmpty {
                        continuation.yield(.delta(content))
                    }
                    if let usage = chunk.usage {
                        continuation.yield(.usage(usage))
                    }
                    if let reason = chunk.finishReason {
                        continuation.yield(.finished(reason: reason))
                    }
                }
            }
        } catch let error as LLMError {
            throw error
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled {
                throw LLMError.cancelled
            }
            throw Self.mapTransportError(error)
        }
    }

    // MARK: - 错误映射

    static func mapTransportError(_ error: Error) -> LLMError {
        if error is CancellationError { return .cancelled }
        if let urlError = error as? URLError {
            if urlError.code == .cancelled { return .cancelled }
            switch urlError.code {
            case .timedOut:
                return .network("连接超时，请检查网络或换一个 Base URL。")
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return .network("当前没有可用网络连接。")
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return .network("无法连接到该地址，请检查 Base URL 是否正确。")
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot:
                return .network("HTTPS 证书校验失败，请检查地址或改用 http（仅局域网）。")
            default:
                return .network(urlError.localizedDescription)
            }
        }
        return .network(error.localizedDescription)
    }

    static func mapHTTPError(status: Int, body: String) -> LLMError {
        let lowered = body.lowercased()
        switch status {
        case 401:
            return .unauthorized(body)
        case 403:
            return .forbidden(body)
        case 404:
            return .notFound(body)
        case 429:
            return .rateLimited(body)
        case 400, 413, 422:
            let looksLikeContext = lowered.contains("context")
                && (lowered.contains("length") || lowered.contains("maximum") || lowered.contains("too long") || lowered.contains("exceed") || lowered.contains("token"))
            if looksLikeContext || status == 413 {
                return .contextTooLong(body)
            }
            return .badRequest(status, body)
        default:
            if status >= 500 {
                return .server(status, body)
            }
            return .badRequest(status, body)
        }
    }
}
