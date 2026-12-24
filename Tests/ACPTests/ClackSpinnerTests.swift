@testable import acpx
import Foundation
import Testing

/// skill-install's spinner (#294), as clack's draws.
struct ClackSpinnerTests {
    /// A tick the timer began before the spinner finished — waiting for its lock meanwhile —
    /// draws nothing after the finishing line.
    @Test func aLateTickDrawsNothingAfterTheEnd() throws {
        var descriptors: [Int32] = [0, 0]
        try #require(pipe(&descriptors) == 0)
        defer { close(descriptors[0]) }
        let spinner = ClackSpinner(on: ClackTerminal(input: descriptors[0], output: descriptors[1]))
        spinner.start("Installing 1 target...")
        spinner.finish("Install complete.", failed: false)
        spinner.tick()
        close(descriptors[1])
        let shown = String(decoding: FileHandle(fileDescriptor: descriptors[0]).readDataToEndOfFile(), as: UTF8.self)
        #expect(shown.hasSuffix("Install complete.\n\u{1B}[?25h"), "\(shown.debugDescription)")
    }

    /// The frames are colored exactly when the lines around them are, as clack's are, though the
    /// timer draws them on a queue of its own (#368) — whatever standard output is.
    @Test(arguments: [true, false])
    func theFramesAreColoredAsTheLinesAroundThem(_ colors: Bool) throws {
        let terminal = try PseudoTerminal()
        ClackText.$colorsGiven.withValue(colors) {
            let spinner = ClackSpinner(on: ClackTerminal(input: terminal.secondary, output: terminal.secondary))
            spinner.start("Installing 1 target...")
            // Only a frame shows the message.
            _ = terminal.read(until: "Installing 1 target")
            spinner.finish("Install complete.", failed: false)
        }
        let shown = terminal.rest(after: 0)
        let bar = colors ? "\u{1B}[90m\u{2502}\u{1B}[39m\r\n" : "\u{2502}\r\n"
        let frame = (colors ? "\u{1B}[35m\u{25D2}\u{1B}[39m" : "\u{25D2}") + "  Installing 1 target"
        #expect(shown.hasPrefix("\u{1B}[?25l" + bar + frame), "\(shown.debugDescription)")
        if colors {
            let end = "\u{1B}[32m\u{25C7}\u{1B}[39m  Install complete.\r\n\u{1B}[?25h"
            #expect(SkillWizardTests.withoutSpinnerFrames(shown) == "\u{1B}[?25l" + bar + end)
        }
    }
}
