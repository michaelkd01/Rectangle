import XCTest
@testable import Rectangle

final class SmallestFirstHalfCycleTests: XCTestCase {
    private static let preferenceKey = "cycleStartsAtSmallestSize"
    private let visibleFrame = CGRect(x: 10, y: 20, width: 1200, height: 900)
    private var savedDefaults: [(Default, CodableDefault)] = []
    private var savedPreference: Any?
    private var savedLoadedPreference: Bool?

    private var loadedPreference: BoolDefault? {
        Defaults.array.first { $0.key == Self.preferenceKey } as? BoolDefault
    }

    override func setUp() {
        super.setUp()
        savedPreference = UserDefaults.standard.object(forKey: Self.preferenceKey)
        savedLoadedPreference = loadedPreference?.enabled
        setSmallestFirst(false)

        let settings: [(Default, CodableDefault)] = [
            (Defaults.horizontalSplitRatio, CodableDefault(float: 50)),
            (Defaults.verticalSplitRatio, CodableDefault(float: 50)),
            (Defaults.subsequentExecutionMode, CodableDefault(int: SubsequentExecutionMode.resize.rawValue)),
            (Defaults.cycleSizesIsChanged, CodableDefault(bool: false)),
            (Defaults.selectedCycleSizes, CodableDefault(int: CycleSize.defaultSizes.toBits())),
            (Defaults.halvesPreserveOtherAxisSize, CodableDefault(bool: false)),
            (Defaults.cooperativeCornerResize, CodableDefault(bool: false)),
            (Defaults.combinedDisplayMode, CodableDefault(int: 2)),
            (Defaults.stageSize, CodableDefault(float: 0)),
            (Defaults.screenEdgeGapLeft, CodableDefault(float: 0)),
            (Defaults.screenEdgeGapRight, CodableDefault(float: 0)),
            (Defaults.screenEdgeGapTop, CodableDefault(float: 0)),
            (Defaults.screenEdgeGapBottom, CodableDefault(float: 0))
        ]
        savedDefaults = settings.map { ($0.0, $0.0.toCodable()) }
        settings.forEach { $0.0.load(from: $0.1) }
        ActiveSideSplitRatios.shared.reset(for: visibleFrame)
    }

    override func tearDown() {
        savedDefaults.forEach { $0.0.load(from: $0.1) }
        if let savedLoadedPreference {
            loadedPreference?.enabled = savedLoadedPreference
        }
        UserDefaults.standard.set(savedPreference, forKey: Self.preferenceKey)
        ActiveSideSplitRatios.shared.reset(for: visibleFrame)
        super.tearDown()
    }

    func testLeftHalfCyclesThreeSizesFromSmallest() throws {
        setSmallestFirst(true)
        selectSizes([.oneQuarter, .oneThird, .oneHalf])

        try assertHorizontalCycle(.leftHalf, widths: [300, 400, 600, 300, 400, 600, 300])
    }

    func testRightHalfCyclesThreeSizesFromSmallest() throws {
        setSmallestFirst(true)
        selectSizes([.oneQuarter, .oneThird, .oneHalf])

        try assertHorizontalCycle(.rightHalf, widths: [300, 400, 600, 300, 400, 600, 300])
    }

    func testLeftHalfCyclesFourSizesFromSmallest() throws {
        setSmallestFirst(true)
        selectSizes([.oneQuarter, .oneThird, .oneHalf, .twoThirds])

        try assertHorizontalCycle(.leftHalf, widths: [300, 400, 600, 800, 300])
    }

    func testRightHalfCyclesFourSizesFromSmallest() throws {
        setSmallestFirst(true)
        selectSizes([.oneQuarter, .oneThird, .oneHalf, .twoThirds])

        try assertHorizontalCycle(.rightHalf, widths: [300, 400, 600, 800, 300])
    }

    func testLeftHalfKeepsDefaultCycleWhenDisabled() throws {
        try assertHorizontalCycle(.leftHalf, widths: [600, 800, 400, 600])
    }

    func testLeftHalfKeepsSelectedCycleOrderWhenDisabled() throws {
        selectSizes([.oneQuarter, .oneThird, .oneHalf])

        try assertHorizontalCycle(.leftHalf, widths: [600, 300, 400, 600])
    }

    func testTopHalfKeepsItsCycleWhenEnabled() throws {
        selectSizes([.oneQuarter, .oneThird, .oneHalf])
        let disabled = try cycleRects(.topHalf, executions: 5)

        setSmallestFirst(true)
        let enabled = try cycleRects(.topHalf, executions: 5)

        XCTAssertEqual(disabled.map { $0.height }, [450, 225, 300, 450, 225])
        XCTAssertEqual(enabled, disabled)
    }

    private func setSmallestFirst(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: Self.preferenceKey)
        loadedPreference?.enabled = enabled
    }

    private func selectSizes(_ sizes: Set<CycleSize>) {
        Defaults.cycleSizesIsChanged.enabled = true
        Defaults.selectedCycleSizes.value = sizes
    }

    private func assertHorizontalCycle(_ action: WindowAction, widths: [CGFloat],
                                       file: StaticString = #filePath, line: UInt = #line) throws {
        let rects = try cycleRects(action, executions: widths.count)
        for (index, pair) in zip(rects, widths).enumerated() {
            let (rect, width) = pair
            let x = action == .rightHalf ? visibleFrame.maxX - width : visibleFrame.minX
            let expected = CGRect(x: x, y: visibleFrame.minY, width: width, height: visibleFrame.height)
            XCTAssertEqual(rect, expected, "Execution \(index + 1)", file: file, line: line)
        }
    }

    private func cycleRects(_ action: WindowAction, executions: Int) throws -> [CGRect] {
        let calculation = try XCTUnwrap(WindowCalculationFactory.calculationsByAction[action])
        let screen = TestScreen(frame: visibleFrame)
        let screens = UsableScreens(currentScreen: screen, numScreens: 1)
        var windowRect = visibleFrame
        var lastAction: RectangleAction?
        var rects: [CGRect] = []

        for count in 1...executions {
            let params = WindowCalculationParameters(window: Window(id: 1, rect: windowRect),
                                                     usableScreens: screens,
                                                     action: action,
                                                     lastAction: lastAction,
                                                     ignoreTodo: true)
            let result = try XCTUnwrap(calculation.calculate(params))
            windowRect = result.rect
            lastAction = RectangleAction(action: result.resultingAction, subAction: result.resultingSubAction,
                                         rect: result.rect.screenFlipped, count: count)
            rects.append(result.rect)
        }
        return rects
    }

    private final class TestScreen: NSScreen {
        private let testFrame: CGRect

        init(frame: CGRect) {
            testFrame = frame
            super.init()
        }

        override var frame: NSRect { testFrame }
        override var visibleFrame: NSRect { testFrame }
        override var safeAreaInsets: NSEdgeInsets { NSEdgeInsetsZero }
        override var hash: Int { ObjectIdentifier(self).hashValue }
        override func isEqual(_ object: Any?) -> Bool { (object as AnyObject?) === self }
    }
}
