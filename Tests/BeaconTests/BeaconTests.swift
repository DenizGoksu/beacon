import XCTest
@testable import Beacon

@MainActor
final class CalculatorTests: XCTestCase {
    func testArithmetic() {
        XCTAssertEqual(Calculator.evaluate("2+3*4"), 14)
        XCTAssertEqual(Calculator.evaluate("(2+3)*4"), 20)
        XCTAssertEqual(Calculator.evaluate("2^3^2"), 512)
        XCTAssertEqual(Calculator.evaluate("-4+10"), 6)
        XCTAssertEqual(Calculator.evaluate("128 × 3,5"), 448)
        XCTAssertEqual(Calculator.evaluate("2400*18%"), 432)
        XCTAssertEqual(Calculator.evaluate("10 ÷ 4"), 2.5)
    }

    func testRejectsNonMath() {
        XCTAssertNil(Calculator.evaluate("2026"))
        XCTAssertNil(Calculator.evaluate("safari"))
        XCTAssertNil(Calculator.evaluate("1/0"))
        XCTAssertNil(Calculator.evaluate("2+"))
        XCTAssertNil(Calculator.evaluate("(1+2"))
        XCTAssertNil(Calculator.evaluate("iphone 15 pro-max"))
        XCTAssertNil(Calculator.evaluate(String(repeating: "(", count: 100) + "1"))
    }
}

@MainActor
final class LiveActivityTests: XCTestCase {
    func testStartUpdateEnd() {
        let store = LiveActivityStore()
        var changes: [LiveActivityStore.Change] = []
        store.onChange = { _, change in changes.append(change) }

        XCTAssertTrue(store.handle(URL(string: "beacon://activity/start?id=build&title=Derleniyor&symbol=hammer.fill&tint=green&progress=40")!))
        XCTAssertEqual(store.current?.title, "Derleniyor")
        XCTAssertEqual(store.current?.symbol, "hammer.fill")
        XCTAssertEqual(store.current?.tint, .green)
        XCTAssertEqual(store.current?.progress, 0.4)

        store.handle(URL(string: "beacon://activity?id=build&progress=0.9&subtitle=%C3%87ay")!)
        XCTAssertEqual(store.current?.progress, 0.9)
        XCTAssertEqual(store.current?.subtitle, "Çay")
        XCTAssertEqual(store.current?.title, "Derleniyor")

        store.handle(URL(string: "beacon://activity/end?id=build")!)
        XCTAssertNil(store.current)
        XCTAssertEqual(changes, [.started, .updated, .ended])
    }

    func testRejectsBadInput() {
        let store = LiveActivityStore()
        XCTAssertFalse(store.handle(URL(string: "beacon://activity?title=noid")!))
        XCTAssertFalse(store.handle(URL(string: "beacon://activity?id=bad%20id")!))
        XCTAssertFalse(store.handle(URL(string: "beacon://other?id=x")!))
        XCTAssertFalse(store.handle(URL(string: "https://activity?id=x")!))
        XCTAssertFalse(store.handle(URL(string: "beacon://activity/delete?id=x")!))
        // Var olmayan simge ve renk yok sayılır; varsayılanlar kalır.
        store.handle(URL(string: "beacon://activity?id=x&symbol=not.a.symbol&tint=chartreuse&progress=abc")!)
        XCTAssertEqual(store.current?.symbol, "sparkles")
        XCTAssertEqual(store.current?.tint, .blue)
        XCTAssertNil(store.current?.progress)
    }

    func testSanitizesAndLimits() {
        let store = LiveActivityStore()
        let long = String(repeating: "a", count: 500)
        store.handle(URL(string: "beacon://activity?id=x&title=\(long)&subtitle=a%0Ab")!)
        XCTAssertEqual(store.current?.title.count, 60)
        XCTAssertEqual(store.current?.subtitle, "ab")
        for i in 0..<10 { store.handle(URL(string: "beacon://activity?id=a\(i)")!) }
        XCTAssertLessThanOrEqual(store.activities.count, LiveActivityStore.maxCount)
    }

    func testRateLimit() {
        let store = LiveActivityStore()
        let accepted = (0..<50).filter { _ in store.handle(URL(string: "beacon://activity?id=spam")!) }.count
        XCTAssertEqual(accepted, 20)
    }
}

@MainActor
final class AirDropTests: XCTestCase {
    func testQuarantineParsing() {
        let now = Date()
        let hex = String(UInt64(now.timeIntervalSince1970), radix: 16)
        XCTAssertTrue(AirDropMonitor.isRecentAirDrop(quarantine: "0083;\(hex);sharingd;8E1C7C3A", now: now))
        XCTAssertFalse(AirDropMonitor.isRecentAirDrop(quarantine: "0083;\(hex);Safari;8E1C7C3A", now: now))
        let old = String(UInt64(now.timeIntervalSince1970 - 3600), radix: 16)
        XCTAssertFalse(AirDropMonitor.isRecentAirDrop(quarantine: "0083;\(old);sharingd;", now: now))
        XCTAssertFalse(AirDropMonitor.isRecentAirDrop(quarantine: "garbage", now: now))
    }
}

@MainActor
final class SearchTests: XCTestCase {
    func testNormalizeTurkish() {
        XCTAssertEqual(SearchService.normalize("Hesap Makinesi"), "hesap makinesi")
        XCTAssertEqual(SearchService.normalize("IŞIK"), "isik")
        XCTAssertEqual(SearchService.normalize("Müzik"), "muzik")
    }

    func testRanking() {
        let search = SearchService()
        search.applyPreview(query: "vsc", apps: ["Visual Studio Code", "Safari", "VLC"])
        XCTAssertEqual(search.results.first?.title, "Visual Studio Code")
        search.query = "saf"
        XCTAssertEqual(search.results.first?.title, "Safari")
        XCTAssertEqual(search.results.last?.id, "web")
        search.query = "12*12"
        XCTAssertEqual(search.results.first?.kind, .calculation("144"))
    }
}

@MainActor
final class AppIndexTests: XCTestCase {
    func testFindsSystemApps() {
        let search = SearchService()
        search.prepare()
        let found = expectation(description: "dizin")
        func poll() {
            search.query = ""
            search.query = "safari"
            if search.results.count > 1 { found.fulfill() } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: poll) }
        }
        poll()
        wait(for: [found], timeout: 10)
        XCTAssertEqual(search.results.first?.title, "Safari")
    }
}

// MARK: - Asistan yanıt akışları

@MainActor
final class ClaudeStreamTests: XCTestCase {
    private func lines(_ text: String) -> AsyncStream<String> {
        AsyncStream { continuation in
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) { continuation.yield(String(line)) }
            continuation.finish()
        }
    }

    func testCollectsTextAndThinkingBlocks() async throws {
        let stream = """
        event: message_start
        data: {"type":"message_start","message":{"id":"msg_1","type":"message","role":"assistant","content":[]}}

        event: content_block_start
        data: {"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"sig123"}}

        event: content_block_start
        data: {"type":"content_block_start","index":1,"content_block":{"type":"text","text":""}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Mer"}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"haba"}}

        event: message_delta
        data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":3}}

        event: message_stop
        data: {"type":"message_stop"}
        """
        var shown = ""
        let blocks = try await AnthropicStream.consume(lines(stream)) { shown += $0 }
        XCTAssertEqual(shown, "Merhaba")
        XCTAssertEqual(blocks.count, 2)
        XCTAssertEqual(blocks[0]["type"] as? String, "thinking")
        XCTAssertEqual(blocks[0]["signature"] as? String, "sig123")
        XCTAssertEqual(blocks[1]["text"] as? String, "Merhaba")
    }

    func testRefusalAndErrorsThrow() async {
        let refusal = """
        data: {"type":"message_delta","delta":{"stop_reason":"refusal"}}
        """
        do {
            _ = try await AnthropicStream.consume(lines(refusal)) { _ in }
            XCTFail("ret hata vermeli")
        } catch {}

        let overloaded = """
        event: error
        data: {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}
        """
        do {
            _ = try await AnthropicStream.consume(lines(overloaded)) { _ in }
            XCTFail("hata olayı hata vermeli")
        } catch let error as AssistantError {
            XCTAssertFalse(error.message.isEmpty)
        } catch { XCTFail("beklenmeyen hata") }
    }

    func testThinkingBeforeFallbackIsNotEchoed() async throws {
        let stream = """
        data: {"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}
        data: {"type":"content_block_start","index":1,"content_block":{"type":"text","text":"Ya"}}
        data: {"type":"content_block_start","index":2,"content_block":{"type":"fallback"}}
        data: {"type":"content_block_start","index":3,"content_block":{"type":"text","text":""}}
        data: {"type":"content_block_delta","index":3,"delta":{"type":"text_delta","text":"nıt"}}
        """
        let blocks = try await AnthropicStream.consume(lines(stream)) { _ in }
        XCTAssertEqual(blocks.map { $0["type"] as? String }, ["text", "fallback", "text"])
    }
}

@MainActor
final class AssistantProviderStreamTests: XCTestCase {
    private func lines(_ text: String) -> AsyncStream<String> {
        AsyncStream { continuation in
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) { continuation.yield(String(line)) }
            continuation.finish()
        }
    }

    func testResponsesStreamText() async throws {
        let stream = """
        event: response.created
        data: {"type":"response.created","response":{"id":"resp_1"}}

        event: response.output_text.delta
        data: {"type":"response.output_text.delta","delta":"Selam"}

        event: response.output_text.delta
        data: {"type":"response.output_text.delta","delta":"!"}

        event: response.completed
        data: {"type":"response.completed","response":{"id":"resp_1"}}

        data: [DONE]
        """
        var shown = ""
        try await ResponsesStream.consume(lines(stream), provider: .openai) { shown += $0 }
        XCTAssertEqual(shown, "Selam!")
    }

    func testResponsesStreamFailure() async {
        let stream = """
        data: {"type":"response.failed","response":{"error":{"code":"server_error","message":"Bir sorun oldu"}}}
        """
        do {
            try await ResponsesStream.consume(lines(stream), provider: .grok) { _ in }
            XCTFail("hata vermeli")
        } catch let error as AssistantError {
            XCTAssertEqual(error.message, "Bir sorun oldu")
        } catch { XCTFail("beklenmeyen hata") }
    }

    func testGeminiStreamSkipsThoughtsButKeepsThem() async throws {
        let stream = """
        data: {"candidates":[{"content":{"role":"model","parts":[{"text":"düşünce","thought":true}]}}]}

        data: {"candidates":[{"content":{"role":"model","parts":[{"text":"Merhaba","thoughtSignature":"abc"}]}}]}

        data: {"candidates":[{"content":{"role":"model","parts":[{"text":" dünya"}]},"finishReason":"STOP"}]}
        """
        var shown = ""
        let parts = try await GeminiStream.consume(lines(stream)) { shown += $0 }
        XCTAssertEqual(shown, "Merhaba dünya")
        XCTAssertEqual(parts.count, 3)
        XCTAssertEqual(parts[1]["thoughtSignature"] as? String, "abc")
    }

    func testGeminiBlockedPrompt() async {
        let stream = """
        data: {"promptFeedback":{"blockReason":"SAFETY"}}
        """
        do {
            _ = try await GeminiStream.consume(lines(stream)) { _ in }
            XCTFail("engellenmeli")
        } catch {}
    }

    func testErrorBodies() {
        let openAI = AssistantRequest.errorDetail(Data(#"{"error":{"message":"Incorrect API key provided","type":"invalid_request_error"}}"#.utf8))
        XCTAssertTrue(AssistantRequest.error(status: 401, detail: openAI, provider: .openai, model: "x").message.contains("OpenAI"))
        let gemini = AssistantRequest.errorDetail(Data(#"{"error":{"code":400,"message":"API key not valid. Please pass a valid API key.","status":"INVALID_ARGUMENT"}}"#.utf8))
        XCTAssertTrue(AssistantRequest.error(status: 400, detail: gemini, provider: .gemini, model: "x").message.contains("Google"))
        let xai = AssistantRequest.errorDetail(Data(#"{"code":"Client specified an invalid argument","error":"Model not found"}"#.utf8))
        XCTAssertEqual(xai.message, "Model not found")
    }

    func testModelIDValidation() {
        XCTAssertTrue(AIProvider.isValidModelID("gemini-3.8-flash"))
        XCTAssertFalse(AIProvider.isValidModelID("../../evil"))
        XCTAssertFalse(AIProvider.isValidModelID("model?key=1"))
        XCTAssertFalse(AIProvider.isValidModelID(""))
    }
}

@MainActor
final class ClipboardStackTests: XCTestCase {
    private func makeHistory() -> ClipboardHistory {
        let suite = "beacon.tests.\(UUID().uuidString)"
        let prefs = Preferences(defaults: UserDefaults(suiteName: suite)!)
        prefs.language = .turkish
        return ClipboardHistory(prefs: prefs)
    }

    func testStackingKeepsTapOrderAndSkipsImages() {
        let history = makeHistory()
        let a = ClipboardItem(content: .text("a"), date: .now, appName: nil, appBundleID: nil, appIcon: nil)
        let b = ClipboardItem(content: .text("b"), date: .now, appName: nil, appBundleID: nil, appIcon: nil)
        let image = ClipboardItem(content: .image(NSImage(size: NSSize(width: 1, height: 1))), date: .now,
                                  appName: nil, appBundleID: nil, appIcon: nil)
        history.applyPreview([a, b, image])
        history.startStacking()
        XCTAssertTrue(history.stacking)
        history.toggleStack(b)
        history.toggleStack(a)
        history.toggleStack(image)
        XCTAssertEqual(history.stack, [b.id, a.id])
        history.cancelStack()
        XCTAssertFalse(history.stacking)
        XCTAssertTrue(history.stack.isEmpty)
    }

    func testCardAge() {
        Preferences.shared.language = .turkish
        let now = Date()
        XCTAssertEqual(ClipboardCard.age(of: now.addingTimeInterval(-10), now: now), "şimdi")
        XCTAssertEqual(ClipboardCard.age(of: now.addingTimeInterval(-300), now: now), "5 dk")
        XCTAssertEqual(ClipboardCard.age(of: now.addingTimeInterval(-3700), now: now), "1 sa")
    }
}

@MainActor
final class AirDropMonitorTests: XCTestCase {
    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("airdrop-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }

    private func drop(_ name: String, in folder: URL, agent: String) throws {
        let url = folder.appendingPathComponent(name)
        try Data(repeating: 7, count: 2048).write(to: url)
        let stamp = String(UInt64(Date().timeIntervalSince1970), radix: 16)
        let value = "0081;\(stamp);\(agent);\(UUID().uuidString)"
        let result = url.withUnsafeFileSystemRepresentation { path in
            setxattr(path!, "com.apple.quarantine", value, value.utf8.count, 0, 0)
        }
        XCTAssertEqual(result, 0)
    }

    /// Klasöre yeni bir AirDrop dosyası düşünce kart açılır.
    func testDetectsNewAirDropFile() throws {
        let folder = try makeFolder()
        let monitor = AirDropMonitor()
        let received = expectation(description: "AirDrop fark edildi")
        var files: [URL] = []
        monitor.onReceive = { urls in files = urls; received.fulfill() }
        monitor.watch(folder)
        try drop("IMG_0001.jpg", in: folder, agent: "sharingd")
        wait(for: [received], timeout: 8)
        XCTAssertEqual(files.map(\.lastPathComponent), ["IMG_0001.jpg"])
        monitor.stop()
    }

    /// Tarayıcıdan inen dosya AirDrop sayılmaz.
    func testIgnoresBrowserDownload() throws {
        let folder = try makeFolder()
        let monitor = AirDropMonitor()
        let none = expectation(description: "AirDrop yok")
        none.isInverted = true
        monitor.onReceive = { _ in none.fulfill() }
        monitor.watch(folder)
        try drop("report.pdf", in: folder, agent: "Chrome")
        wait(for: [none], timeout: 4)
        monitor.stop()
    }
}
