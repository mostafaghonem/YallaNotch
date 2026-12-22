import Foundation
import NotchCore
import Testing

struct LineSplitterTests {
    private func strings(_ lines: [Data]) -> [String] {
        lines.map { String(decoding: $0, as: UTF8.self) }
    }

    @Test func wholeLinesComeOutAndTheRestWaits() {
        var splitter = LineSplitter()
        #expect(strings(splitter.append(Data("one\ntwo\nthr".utf8))) == ["one", "two"])
        #expect(strings(splitter.append(Data("ee".utf8))) == [])
        #expect(strings(splitter.append(Data("\nfour\n".utf8))) == ["three", "four"])
    }

    @Test func arabicSurvivesBeingCutInsideACharacter() {
        let line = "أغنية الاختبار الأولى - مرحبا"
        let bytes = Array((line + "\n").utf8)
        for cut in 0...bytes.count {
            var splitter = LineSplitter()
            let lines = splitter.append(Data(bytes[..<cut])) + splitter.append(Data(bytes[cut...]))
            #expect(strings(lines) == [line])
        }
    }

    @Test func emptyLinesAreDropped() {
        var splitter = LineSplitter()
        #expect(strings(splitter.append(Data("\n\na\n\n".utf8))) == ["a"])
    }

    @Test func aLineBeyondTheLimitIsDroppedWholeAndTheNextOneStillArrives() {
        var splitter = LineSplitter(limit: 4)
        #expect(splitter.append(Data("abcdefg".utf8)).isEmpty)
        #expect(splitter.append(Data("hij".utf8)).isEmpty)
        #expect(strings(splitter.append(Data("k\nok\n".utf8))) == ["ok"])
        #expect(strings(splitter.append(Data("toolong\nyes\n".utf8))) == ["yes"])
    }
}
