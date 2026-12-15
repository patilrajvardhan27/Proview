import Foundation

/// Minimal assertion harness, so logic can be verified without Xcode's test frameworks.
final class CheckRunner {
    private(set) var failures: [String] = []
    private var count = 0

    func expect(_ condition: @autoclosure () -> Bool, _ message: String,
                file: StaticString = #fileID, line: UInt = #line) {
        count += 1
        if !condition() { failures.append("\(file):\(line) — \(message)") }
    }

    func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String,
                                   file: StaticString = #fileID, line: UInt = #line) {
        expect(actual == expected, "\(message): expected \(expected), got \(actual)", file: file, line: line)
    }

    func expectThrows<E: Error & Equatable>(_ expected: E, _ message: String,
                                            file: StaticString = #fileID, line: UInt = #line,
                                            _ body: () throws -> Void) {
        count += 1
        do {
            try body()
            failures.append("\(file):\(line) — \(message): no error thrown")
        } catch let error as E where error == expected {
            return
        } catch {
            failures.append("\(file):\(line) — \(message): unexpected error \(error)")
        }
    }

    func report() -> Int32 {
        failures.forEach { print("FAIL \($0)") }
        print("\(count - failures.count)/\(count) checks passed")
        return failures.isEmpty ? 0 : 1
    }
}
