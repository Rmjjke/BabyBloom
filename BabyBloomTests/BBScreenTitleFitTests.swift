import XCTest
import SwiftUI
import UIKit
@testable import BabyBloom

/// A screen's title stays in the bar while its one line fits the bar's room,
/// and otherwise opens the content as `BBScreenHeading`, which steps down a
/// style while its widest word misses the heading's width.
///
/// Every shipped language and both pseudo-languages run; the first-miss
/// pins are en, ru and es, read off the bar itself.
///
/// The fit measures the bar's font as CoreText sets it; the bar draws a title
/// a little narrower, so a few cells below leave the bar one size before the
/// bar itself would cut them (marked "early"), never after.
@MainActor
final class BBScreenTitleFitTests: XCTestCase {

    /// iPhone SE and Display Zoom, iPhone 17, 17 Pro, 17 Pro Max.
    private let widths: [CGFloat] = [320, 375, 402, 440]
    private let sizes: [DynamicTypeSize] = [.large, .xLarge, .xxLarge, .xxxLarge,
                                            .accessibility1, .accessibility2]
    /// The languages whose bar misses were read off the simulator and pinned.
    private let pinned: [FitLanguage] = [.real(.en), .real(.ru), .real(.es)]
    private let keys = ["tab.feeding", "tab.sleep", "tab.growth", "nav.diapers", "nav.events",
                        "nav.recent_activity", "medication.title", "settings.export", "report.title",
                        "tab.more", "nav.profile"]

    /// The first size at which a title misses the bar on 320, 375, 402 and
    /// 440 pt; nil where it fits up to the AX2 cap. Every other title fits
    /// everywhere.
    private let firstMiss: [String: [FitLanguage: [DynamicTypeSize?]]] = [
        "report.title": [
            .real(.en): [.large, .xxxLarge, .accessibility1, .accessibility2],
            .real(.ru): [.accessibility1, nil, nil, nil],
            .real(.es): [.accessibility1, nil, nil, nil],
        ],
        "nav.recent_activity": [
            .real(.en): [.accessibility1, nil, nil, nil],
            // Early on 320, 402 and 440: the bar cuts at xL, AX2 and never.
            .real(.ru): [.large, .accessibility1, .accessibility1, .accessibility2],
            // Early on 440: the bar never cuts.
            .real(.es): [.xLarge, .accessibility1, .accessibility2, .accessibility2],
        ],
        "settings.export": [
            // Early on 320 and 375: the bar cuts at xxL and AX2.
            .real(.ru): [.xLarge, .accessibility1, .accessibility2, nil],
            .real(.es): [.accessibility1, nil, nil, nil],
        ],
        "medication.title": [
            .real(.es): [.accessibility1, nil, nil, nil],
        ],
    ]

    /// Places a language's title is known not to fit, keyed
    /// "<string key> on <width> at <size>", the width in whole points and the
    /// size as `DynamicTypeSize` prints it ("tab.growth on 320 at large"); a
    /// heading whose widest unit breaks is keyed "<string key> unit on …".
    private static let knownMisses: [KnownMiss] = [
        KnownMiss(.pseudo(.enXA), "nav.recent_activity on 375 at large", width: 375.4, room: 343.0),
        KnownMiss(.pseudo(.enXA), "nav.recent_activity on 402 at large", width: 375.4, room: 370.0),
        KnownMiss(.pseudo(.enXA), "report.title on 375 at large", width: 474.3, room: 343.0),
        KnownMiss(.pseudo(.enXA), "report.title on 402 at large", width: 474.3, room: 370.0),
        KnownMiss(.pseudo(.enXA), "report.title on 440 at large", width: 474.3, room: 400.0),
        KnownMiss(.pseudo(.enXA), "medication.title unit on 320 at accessibility2", width: 311.2, room: 280.0),
        KnownMiss(.pseudo(.jaXB), "medication.title on 375 at large", width: 418.7, room: 343.0),
        KnownMiss(.pseudo(.jaXB), "medication.title on 402 at large", width: 418.7, room: 370.0),
        KnownMiss(.pseudo(.jaXB), "medication.title on 440 at large", width: 418.7, room: 400.0),
        KnownMiss(.pseudo(.jaXB), "nav.recent_activity on 375 at large", width: 515.4, room: 343.0),
        KnownMiss(.pseudo(.jaXB), "nav.recent_activity on 402 at large", width: 515.4, room: 370.0),
        KnownMiss(.pseudo(.jaXB), "nav.recent_activity on 440 at large", width: 515.4, room: 400.0),
        KnownMiss(.pseudo(.jaXB), "report.title on 375 at large", width: 644.2, room: 343.0),
        KnownMiss(.pseudo(.jaXB), "report.title on 402 at large", width: 644.2, room: 370.0),
        KnownMiss(.pseudo(.jaXB), "report.title on 440 at large", width: 644.2, room: 400.0),
        KnownMiss(.pseudo(.jaXB), "settings.export on 375 at large", width: 386.5, room: 343.0),
        KnownMiss(.pseudo(.jaXB), "settings.export on 402 at large", width: 386.5, room: 370.0),
    ]

    // MARK: - The bar

    func testTheBarInsetsItsTitle16PointsASideBelow414And20From() {
        XCTAssertEqual(BBScreenTitleFit.barRoom(width: 320), 288)
        XCTAssertEqual(BBScreenTitleFit.barRoom(width: 375), 343)
        XCTAssertEqual(BBScreenTitleFit.barRoom(width: 402), 370)
        XCTAssertEqual(BBScreenTitleFit.barRoom(width: 413), 381)
        XCTAssertEqual(BBScreenTitleFit.barRoom(width: 414), 374)
        XCTAssertEqual(BBScreenTitleFit.barRoom(width: 440), 400)
    }

    func testTheBarsFontIsLargeTitleBoldCappedAtAX2() {
        let points: [(DynamicTypeSize, CGFloat)] = [
            (.large, 34), (.xLarge, 36), (.xxLarge, 38), (.xxxLarge, 40),
            (.accessibility1, 44), (.accessibility2, 48), (.accessibility3, 48), (.accessibility5, 48),
        ]
        for (size, expected) in points {
            let font = BBScreenTitleFit.font(.largeTitle, size: size, boldText: false)
            XCTAssertEqual(font.pointSize, expected, "\(size)")
            XCTAssertTrue(font.fontDescriptor.symbolicTraits.contains(.traitBold), "\(size)")
        }
    }

    func testNoWidthYetKeepsTheTitleInTheBar() {
        XCTAssertTrue(BBScreenTitleFit.fitsBar("For the pediatrician", width: 0,
                                               size: .accessibility2, boldText: true))
    }

    func testEachTitleLeavesTheBarAtTheSizeTheBarWouldCutItOrOneBefore() throws {
        var report: [String] = []
        // Only the pinned languages: elsewhere leaving the bar is no fit
        // failure, the heading takes the title and its own test holds it.
        for language in pinned {
            try inLanguage(language) {
                for key in keys {
                    let title = key.l
                    let expected = firstMiss[key]?[language] ?? [nil, nil, nil, nil]
                    for (width, miss) in zip(widths, expected) {
                        let found = sizes.first {
                            !BBScreenTitleFit.fitsBar(title, width: width, size: $0, boldText: false)
                        }
                        if found != miss {
                            report.append("\(language) «\(title)» on \(width): first miss \(name(found)), expected \(name(miss))")
                        }
                    }
                }
            }
        }
        XCTAssertTrue(report.isEmpty, report.joined(separator: "\n"))
    }

    /// At the default size the phones from 375 pt keep every title where it was.
    func testAtLargeEveryTitleStaysInTheBarFrom375() throws {
        for language in FitLanguage.all {
            try inLanguage(language) {
                for key in keys {
                    for width: CGFloat in [375, 402, 440] {
                        let fits = BBScreenTitleFit.fitsBar(key.l, width: width, size: .large, boldText: false)
                        let line = BBScreenTitleFit.width(
                            of: key.l, in: BBScreenTitleFit.font(.largeTitle, size: .large, boldText: false))
                        let room = BBScreenTitleFit.barRoom(width: width)
                        let missKey = "\(key) on \(Int(width)) at large"
                        if KnownMiss.listed(Self.knownMisses, language, missKey) {
                            XCTAssertFalse(fits, "\(language) \(missKey) fits now: remove its known-miss row")
                        } else {
                            XCTAssertTrue(fits, "\(language) \(missKey): line \(points(line)) in \(points(room))")
                        }
                    }
                }
            }
        }
    }

    func testALargerSizeOrBoldTextNeverBringsATitleBackIntoTheBar() throws {
        let all = DynamicTypeSize.allCases.filter { $0 <= .accessibility2 }
        for language in FitLanguage.all {
            try inLanguage(language) {
                for key in keys {
                    for width in widths {
                        var missed = false
                        for size in all {
                            let fits = BBScreenTitleFit.fitsBar(key.l, width: width, size: size, boldText: false)
                            let fitsBold = BBScreenTitleFit.fitsBar(key.l, width: width, size: size, boldText: true)
                            let name = "\(language) «\(key.l)» on \(width) at \(size)"
                            XCTAssertFalse(missed && fits, "\(name): back in the bar")
                            XCTAssertFalse(!fits && fitsBold, "\(name): in the bar only with Bold Text")
                            missed = missed || !fits
                        }
                    }
                }
            }
        }
    }

    // MARK: - The heading's step

    /// The heading runs between the content's 16-pt margins on every screen.
    func testOnlyMedicamentosOn320StepsDown() throws {
        var report: [String] = []
        for language in pinned {
            try inLanguage(language) {
                for key in keys {
                    for width in widths {
                        for size in sizes where !BBScreenTitleFit.fitsBar(key.l, width: width, size: size, boldText: false) {
                            let style = BBScreenTitleFit.headingStyle(key.l, width: width - 32, size: size, boldText: false)
                            let stepped = language == .real(.es) && key == "medication.title" && width == 320
                                && size >= .accessibility1
                            if (style != .largeTitle) != stepped {
                                report.append("\(language) «\(key.l)» on \(width) at \(size): \(style)")
                            }
                        }
                    }
                }
            }
        }
        XCTAssertTrue(report.isEmpty, report.joined(separator: "\n"))
    }

    /// Wherever a title leaves the bar, the style the heading picks keeps its
    /// widest unit whole; title3 is the last step, so a unit wider than that
    /// breaks mid-word.
    func testEveryHeadingKeepsItsWidestUnitWhole() throws {
        for language in FitLanguage.all {
            try inLanguage(language) {
                for key in keys {
                    for width in widths {
                        let room = width - 32 - BBScreenTitleFit.spare
                        for size in sizes where !BBScreenTitleFit.fitsBar(key.l, width: width, size: size, boldText: false) {
                            let style = BBScreenTitleFit.headingStyle(key.l, width: width - 32, size: size, boldText: false)
                            let widest = FitMeasure.widestUnit(
                                key.l, uiFont: BBScreenTitleFit.font(style, size: size, boldText: false))
                            let missKey = "\(key) unit on \(Int(width)) at \(size)"
                            if KnownMiss.listed(Self.knownMisses, language, missKey) {
                                XCTAssertGreaterThan(widest, room,
                                                     "\(language) \(missKey) fits now: remove its known-miss row")
                            } else {
                                XCTAssertLessThanOrEqual(widest, room,
                                    "\(language) \(missKey): widest unit \(points(widest)) in \(points(room)) at \(style)")
                            }
                        }
                    }
                }
            }
        }
    }

    func testMedicamentosOn320StepsToTitle1AtAX1AndTitle2AtAX2() {
        let cases: [(DynamicTypeSize, BBScreenTitleFit.Style)] = [
            (.xxxLarge, .largeTitle), (.accessibility1, .title1), (.accessibility2, .title2),
        ]
        for (size, expected) in cases {
            XCTAssertEqual(BBScreenTitleFit.headingStyle("Medicamentos", width: 288, size: size, boldText: false),
                           expected, "\(size)")
        }
    }

    /// The heading chooses by layout what `headingStyle` chooses by arithmetic,
    /// so the two must measure a word alike.
    func testTheMeasuredFaceIsTheOneSwiftUISets() {
        var report: [String] = []
        for style in BBScreenTitleFit.Style.allCases {
            for size in sizes {
                for bold in [false, true] {
                    for word in ["pediatrician", "Medicamentos", "Недавние"] {
                        let measured = BBScreenTitleFit.width(
                            of: word, in: BBScreenTitleFit.font(style, size: size, boldText: bold))
                        let laidOut = idealWidth(Text(word).font(style.font)
                            .environment(\.dynamicTypeSize, size)
                            .environment(\.legibilityWeight, bold ? .bold : .regular))
                        if abs(laidOut - measured) > 1 {
                            report.append("«\(word)» \(style) \(size) bold=\(bold): laid out \(laidOut), measured \(measured)")
                        }
                    }
                }
            }
        }
        XCTAssertTrue(report.isEmpty, report.joined(separator: "\n"))
    }

    func testTheHeadingSetsTheStyleTheArithmeticChooses() {
        let cases: [(String, DynamicTypeSize)] = [
            ("Medicamentos", .xxxLarge), ("Medicamentos", .accessibility1), ("Medicamentos", .accessibility2),
            ("For the pediatrician", .large), ("For the pediatrician", .accessibility2),
        ]
        for (title, size) in cases {
            let chosen = BBScreenTitleFit.headingStyle(title, width: 288, size: size, boldText: false)
            let heading = height(BBScreenHeading(title: title, topPadding: 0)
                .environment(\.bbScreenTitleInBar, false), size: size, width: 288)
            let plain = BBScreenTitleFit.Style.allCases.map {
                height(Text(title).font($0.font), size: size, width: 288)
            }
            let name = "«\(title)» at \(size), \(chosen)"
            XCTAssertEqual(Set(plain.map { Int(($0 * 2).rounded()) }).count, plain.count, "\(name): the styles tell apart")
            XCTAssertEqual(heading, plain[BBScreenTitleFit.Style.allCases.firstIndex(of: chosen)!],
                           accuracy: 0.5, name)
        }
    }

    /// Past `.title3` the heading steps the text size down while its widest
    /// unit misses: sv «Sömnpåminnelser», de «Schlaferinnerungen», nb
    /// «Søvnpåminnelser» and da «Søvnpåmindelser» miss `.title3` on a 320-pt
    /// screen at AX2. Every language's Sleep Reminders heading is set at the
    /// first size whose widest unit fits, so no word breaks; a heading that
    /// fits `.title3` keeps the reader's size.
    func testTheRemindersHeadingStepsPastTitle3ToKeepItsWordsWhole() throws {
        let caps: [DynamicTypeSize] = [.accessibility1, .xxxLarge, .xxLarge, .xLarge, .large]
        var stepped: Set<String> = []
        for language in FitLanguage.all {
            try inLanguage(language) {
                let title = "sleepreminders.title".l
                for width in widths {
                    let room = width - 32 - BBScreenTitleFit.spare
                    for size in sizes {
                        for bold in [false, true] {
                            let name = "\(language) on \(Int(width)) at \(size)\(bold ? " bold" : "")"
                            guard BBScreenTitleFit.headingStyle(title, width: width - 32, size: size,
                                                                boldText: bold) == .title3 else { continue }
                            let tries = [size] + caps.map { min(size, $0) }
                            let widest = tries.map {
                                FitMeasure.widestUnit(title, uiFont: BBScreenTitleFit.font(.title3, size: $0,
                                                                                            boldText: bold))
                            }
                            let index = widest.firstIndex { $0 <= room }
                            XCTAssertNotNil(index, "\(name): widest unit \(points(widest.last!)) in \(points(room))")
                            let setAt = tries[index ?? tries.count - 1]
                            // Where title3 fits at the reader's size the layout
                            // may land a face above it, as SwiftUI measures a
                            // word up to a point wider or narrower than CoreText:
                            // the other tests hold those.
                            guard setAt != size else { continue }
                            stepped.insert("\(language) \(Int(width)) \(size)\(bold ? " bold" : "")")
                            let heading = height(BBScreenHeading(title: title, topPadding: 0)
                                .environment(\.bbScreenTitleInBar, false)
                                .environment(\.legibilityWeight, bold ? .bold : .regular), size: size, width: width - 32)
                            let plain = height(Text(title).font(BBScreenTitleFit.Style.title3.font)
                                .environment(\.legibilityWeight, bold ? .bold : .regular), size: setAt, width: width - 32)
                            XCTAssertEqual(heading, plain, accuracy: 0.5, "\(name): not set at \(setAt)")
                        }
                    }
                }
            }
        }
        // The cases behind the step: they do step.
        for name in ["sv 320 accessibility2", "de 320 accessibility2", "nb 320 accessibility2",
                     "da 320 accessibility2"] {
            XCTAssertTrue(stepped.contains(name), "\(name) does not step: \(stepped.sorted())")
        }
    }

    // MARK: - Where the bar holds the title

    func testAHeadingTheBarHoldsTakesNoRoomAndNoSpacing() {
        let stack = VStack(spacing: 24) {
            BBScreenHeading(title: "Feeding")
            Color.clear.frame(height: 10)
        }
        XCTAssertEqual(height(stack, size: .large, width: 320), 10, accuracy: 0.01)
        XCTAssertGreaterThan(height(stack.environment(\.bbScreenTitleInBar, false), size: .large, width: 320),
                             10 + 24 + 34)
    }

    /// In a List the heading is the first section: no row at all where the
    /// bar holds the title, so the rows start where they did; where it does
    /// not, above them, lg above the next section's cell, its glyphs starting
    /// at the sections' leading edge, left of the row's text, which the cell
    /// insets. A row is one combined element whose frame is the cell's, so
    /// where the glyphs start is read from the rendered pixels.
    func testAListHeadingTheBarHoldsIsNoRow() throws {
        let accessibility = HostedAccessibility()
        defer { accessibility.close() }
        let plain = try look(List { Section { Text("Row") } }, accessibility)
        let held = try look(List {
            BBScreenListHeading(title: "Feeding")
            Section { Text("Row") }
        }, accessibility)
        let open = try look(List {
            BBScreenListHeading(title: "Feeding")
            Section { Text("Row") }
        }
        .environment(\.bbScreenTitleInBar, false), accessibility)
        let row = try XCTUnwrap(plain.cells["Row"], "\(plain.cells)")
        XCTAssertNil(held.cells["Feeding"], "\(held.cells)")
        XCTAssertEqual(try XCTUnwrap(held.cells["Row"], "\(held.cells)").minY, row.minY, accuracy: 0.5)
        let heading = try XCTUnwrap(open.cells["Feeding"], "\(open.cells)")
        let rowCell = try XCTUnwrap(open.cells["Row"], "\(open.cells)")
        XCTAssertEqual(rowCell.minY - heading.maxY, BBTheme.Spacing.lg, accuracy: 2, "\(open.cells)")
        // The heading used to be a row of its own section; its glyphs and the
        // rows below stand where that row put them. A header's element frame
        // takes in its padding, so the glyphs are read from the pixels.
        let asRow = try look(List {
            Section {
                BBScreenHeading(title: "Feeding", topPadding: 0)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            .listSectionSpacing(BBTheme.Spacing.lg)
            Section { Text("Row") }
        }
        .environment(\.bbScreenTitleInBar, false), accessibility)
        let rowHeading = try XCTUnwrap(asRow.cells["Feeding"], "\(asRow.cells)")
        let headingTop = try XCTUnwrap(firstInkY(open.image, in: heading), "no heading glyphs in \(heading)")
        let rowHeadingTop = try XCTUnwrap(firstInkY(asRow.image, in: rowHeading), "no glyphs in \(rowHeading)")
        // The row's 44-pt minimum height set its glyphs 5 pt lower at Large
        // and kept the next card about 30 pt away; the header keeps lg.
        XCTAssertEqual(headingTop, rowHeadingTop, accuracy: 6, "the heading stands where its row did")
        let headingInk = try XCTUnwrap(firstInkX(open.image, in: heading), "no heading glyphs in \(heading)")
        let rowInk = try XCTUnwrap(firstInkX(open.image, in: rowCell), "no row glyphs in \(rowCell)")
        XCTAssertEqual(headingInk, rowCell.minX, accuracy: 4, "the heading starts at the section edge")
        XCTAssertGreaterThan(rowInk - headingInk, 8, "the cell insets its text, the heading does not")
    }

    /// A heading on two lines draws its first glyph whole: a List cell's
    /// rounded corners cut about 4 pt off its top leading corner (fr
    /// «Indications masquées» on 320 pt). Capitals of one height with square
    /// corners, so the pixel just inside the first one's top leading corner
    /// is ink unless it is cut, and no taller glyph sets the top.
    func testATwoLineListHeadingDrawsItsFirstGlyphWhole() throws {
        let accessibility = HostedAccessibility()
        defer { accessibility.close() }
        let title = "HHHHHH HHHHHH"
        let open = try look(List {
            BBScreenListHeading(title: title)
            Section { Text("Row") }
        }
        .environment(\.bbScreenTitleInBar, false), accessibility)
        let heading = try XCTUnwrap(open.cells[title], "\(open.cells)")
        XCTAssertGreaterThan(heading.height, 60, "not two lines: \(heading)")
        let left = try XCTUnwrap(firstInkX(open.image, in: heading), "no heading glyphs in \(heading)")
        let top = try XCTUnwrap(firstInkY(open.image, in: heading), "no heading glyphs in \(heading)")
        XCTAssertTrue(isInk(open.image, x: Int(left) + 1, y: Int(top) + 1),
                      "the first glyph's top leading corner is cut at (\(left), \(top))")
    }

    /// Hosts `list` on a 320 × 600 light screen: its elements' frames by
    /// label and its pixels, one a point.
    private func look<V: View>(_ list: V, _ accessibility: HostedAccessibility) throws
        -> (cells: [String: CGRect], image: UIImage) {
        let root = try accessibility.host(list.environment(\.colorScheme, .light),
                                          size: CGSize(width: 320, height: 600))
        defer { accessibility.close() }
        let cells = Dictionary(accessibility.elements(root, automation: true).map { ($0.label, $0.frame) },
                               uniquingKeysWith: { $0.width >= $1.width ? $0 : $1 })
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard  // 8 bits a channel, as firstInkX reads them
        let image = UIGraphicsImageRenderer(bounds: root.bounds, format: format).image { _ in
            root.drawHierarchy(in: root.bounds, afterScreenUpdates: true)
        }
        return (cells, image)
    }

    /// A List's heading scrolled under the bar hands the title to the bar,
    /// and takes it back on the way up.
    func testAListHeadingScrolledAwayShowsTheBarsTitle() throws {
        let title = "For the pediatrician"
        try assertScrolledAwayHandsOver(title, List {
            BBScreenListHeading(title: title)
            Section { ForEach(0..<30) { Text("Row \($0)") } }
        })
    }

    /// The same in a stack, the other screens' shape.
    func testAStackHeadingScrolledAwayShowsTheBarsTitle() throws {
        let title = "For the pediatrician"
        try assertScrolledAwayHandsOver(title, ScrollView {
            VStack(spacing: 0) {
                BBScreenHeading(title: title)
                ForEach(0..<30) { Text("Row \($0)").frame(height: 50) }
            }
        })
    }

    /// `title` misses the bar's line on 320 pt at Large, so the content's
    /// heading holds it: the bar's own title is hidden at the top, shown once
    /// the heading has gone under the bar (a jump of 300 pt, which also takes
    /// the List's row out), hidden again back at the top.
    private func assertScrolledAwayHandsOver(_ title: String, _ content: some View,
                                             file: StaticString = #filePath, line: UInt = #line) throws {
        let accessibility = HostedAccessibility()
        defer { accessibility.close() }
        let root = try accessibility.host(NavigationStack { content.bbScreenTitle(title) },
                                          size: CGSize(width: 320, height: 600))
        // The bar's own title is one 17-pt line; the heading is larger.
        func barTitle() -> HostedAccessibility.Element? {
            accessibility.elements(root, automation: true).first { $0.label == title && $0.frame.height < 30 }
        }
        XCTAssertNil(barTitle(), "\(accessibility.elements(root, automation: true))", file: file, line: line)
        let scroll = try XCTUnwrap(scrollView(in: root), file: file, line: line)
        let top = scroll.contentOffset
        scroll.setContentOffset(CGPoint(x: top.x, y: top.y + 300), animated: false)
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        XCTAssertNotNil(barTitle(), "\(accessibility.elements(root, automation: true))", file: file, line: line)
        scroll.setContentOffset(top, animated: false)
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        XCTAssertNil(barTitle(), "\(accessibility.elements(root, automation: true))", file: file, line: line)
    }

    private func scrollView(in view: UIView) -> UIScrollView? {
        if let scroll = view as? UIScrollView { return scroll }
        return view.subviews.lazy.compactMap { self.scrollView(in: $0) }.first
    }

    /// The leftmost column inside `rect` with a dark pixel: where the text's
    /// first glyph starts on a light ground.
    private func firstInkX(_ image: UIImage, in rect: CGRect) -> CGFloat? {
        guard let cg = image.cgImage, cg.bitsPerComponent == 8,
              let data = cg.dataProvider?.data,
              let bytes = CFDataGetBytePtr(data) else { return nil }
        let perPixel = cg.bitsPerPixel / 8
        let box = rect.integral.intersection(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        for x in Int(box.minX)..<Int(box.maxX) {
            for y in Int(box.minY)..<Int(box.maxY) {
                let pixel = bytes + y * cg.bytesPerRow + x * perPixel
                if (Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2])) / 3 < 100 { return CGFloat(x) }
            }
        }
        return nil
    }

    /// The topmost row inside `rect` with a dark pixel: the first line's
    /// highest glyph top.
    private func firstInkY(_ image: UIImage, in rect: CGRect) -> CGFloat? {
        let box = rect.integral
        for y in Int(box.minY)..<Int(box.maxY) {
            for x in Int(box.minX)..<Int(box.maxX) where isInk(image, x: x, y: y) {
                return CGFloat(y)
            }
        }
        return nil
    }

    /// A dark pixel on a light ground, as `firstInkX` reads one.
    private func isInk(_ image: UIImage, x: Int, y: Int) -> Bool {
        guard let cg = image.cgImage, cg.bitsPerComponent == 8,
              x >= 0, y >= 0, x < cg.width, y < cg.height,
              let data = cg.dataProvider?.data,
              let bytes = CFDataGetBytePtr(data) else { return false }
        let pixel = bytes + y * cg.bytesPerRow + x * (cg.bitsPerPixel / 8)
        return (Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2])) / 3 < 100
    }

    // MARK: - Helpers

    private func name(_ size: DynamicTypeSize?) -> String {
        size.map { "\($0)" } ?? "none"
    }

    private func inLanguage(_ language: FitLanguage, _ body: () throws -> Void) throws {
        defer { FitLanguage.restore() }
        language.apply()
        try body()
    }

    private func points(_ value: CGFloat) -> String {
        String(format: "%.1f", value)
    }

    private func idealWidth<V: View>(_ view: V) -> CGFloat {
        UIHostingController(rootView: view.fixedSize())
            .sizeThatFits(in: CGSize(width: 4000, height: 4000)).width
    }

    private func height<V: View>(_ view: V, size: DynamicTypeSize, width: CGFloat) -> CGFloat {
        UIHostingController(rootView: view
            .environment(\.dynamicTypeSize, size)
            .frame(width: width)
            .fixedSize(horizontal: false, vertical: true))
            .sizeThatFits(in: CGSize(width: width, height: 4000)).height
    }
}
