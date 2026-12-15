import ReaderCore

enum PageRangeChecks {
    static func run(_ r: CheckRunner) {
        r.expectEqual(try? PageRangeParser.parse("1-3, 5", pageCount: 10), [0, 1, 2, 4], "simple ranges")
        r.expectEqual(try? PageRangeParser.parse("3,1,3", pageCount: 5), [0, 2], "dedupe and sort")
        r.expectEqual(try? PageRangeParser.parse("8-", pageCount: 10), [7, 8, 9], "open upper bound")
        r.expectEqual(try? PageRangeParser.parse("-2", pageCount: 10), [0, 1], "open lower bound")
        r.expectEqual(try? PageRangeParser.parse(" 2 ; 4 ", pageCount: 5), [1, 3], "semicolons and spaces")
        r.expectThrows(PageRangeParser.ParseError.empty, "empty input") {
            _ = try PageRangeParser.parse(" , ", pageCount: 3)
        }
        r.expectThrows(PageRangeParser.ParseError.outOfBounds(11), "beyond end") {
            _ = try PageRangeParser.parse("11", pageCount: 10)
        }
        r.expectThrows(PageRangeParser.ParseError.outOfBounds(0), "page zero") {
            _ = try PageRangeParser.parse("0", pageCount: 10)
        }
        r.expectThrows(PageRangeParser.ParseError.invalidToken("5-2"), "reversed range") {
            _ = try PageRangeParser.parse("5-2", pageCount: 10)
        }
        r.expectThrows(PageRangeParser.ParseError.invalidToken("1-2-3"), "double dash") {
            _ = try PageRangeParser.parse("1-2-3", pageCount: 10)
        }
        r.expectThrows(PageRangeParser.ParseError.invalidToken("٣"), "non-ASCII digits") {
            _ = try PageRangeParser.parse("٣", pageCount: 10)
        }
        r.expectThrows(PageRangeParser.ParseError.invalidToken("99999999999999999999"), "overflow") {
            _ = try PageRangeParser.parse("99999999999999999999", pageCount: 10)
        }
    }
}
