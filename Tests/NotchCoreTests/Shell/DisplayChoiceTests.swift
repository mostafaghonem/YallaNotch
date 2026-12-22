import Testing

@testable import NotchCore

struct DisplayChoiceTests {
    /// In screen order. Display 2 is the built-in one.
    private func shown(_ displays: [Int], all: Bool) -> [Int] {
        DisplayChoice.shown(displays, showsOnAll: all) { $0 == 2 }
    }

    @Test func everyDisplayWhenAllAreOn() {
        #expect(shown([1, 2, 3], all: true) == [1, 2, 3])
    }

    @Test func onlyTheBuiltInOneWhenItIsThere() {
        #expect(shown([1, 2, 3], all: false) == [2])
    }

    /// The lid is closed: without this there would be no panel, and no way to Settings.
    @Test func theMainOneWhenThereIsNoBuiltIn() {
        #expect(shown([3, 1], all: false) == [3])
    }

    @Test(arguments: [true, false])
    func noneWhenThereIsNoDisplay(all: Bool) {
        #expect(shown([], all: all) == [])
    }
}
