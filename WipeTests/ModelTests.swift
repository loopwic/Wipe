import SwiftUI
import AppKit
import SceneKit
import Testing
@testable import Wipe

@MainActor
struct ModelTests {
    @Test func verticalPagingCyclesInBothDirections() {
        let next = PreviewPaging.Direction.next
        let previous = PreviewPaging.Direction.previous
        #expect(next.destination(from: .keyboard) == .screen)
        #expect(next.destination(from: .screen) == .both)
        #expect(next.destination(from: .both) == .keyboard)
        #expect(previous.destination(from: .keyboard) == .both)
        #expect(previous.destination(from: .both) == .screen)
        #expect(previous.destination(from: .screen) == .keyboard)
    }

    @Test func aSwipeCommitsOnceAndIgnoresMomentum() {
        var paging = PreviewPaging()
        #expect(paging.scroll(y: -8, phase: .began, at: 0) == nil)
        #expect(paging.scroll(y: -12, phase: .changed, at: 0.01) == nil)
        #expect(paging.scroll(y: -14, phase: .changed, at: 0.02) == .next)
        #expect(paging.scroll(y: -80, phase: .changed, at: 0.30) == nil)
        #expect(paging.scroll(y: 60, phase: .changed, at: 0.31) == nil)
        #expect(paging.scroll(y: 0, phase: .ended, at: 0.32) == nil)
        #expect(paging.scroll(y: -80, momentum: .began, at: 0.33) == nil)
        #expect(paging.scroll(y: -80, momentum: .changed, at: 0.34) == nil)
        #expect(paging.scroll(y: 36, phase: .began, at: 0.35) == .previous)
    }

    @Test func horizontalMotionAndInterruptedGesturesDoNotPage() {
        var paging = PreviewPaging()
        #expect(paging.scroll(x: 60, y: -10, phase: .began, at: 0) == nil)
        #expect(paging.scroll(x: -45, y: -50, phase: .changed, at: 0.01) == nil)
        #expect(paging.scroll(y: -20, phase: .began, at: 0.1) == nil)
        #expect(paging.scroll(y: -50, phase: .changed, at: 0.11, enabled: false) == nil)
        #expect(paging.scroll(y: -90, phase: .changed, at: 0.12) == nil)
        #expect(paging.scroll(y: -50, phase: .began, at: 0.2) == .next)
    }

    @Test func wheelBurstsWaitForIdleButAllowImmediateReversal() {
        var paging = PreviewPaging()
        #expect(paging.scroll(y: -1, precise: false, at: 0) == .next)
        for i in 1...8 {
            let time = Double(i) * 0.05
            #expect(paging.scroll(y: -3, precise: false, at: time) == nil)
        }
        #expect(paging.scroll(y: 1, precise: false, at: 0.41) == .previous)
        #expect(paging.scroll(y: 1, precise: false, at: 0.65) == .previous)
        #expect(paging.scroll(y: -36, at: 1) == .next)
        #expect(paging.scroll(y: 1, at: 1.01) == nil)
        #expect(paging.scroll(y: -36, at: 1.02) == nil)
        #expect(paging.scroll(y: 36, at: 1.03) == .previous)
    }

    @Test func keyboardHasSeparateInvertedTKeys() throws {
        let layout = KeyLayout.keys
        #expect(layout.count == 78)
        #expect(layout.count(where: { $0.legend == "touchID" }) == 1)
        let up = try #require(layout.first { $0.legend == "▲" })
        let down = try #require(layout.first { $0.legend == "▼" })
        #expect(up.frame.midX == down.frame.midX)
        #expect(up.frame.minY > down.frame.maxY)
        let well = Unibody.keyboard.offsetBy(dx: 0, dy: -Unibody.keyboardY)
        for (index, key) in layout.enumerated() {
            #expect(well.contains(key.frame))
            #expect(!layout.dropFirst(index + 1).contains { $0.frame.intersects(key.frame) })
        }
    }

    @Test func islandSitsInsideActiveDisplay() throws {
        let laptop = MacBook()
        let island = try #require(laptop.hinge.childNode(withName: "Dynamic Island", recursively: false))
        let screen = try #require(laptop.hinge.childNodes.first { $0.geometry is SCNPlane })
        let panel = try #require(screen.geometry as? SCNPlane)
        #expect(panel.width == 30.24)
        #expect(panel.height == 19.86)
        #expect(island.position.x == 0)
        #expect(island.position.z > screen.position.z)
        #expect(island.position.y + island.boundingBox.max.y < screen.position.y + panel.height / 2)
    }

    @Test func zoomStepsSnapAfterPinchingAndRespectLimits() {
        var zoom = PreviewZoom(scale: 1.31)
        zoom.step(.up)
        #expect(zoom.scale == 1.5)
        zoom.scale = 1.31
        zoom.step(.down)
        #expect(zoom.scale == 1.25)
        for _ in 0..<10 { zoom.step(.up) }
        #expect(zoom.scale == 2.5 && !zoom.canEnlarge && zoom.canShrink)
        for _ in 0..<10 { zoom.step(.down) }
        #expect(zoom.scale == 1 && zoom.canEnlarge && !zoom.canShrink)
    }

    @Test func holdingEscapeKeepsTheHintInPlace() {
        let sizes = [0.0, 0.25, 0.5, 1.0].map { value in
            NSHostingView(rootView: ExitHint(progress: value).fixedSize()).fittingSize
        }
        #expect(sizes.allSatisfy { $0 == sizes.first && $0.height > 0 })
    }

    @Test func nativeLayoutFitsLightAndDarkWindows() {
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let main = MainView(session: CleaningSession(), mode: .constant(.both),
                                duration: .constant(.fiveMinutes))
            let host = NSHostingView(rootView: main)
            host.appearance = NSAppearance(named: appearance)
            for size in [NSSize(width: 500, height: 448), NSSize(width: 760, height: 680)] {
                host.frame = NSRect(origin: .zero, size: size)
                host.layoutSubtreeIfNeeded()
                #expect(host.fittingSize.width <= size.width)
                #expect(host.fittingSize.height <= size.height)
            }
        }
    }

    private func find<T: NSView>(_ type: T.Type, in node: NSView) -> T? {
        if let result = node as? T { return result }
        for child in node.subviews {
            if let result = find(type, in: child) { return result }
        }
        return nil
    }

    @Test func slimCarouselTracksTheModelAndLeavesTheControlsCentered() throws {
        let main = MainView(session: CleaningSession(), mode: .constant(.both),
                            duration: .constant(.fiveMinutes))
        let host = NSHostingView(rootView: main)
        host.sizingOptions = []
        host.frame = NSRect(x: 0, y: 0, width: 552, height: 424)
        host.layoutSubtreeIfNeeded()
        let preview = try #require(find(StudioContainer.self, in: host))
        for (width, height) in [(552, 424), (760, 448), (480, 320), (580, 548),
                                (500, 680), (864, 320), (864, 680)] {
            host.frame = NSRect(x: 0, y: 0, width: width, height: height)
            host.layoutSubtreeIfNeeded()
            let target = try #require(find(RailScrollTarget.Surface.self, in: host))
            let timer = try #require(find(NSPopUpButton.self, in: host))
            #expect(find(StudioContainer.self, in: host) === preview)
            let stage = preview.convert(preview.bounds, to: host)
            let rail = target.convert(target.bounds, to: host)
            // NSPopUpButton includes a leading alignment inset outside the capsule.
            let field = timer.convert(timer.alignmentRect(forFrame: timer.bounds), to: host)
            #expect(rail.size == CGSize(width: 32, height: 78))
            #expect(CleaningLayout.trackWidth == 24)
            // The visible glass should clear the widest resting pose by 18 pt
            // even when the height, rather than the width, limits the model.
            let modelRight = stage.midX + min(stage.width * 0.37, stage.height * 0.52)
            let gap = rail.midX - CleaningLayout.trackWidth / 2 - modelRight
            #expect(abs(gap - 18) <= 1)
            #expect(abs(rail.midY - stage.midY) < stage.height * 0.12)
            #expect(stage.contains(rail))
            #expect(preview.toolTip == nil && timer.toolTip == nil && target.toolTip == nil)
            #expect(abs(stage.midX - host.bounds.midX) <= 0.5)
            #expect(!rail.intersects(field) && host.bounds.contains(rail))
            #expect(!stage.intersects(field) && host.bounds.contains(field))
            // Center the 104 pt timer, 10 pt gap and 148 pt primary button as one row.
            let offset = host.bounds.midX - field.maxX
            #expect(abs(offset - 27) <= 0.5)
            #expect(field.size == CGSize(width: 104, height: 36))
        }
    }

    @Test func menuOffersAllDurationsAndKeepsTheSelectedValue() throws {
        var selection = CleaningDuration.oneMinute
        let value = Binding(get: { selection }, set: { selection = $0 })
        let main = MainView(session: CleaningSession(), mode: .constant(.keyboard), duration: value)
        let host = NSHostingView(rootView: main)
        host.frame = NSRect(x: 0, y: 0, width: 480, height: 320)
        host.layoutSubtreeIfNeeded()
        let menu = try #require(find(NSPopUpButton.self, in: host))
        let choices = menu.itemArray.dropFirst()
        #expect(choices.map(\.title) == CleaningDuration.allCases.map(\.label))
        #expect(choices.filter { $0.state == .on }.map(\.tag) == [60])
        for duration in CleaningDuration.allCases {
            menu.selectItem(withTag: duration.rawValue)
            menu.sendAction(menu.action, to: menu.target)
            #expect(selection == duration)
        }
    }
}
