import AlmondbreadCore
import Foundation
import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Launch check for builds (`make selftest`): with `--selftest` or `ALMONDBREAD_SELFTEST=1`
/// the app renders its first view through the real view and the Rust renderer, and once the
/// refined frame is presented and the GPU finished it, checks it against a fresh render of
/// the same view, writes an offscreen PNG of the view (`--selftest-png=path`, to look at),
/// prints "renderer OK ..." and quits. Exit status 1 if the renderer could not be created or
/// a check failed, 2 if no frame completed within 30 s.
public enum SelfTest {
    public static let enabled = CommandLine.arguments.contains("--selftest")
        || ProcessInfo.processInfo.environment["ALMONDBREAD_SELFTEST"] == "1"

    /// `--selftest-png=path`. One argument: AppKit would take a separate path argument for
    /// a file to open, and SwiftUI then opens no window.
    /// On iOS a relative path goes to the app's Documents directory (the simulator's data
    /// container: `xcrun simctl get_app_container <device> ch.ractive.almondbread data`).
    static var pngPath: String? {
        let prefix = "--selftest-png="
        guard let p = CommandLine.arguments.first(where: { $0.hasPrefix(prefix) }).map({ String($0.dropFirst(prefix.count)) })
        else { return nil }
        #if os(iOS)
        if !p.hasPrefix("/"), let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            return docs.appendingPathComponent(p).path
        }
        #endif
        return p
    }

    @MainActor
    static func start() {
        guard enabled else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
            finish(ok: false, "renderer FAILED: no completed frame within 30 s", status: 2)
        }
    }

    @MainActor
    static func report(explorer: Explorer, stats: ExplorerStats, viewWidth: Double) {
        let failed = explorer.finishFrames()
        var lines = [String(format: "renderer %@ (Rust) %dx%d drawable, iterate GPU %.1f ms in %d chunks, %d failed frames",
                            failed == 0 ? "OK" : "FAILED", stats.renderWidth, stats.renderHeight,
                            stats.gpuTime * 1000, stats.chunks, failed)]
        var ok = failed == 0
        if let m = explorer.displayedFrameMismatch() {
            ok = ok && m.percent <= 0.05
            lines.append(String(format: "selftest: shown %dx%d frame vs fresh render: %d pixels (%.3f%%) differ in class",
                                m.width, m.height, m.pixels, m.percent))
        }
        // The places thumbnails ship as package resources in both the swift-run and the
        // Xcode-built app (kb: synthesis/places); every formula's places (F3, F5).
        let catalogue = ExplorerModel.allPlaces
        let missing = catalogue.filter {
            PlaceThumbnails.url(id: $0.id) == nil || PlaceThumbnails.url(id: $0.id, retina: false) == nil
        }
        ok = ok && !catalogue.isEmpty && missing.isEmpty
        lines.append("selftest: places \(catalogue.count), thumbnails missing: "
                     + (missing.isEmpty ? "none" : missing.map(\.id).joined(separator: ", ")))
        if let path = pngPath {
            do {
                let w = UInt32(max(16, viewWidth.rounded()))
                let h = UInt32(max(16, (Double(w) * Double(stats.renderHeight) / Double(max(1, stats.renderWidth))).rounded()))
                let r = try explorer.renderPng(path: path, width: w, height: h)
                lines.append(String(format: "selftest: offscreen %dx%d PNG %@ (iterate GPU %.1f ms)", r.width, r.height,
                                    path, r.iterateGpuSeconds * 1000))
            } catch {
                ok = false
                lines.append("selftest: offscreen PNG FAILED: \(error)")
            }
        }
        // What the device's memory budget sees (kb: platform/ios-device "Memory").
        lines.append("selftest: " + ProcessMemory.describe(explorer))
        if !ok { lines[0] = lines[0].replacingOccurrences(of: "renderer OK", with: "renderer FAILED") }
        finish(ok: ok, lines.joined(separator: "\n"))
    }

    @MainActor
    static func finish(ok: Bool, _ message: String, status: Int32 = 1) {
        print(message)
        fflush(stdout)
        exit(ok ? 0 : status)
    }
}

/// `--ui-demo[=name]`: a background window (TestLaunch: never key, never in front) showing the
/// control center and the overlays at a fixed view, for screenshots of the window by its
/// number (`screencapture -l <n>` captures it behind other windows). Prints
/// "ui-demo: window <n>" once the view settled, then quits after 20 s. Scenes: `orbit`
/// (default: orbit and 3 map levels in the seahorse valley, internal-angle interior),
/// `orbit-neck` / `orbit-slow` (the orbit's dot cloud for slow escapes by the -3/4 neck),
/// `interior` (the period-3 bulb, bubbles), `deep` (the needle-1e94 minibrot, 4 map levels),
/// `deep-map-large` / `map-large` (deep or the default scene, then the map's enlarge button
/// pressed through the hit test; captured 10 s / 1.5 s later),
/// `developer` (the default scene with the HUD's developer details), `sidebar` / `sidebar-2`
/// (the default scene with View and Look, or Lighting, Overlays and Quality open),
/// `progress` / `progress-late` (render progress mid-render at a 2M limit), `journey-stop`
/// (journey #4711 in the "stop at each find" mode, captured at its first stop), `seek` (seek
/// minibrot in the seahorse valley, captured on arrival), `place-<id>` (a catalogue place in its
/// look, e.g. `place-spiral-galaxy`), `tours` (one tour done), `cruise-reverse`
/// (the cockpit in reverse cruise from 1e-20, 8 s in; `autopilot` shows it in A); `places-top` /
/// `places-bottom` (only Places open, a place selected, the grid at its top or its end: the
/// pinned place details bar); `tile-focus` (keyboard focus in the places and palette grids, see
/// `tileFocusCheck`); `place-details` (a click on a place tile shows its details, also after Go
/// and Fly; with `--ui-demo-search=` on a search result, see `placeDetailsCheck`); `failing` (the
/// default scene, then every refresh panics: the HUD's "Rendering failed" line); `search-toggle` (search
/// "limit", Tours closed by a header click during it); `search-esc` (Esc in the search field, see
/// `searchEscapeCheck`); `overlays` / `overlays-off` (Interior, Overlays and Quality with their
/// Mores open; off: the rows other settings disable shown disabled), `orbit-dots` (the toolbar's
/// Orbit popover, `help-orbit-dots.png`). `--ui-demo-search=text` starts any scene with that search;
/// `perf` runs the scripted control-center measurement instead (UIPerf).
public enum UIDemo {
    /// `--ui-demo-out=dir`: where the screenshots go (default build/screens).
    static var outDir: String {
        let prefix = "--ui-demo-out="
        return CommandLine.arguments.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
            ?? "build/screens"
    }

    #if os(macOS)
    /// The window as drawn, without the screen: AppKit draws the SwiftUI content and chrome
    /// (`cacheDisplay`), Rust renders the Metal canvas with its overlays (`capturePng`), and the
    /// canvas goes under the content where the fractal view is. Needs no screen-recording
    /// permission and works for a window behind all others.
    @MainActor
    static func capture(window: NSWindow, explorer: Explorer, scene: String) {
        try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
        // The window server's image of our own window (no permission needed for one's own
        // windows; it has the composited Metal layer and the sidebar's materials). Fallback below.
        var windowPng: Data?
        if let cg = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(window.windowNumber),
                                            [.boundsIgnoreFraming, .bestResolution]),
           cg.width > 16 {
            let rep = NSBitmapImageRep(cgImage: cg)
            windowPng = rep.representation(using: .png, properties: [:])
            try? windowPng?.write(to: URL(fileURLWithPath: "\(outDir)/window-\(scene).png"))
        }
        let canvasPath = "\(outDir)/canvas-\(scene).png"
        guard explorer.capturePng(path: canvasPath),
              let canvas = NSImage(contentsOfFile: canvasPath),
              let root = window.contentView?.superview ?? window.contentView,
              let fractal = findFractalView(root),
              let rep = root.bitmapImageRepForCachingDisplay(in: root.bounds) else {
            print("ui-demo: capture failed")
            return
        }
        root.cacheDisplay(in: root.bounds, to: rep)
        let size = root.bounds.size
        let scale = CGFloat(rep.pixelsWide) / size.width
        guard let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: rep.pixelsWide, pixelsHigh: rep.pixelsHigh,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: out) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x: scale, y: scale)
        let fr = fractal.convert(fractal.bounds, to: root)
        canvas.draw(in: fr)
        rep.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .sourceOver, fraction: 1,
                 respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        // The composite is only the fallback: AppKit's `cacheDisplay` draws the canvas's black
        // SwiftUI background over the Metal picture and the sidebar's materials as flat colour
        // (a "mostly black" capture), so with the window server's image at hand that is the
        // control-center picture too.
        let composite = windowPng ?? out.representation(using: .png, properties: [:])
        try? composite?.write(to: URL(fileURLWithPath: "\(outDir)/control-center-\(scene).png"))
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(outDir)/chrome-\(scene).png"))
    }

    /// `--ui-demo=help-window`: the help window, kept behind all others.
    @MainActor static var helpWindow: NSWindow?

    /// The window as the window server has it plus its popovers (child windows of their own),
    /// composited in place: `help-<scene>.png`.
    @MainActor
    static func captureWithPopovers(window: NSWindow, scene: String) {
        func image(_ w: NSWindow) -> CGImage? {
            CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(w.windowNumber),
                                    [.boundsIgnoreFraming, .bestResolution])
        }
        guard let base = image(window) else { print("ui-demo: popover capture failed"); return }
        let popovers = NSApplication.shared.windows.filter {
            $0 !== window && $0.isVisible && String(describing: type(of: $0)).contains("Popover")
        }
        var union = window.frame
        for p in popovers { union = union.union(p.frame) }
        let scale = CGFloat(base.width) / window.frame.width
        guard let ctx = CGContext(data: nil, width: Int(union.width * scale), height: Int(union.height * scale),
                                  bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        func draw(_ img: CGImage, _ frame: NSRect) {
            ctx.draw(img, in: CGRect(x: (frame.minX - union.minX) * scale, y: (frame.minY - union.minY) * scale,
                                     width: frame.width * scale, height: frame.height * scale))
        }
        draw(base, window.frame)
        for p in popovers { if let img = image(p) { draw(img, p.frame) } }
        guard let out = ctx.makeImage() else { return }
        let rep = NSBitmapImageRep(cgImage: out)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(outDir)/help-\(scene).png"))
        print("ui-demo: help capture \(scene): \(popovers.count) popover(s)")
    }

    @MainActor
    static func findFractalView(_ v: NSView) -> NSView? {
        if v is FractalNSView { return v }
        for s in v.subviews { if let f = findFractalView(s) { return f } }
        return nil
    }
    #endif

    public static var scene: String? {
        let prefix = "--ui-demo"
        guard let a = CommandLine.arguments.first(where: { $0.hasPrefix(prefix) }) else { return nil }
        return a.hasPrefix(prefix + "=") ? String(a.dropFirst(prefix.count + 1)) : "orbit"
    }
    public static var enabled: Bool { scene != nil }

    /// `tile-focus`, `place-details`: the control center's tiles record their frames
    /// (`DemoTileFrame`), and the pinned details bar the place it shows (`shownDetails`).
    static let recordsTileFrames = scene == "tile-focus" || scene == "place-details"
    /// The recorded tile frames by "place:<id>" / "palette:<id>"; "card:places": the Places card.
    @MainActor static var tileFrames: [String: CGRect] = [:]
    /// The place the pinned `PlaceDetailsBar` shows now (nil: the bar shows none).
    @MainActor static var shownDetails: String?

    /// `--ui-demo-size=WxH`: the demo window's size in points, title bar included, so a capture
    /// maps 1:1 to an App Store size (1440x900 → 2880x1800 on a Retina screen). Nil: the default.
    static var windowSize: CGSize? {
        let prefix = "--ui-demo-size="
        guard let a = CommandLine.arguments.first(where: { $0.hasPrefix(prefix) }) else { return nil }
        let parts = a.dropFirst(prefix.count).split(separator: "x").compactMap { Double($0) }
        guard parts.count == 2, parts.allSatisfy({ $0.isFinite && $0 >= 200 && $0 <= 10_000 }) else { return nil }
        return CGSize(width: parts[0], height: parts[1])
    }
    /// `tour-<id>` scenes show the canvas and the tour card without the control center.
    /// (`--ui-demo-sidebar`: open all the same, to see the tour close it and bring it back.)
    static var hidesSidebar: Bool {
        scene?.hasPrefix("tour-") == true && !CommandLine.arguments.contains("--ui-demo-sidebar")
    }

    /// The control center's section state in a demo: a volatile suite, emptied at launch (all
    /// sections open; the perf scene starts with Places and a few others collapsed), so a
    /// scene neither depends on nor changes the user's sidebar.
    static let defaults: UserDefaults = {
        let name = "almondbread.ui-demo"
        let d = UserDefaults(suiteName: name) ?? .standard
        d.removePersistentDomain(forName: name)
        if scene == "perf" {
            d.set("controls,interior,journey,lighting,overlays,places", forKey: "controlCenter.collapsed")
        } else if scene == "tile-focus" {
            // Places and Look (the palette grid) open.
            d.set("controls,interior,journey,lighting,overlays,quality,tours,view", forKey: "controlCenter.collapsed")
        } else if scene == "places-top" || scene == "places-bottom" || scene == "place-details" {
            // Only Places open: the grid alone fills the sidebar.
            d.set("controls,interior,journey,lighting,look,overlays,quality,tours,view", forKey: "controlCenter.collapsed")
        } else if scene == "more" || scene == "more-open" {
            // Navigation, Look and Lighting open; `more-open`: their Mores open too.
            d.set("controls,interior,journey,overlays,places,quality,tours", forKey: "controlCenter.collapsed")
            if scene == "more-open" { d.set("lighting,look,view", forKey: ControlMore.openKey) }
        } else if scene == "overlays" || scene == "overlays-off" || scene == "orbit-dots" {
            // Interior, Overlays and Iterations & quality open with their Mores: the rows that
            // another setting disables (kb: decisions/controls "Disabled, not hidden").
            // (`overlays-off`: Interior closed, so the mini-map rows and Quality fit the window.)
            d.set("controls,journey,lighting,look,places,tours,view" + (scene == "overlays-off" ? ",interior" : ""),
                  forKey: "controlCenter.collapsed")
            d.set("interior,overlays,quality", forKey: ControlMore.openKey)
        } else if scene == "sidebar" || scene == "sidebar-2" {
            // The settings rows: View, Look (or, scrolled past it, Overlays and Quality) open.
            d.set(scene == "sidebar" ? "controls,interior,journey,lighting,places,overlays,quality"
                  : "controls,interior,journey,look,places,view", forKey: "controlCenter.collapsed")
        }
        return d
    }()

    /// `places-top` / `places-bottom`: a place selected (its pinned details bar), the grid scrolled
    /// to its top or to its end. Top: the grid's first tile; bottom: the place with the longest
    /// description (the bar's capped, scrolling text).
    @MainActor static var selectedPlace: String? {
        switch scene {
        case "places-top": ExplorerModel.places.first?.id
        case "places-bottom": ExplorerModel.places.max { $0.description.count < $1.description.count }?.id
        default: nil
        }
    }
    /// The section header the control center scrolls to (bottom edge) once it is laid out.
    static var scrollTarget: String? {
        scene == "places-bottom" ? ControlSection.controls.tourID : nil
    }

    /// The control center's search text the scene starts with (shows that section on top).
    static var search: String? {
        // `--ui-demo-search=text`: any scene with that search (place and palette names).
        let prefix = "--ui-demo-search="
        if let a = CommandLine.arguments.first(where: { $0.hasPrefix(prefix) }) { return String(a.dropFirst(prefix.count)) }
        return switch scene {
        case "palettes": "palette"
        case "autopilot": "autopilot"
        case "pi", "pi-flight": "π"
        case "cosmic", "cosmic-deep": "cosmic"
        case "help-control": "iterations"
        case "journey-stop": "journey"
        case "tours": "tour"
        case "search-toggle", "search-esc": "limit"
        default: nil
        }
    }

    @MainActor
    static func configure(_ model: ExplorerModel, explorer: Explorer) {
        guard let scene else { return }
        model.applyLook("aurora")
        // `--ui-demo-aa=off|x4|x9|x16`: the anti-aliasing of the scene (x9 by default, for
        // captures; `off` measures what a user with the default setting waits for).
        let aaPrefix = "--ui-demo-aa="
        let aa = CommandLine.arguments.first { $0.hasPrefix(aaPrefix) }.map { String($0.dropFirst(aaPrefix.count)) }
        model.supersampling = Supersampling.allCases.first { "\($0)" == aa } ?? .x9
        // `developer`: the default scene with the HUD's developer details (not stored).
        if scene == "developer" { model.hudDetails = true }
        // `tour-<id>`: every step of a guided tour captured in turn (kb: decisions/controls "Guided
        // tours"); `--ui-demo-tour-wait=3:14,7:12` sets the seconds before a step's capture.
        if scene.hasPrefix("tour-") {
            #if os(macOS)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { runTour(model, explorer: explorer, id: String(scene.dropFirst(5))) }
            #else
            // iOS: the tour starts; the UI test steps through its card (kb: decisions/controls "Touch").
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { model.startTour(String(scene.dropFirst(5))) }
            #endif
            return
        }
        // `interior-cycle`: the control center's interior picker on a settled view (a recolour,
        // no new job): each colouring captured once the view settled again.
        if scene == "interior-cycle" {
            #if os(macOS)
            try? explorer.setViewport(re: "-0.45", im: "0.25", scale: 0.0012)
            model.interiorColoring = .bubbles
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { runInteriorCycle(model, explorer: explorer) }
            #endif
            return
        }
        switch scene {
        case "search-toggle":
            // A header click during a search ("limit": Tours, Iterations & quality with its More
            // forced open): Tours closes for this search only.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { UIPerf.actions.send(.toggle(.tours)) }
        case "more", "more-open":
            // Hidden settings changed: Lighting's More shows "· 2 changed", Look's "· 1 changed".
            model.lightAngle = 60
            model.glowWidth = 20
            model.depthTint = 0.05
        case "overlays", "orbit-dots", "overlays-off":
            // `overlays`: orbit and mini-map on, the angle colouring, automatic iterations;
            // `overlays-off`: both off, the bubbles colouring, manual iterations: the orbit's dot
            // count, the mini-map rows, Stripes, Colour and the Upper limit shown disabled.
            // `orbit-dots`: `overlays` with the toolbar's Orbit popover open.
            try? explorer.setViewport(re: "-0.743643887037151", im: "0.13182590420533", scale: 1.25e-6)
            let on = scene != "overlays-off"
            model.interiorColoring = on ? .angle : .bubbles
            model.orbitEnabled = on
            model.orbitLength = 120
            model.mapEnabled = on
            model.mapLevels = 3
            model.autoIterations = on
            _ = explorer.input(event: .pointer(x: 150, y: -80))
        case "interior":
            try? explorer.setViewport(re: "-0.1225", im: "0.7445", scale: 0.0004)
            model.interiorColoring = .bubbles
            model.orbitEnabled = true
            model.orbitLength = 60
            model.mapEnabled = false
            _ = explorer.input(event: .pointer(x: 40, y: 30))
        case "deep", "deep-map-large":
            // deep-map-large: then the map's enlarge button, pressed through the real hit test.
            try? explorer.setViewportText(
                re: "-1.99999999999999999999999999999999999999999999898704139472119329940998074630723121589755867176089901",
                im: "0", scale: "1.25e-94")
            model.interiorColoring = .period
            model.orbitEnabled = true
            model.orbitLength = 300
            model.mapEnabled = true
            model.mapLevels = 4
            _ = explorer.input(event: .pointer(x: 10, y: 4))
        case "orbit-neck", "orbit-slow":
            // Slow escapes by the -3/4 neck at 1373× (the orbit-only whole-set map with its dot
            // cloud): the user's example point (escapes after a few hundred steps) and one that
            // takes ~31 000.
            let (re, im) = scene == "orbit-neck" ? ("-0.7486543886670294", "0.04900223068004966")
                : ("-0.75", "0.0001")
            try? explorer.setViewport(re: re, im: im, scale: 3.75e-3 / 1373)
            model.interiorColoring = .angle
            model.orbitEnabled = true
            model.orbitLength = 120
            model.mapEnabled = false
            _ = explorer.input(event: .pointer(x: 0, y: 0))
        case _ where scene.hasPrefix("lab"):
            // `lab`, `lab-z0`, `lab-p`, `lab-reset`: the parameter lab (F10, ParameterLab.swift).
            LabDemo.configure(model, explorer: explorer, scene: scene)
        case "places":
            // (After the first layout: a place is fitted to the view size.)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { model.goToPlace("elephants") }
        case "places-top", "places-bottom":
            if let id = selectedPlace { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { model.goToPlace(id) } }
        case _ where scene.hasPrefix("place-"):
            // `place-<id>`: any catalogue place in its look (App Store shots of a view).
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { model.goToPlace(String(scene.dropFirst(6))) }
        case "palettes":
            model.applyPalette(model.library.first { $0.category == "natural" }?.id ?? "aurora")
            try? explorer.setViewport(re: "-0.743643887037151", im: "0.13182590420533", scale: 1.25e-6)
        case "pi":
            // The π meter at the cusp (kb: techniques/pi-in-the-mandelbrot-set).
            model.piMeterEnabled = true
            try? explorer.setViewportText(re: "0.2500001", im: "0", scale: "3e-10")
        case "pi-flight", "pi-flight-late", "pi-cusp", "pi-cusp-late":
            // The π hunt (the π tour's guided flight) at the neck or the cusp, captured on the
            // way: 8 s in (the probe sliding) or 16 s ("-late": the deepest counts, the trail
            // crawling). Steps 3 and 5 of tours/pi.md.
            let step = scene.hasPrefix("pi-cusp") ? 4 : 2
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                model.startTour("pi")
                model.tourGo(step)
            }
        case "help-canvas", "help-cockpit":
            // The cosmic scale's help popover (kb: decisions/controls "Help"): the scale above
            // the mini-map, then a press on its "?" badge (below, once the view settled).
            try? explorer.setViewport(re: "-0.743643887037151", im: "0.13182590420533", scale: 1.25e-9)
            model.mapEnabled = true
            model.mapLevels = 2
            model.cosmicScale = true
            model.piMeterEnabled = true
        case "help-window":
            // The help window's page "What am I seeing?" in a window of its own, behind all others.
            #if os(macOS)
            HelpCenter.shared.page = .seeing
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 660),
                             styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Almondbread Help"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: HelpView().preferredColorScheme(.dark))
            w.orderBack(nil)
            helpWindow = w
            #endif
        case "turn", "turn-julia":
            // F9 (kb: plans/f9-turn): the pinned fractal row's turn slider and start value, the
            // view turned 40° from the whole set with z₀ = 0.2 + 0.1i ("turn-julia": 90°, the
            // Julia set of the centre's c, from the seahorse valley at 1e-4).
            if scene == "turn" {
                try? explorer.setViewport(re: "-0.6", im: "0", scale: 0.0035)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    model.setStart(re: "0.2", im: "0.1")
                    model.setTurn(40)
                }
            } else {
                try? explorer.setViewport(re: "-0.7436", im: "0.1318", scale: 2.5e-4)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { model.setTurn(90) }
            }
        case "multibrot":
            // The pinned fractal row with its power picker (z⁴ + c).
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { model.selectFormula("multibrot4") }
        case "cosmic":
            // The size scale stacked above the mini-map (both bottom left).
            try? explorer.setViewport(re: "-0.743643887037151", im: "0.13182590420533", scale: 1.25e-9)
            model.mapEnabled = true
            model.mapLevels = 2
            model.cosmicScale = true
        case "julia", "julia-deep", "help-julia":
            // The Julia panel (kb: plans/f1-julia-view) at the end of the map row, the orbit on
            // the Douady rabbit's c (the top bulb's centre), the maps at their default three
            // levels; `-deep`: at 1e-9 in seahorse valley, the maps' deeper levels and the panel
            // of the pointer's c (inside a period-39 component there).
            if scene != "julia-deep" {
                try? explorer.setViewport(re: "-0.5", im: "0.1", scale: 0.0035)
                _ = explorer.input(event: .pointer(x: (-0.122561166876654 + 0.5) / 0.0035,
                                                   y: (0.744861766619744 - 0.1) / 0.0035))
            } else {
                try? explorer.setViewport(re: "-0.743643887037151", im: "0.13182590420533", scale: 1.25e-9)
                _ = explorer.input(event: .pointer(x: 150, y: -80))
            }
            model.orbitEnabled = true
            model.orbitLength = 60
            model.mapEnabled = true
            model.mapLevels = 3
            model.juliaEnabled = true
        case "mandelbrot-panel":
            // The Mandelbrot panel of a Julia view (kb: decisions/controls "Mandelbrot panel"):
            // the `julia` scene, then the Douady rabbit's Julia set opened as a click on the Julia
            // panel opens it (whole, the way back the view at 0.0035): the panel in the Julia
            // panel's place, the view it came from with a marker at k.
            try? explorer.setViewport(re: "-0.5", im: "0.1", scale: 0.0035)
            _ = explorer.input(event: .pointer(x: (-0.122561166876654 + 0.5) / 0.0035,
                                               y: (0.744861766619744 - 0.1) / 0.0035))
            model.orbitEnabled = true
            model.orbitLength = 60
            model.mapEnabled = true
            model.mapLevels = 3
            model.juliaEnabled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                model.openJulia(re: "-0.122561166876654", im: "0.744861766619744")
            }
        case "mandelbrot-panel-twin":
            // The Julia twin of a deep view (the Misiurewicz point c = i, 1e-32 per point) with every
            // overlay off: the Mandelbrot panel shows anyway (on at every entry), the deep view it
            // came from with the marker at its centre (k).
            try? explorer.setViewportText(re: "0", im: "1", scale: "1e-32")
            model.orbitEnabled = false
            model.mapEnabled = false
            model.juliaEnabled = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { model.juliaTwin() }
        case "cosmic-deep":
            try? explorer.setViewportText(
                re: "-1.99999999999999999999999999999999999999999999898704139472119329940998074630723121589755867176089901",
                im: "0", scale: "1.25e-94")
            model.cosmicScale = true
        case "compass":
            // A turned view: the compass at the top right (kb: decisions/controls "Compass").
            try? explorer.setViewport(re: "-0.743643887037151", im: "0.13182590420533", scale: 1.25e-6)
            explorer.setAngle(degrees: 35)
            model.mapEnabled = true
            model.mapLevels = 2
        case "accessibility":
            // The accessibility elements of the Rust-drawn controls (kb: plans/a11y-canvas-controls):
            // a turned view (compass), two maps, the Julia panel, the cosmic scale and the π meter;
            // the tree is printed and pressed once the view settled (macOS: `accessibilityCheck`).
            // At 1e-9 (deep enough for a second map level; at 3000× there is only one).
            try? explorer.setViewport(re: "-0.743643887037151", im: "0.13182590420533", scale: 1.25e-9)
            explorer.setAngle(degrees: 35)
            model.orbitEnabled = true
            model.mapEnabled = true
            model.mapLevels = 2
            model.juliaEnabled = true
            model.cosmicScale = true
            model.piMeterEnabled = true
            _ = explorer.input(event: .pointer(x: 150, y: -80))
        case "compass-maps":
            // Maps in the top-right corner too: the compass moves left of them.
            try? explorer.setViewport(re: "-0.743643887037151", im: "0.13182590420533", scale: 1.25e-6)
            explorer.setAngle(degrees: -120)
            model.mapEnabled = true
            model.mapLevels = 2
            model.mapPlacement = .topRight
        case "progress", "progress-late":
            // Render progress (kb: decisions/controls "Render progress"): a high manual limit
            // at the -3/4 neck, captured mid-render (`-late`: once the slowest pixels decide).
            model.autoIterations = false
            model.maxIterationsCap = 2_000_000
            model.manualIterations = 2_000_000
            try? explorer.setViewport(re: "-0.74999996120361811", im: "0.00036918279150454967", scale: 1e-11)
        case "failing":
            // The HUD's "Rendering failed here" (kb: techniques/hang-prevention "Panic log"): the
            // default view, then every refresh panics through the test hook (the view stays).
            try? explorer.setViewport(re: "-0.743643887037151", im: "0.13182590420533", scale: 1.25e-6)
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { model.simulateRenderFailure(frames: 1_000_000) }
        case "raise":
            // "Raise to 10 M" (kb: techniques/auto-iterations "Raise the upper limit"): N's
            // period-30 957 landing at 1e-166 is all fog at the default 200 k Upper limit.
            model.autoIterations = true
            model.maxIterationsCap = 200_000
            try? explorer.setViewportText(
                re: "-1.25356534474835587527493183735940999452038946488377636763638567580192395042423734111416289926432818195925721840346476271763350256350820210346221813715651311190681110426723575567067949455901507413607124893670181271",
                im: "0.343076237238640216296082924363370657183074268923787958856435417090662626375457223830906518729830214630275591508889966174381411005560784997998363748427943042064661098977896576691498886101353087867833483948599347664",
                scale: "2.04384e-166")
        case "seek":
            // Seek minibrot (N) at the Airplane: the HUD's "Minibrot, period N" and its
            // "What's a period?" tour link (kb: decisions/controls "Finding the tours"; the iOS UI
            // test taps it).
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { model.goToPlace("airplane") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { model.seekMinibrot() }
        case "tours":
            // The Tours section with one tour done (its checkmark).
            model.markTourDone("feigenbaum")
        case "journey-stop":
            // (After the first layout: the journey starts from the fitted home view.)
            model.journeyStops = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { model.startJourney(seed: 4711) }
        case "cruise-reverse":
            // The HUD cockpit in reverse cruise (kb: decisions/controls "Driving levels"): Q ten
            // times (gear 10, ×5/s out, "reverse 10 · boost") from 1e-20, captured 8 s in, lane
            // assist on.
            try? explorer.setViewport(re: "-0.743643887037158704752191506114774", im: "0.131825904205311970493132056385139",
                                      scale: 1e-20)
            model.laneAssist = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                for _ in 0..<10 { model.pedalOut() }
            }
        case "autopilot":
            try? explorer.setViewport(re: "-0.743643887037151", im: "0.13182590420533", scale: 1e-4)
            model.mapEnabled = true
            model.mapLevels = 2
            model.toggleAutopilot()
        case "autopilot-wish":
            // The target marker (kb: decisions/controls "Target marker"): the autopilot from the
            // seahorse valley with a synthetic pointer held to the right (a direction wish; the
            // real mouse is never moved), captured 8 s in.
            try? explorer.setViewport(re: "-0.743643887037151", im: "0.13182590420533", scale: 1e-4)
            model.targetMarker = true
            model.toggleAutopilot()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                _ = explorer.input(event: .pointer(x: 0, y: 0))
                _ = explorer.input(event: .pointer(x: 150, y: 10))
                _ = explorer.input(event: .pointer(x: 300, y: 20))
            }
        default:
            try? explorer.setViewport(re: "-0.743643887037151", im: "0.13182590420533", scale: 1.25e-6)
            model.interiorColoring = .angle
            model.orbitEnabled = true
            model.orbitLength = 120
            model.mapEnabled = true
            model.mapLevels = 3
            _ = explorer.input(event: .pointer(x: 150, y: -80))
        }
        if UIPerf.enabled {
            UIPerf.run(model)
            return
        }
        // Report the window once the view settled and the maps had time to render.
        let start = Date()
        var helpShownAt: Date?
        /// deep-map-large: the view's centre when the map's enlarge button was pressed.
        var centreAtPress = ""
        var pressLine = ""
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { timer in
            MainActor.assumeIsolated {
                model.refreshStats()
                #if os(macOS)
                let moving = scene.hasPrefix("autopilot") || scene == "cruise-reverse" || scene.hasPrefix("pi-flight") || scene.hasPrefix("pi-cusp") || scene == "seek"
                // journey-stop: captured once the journey rests at its first landmark.
                let stopReady = (scene != "journey-stop" || model.journeyAtStop)
                    // seek: on arrival at the minibrot found (the HUD names its period for 6 s).
                    && (scene != "seek" || model.stats?.seek.phase == "arrived")
                let movingAt: Double = scene.hasSuffix("-late") ? 17 : scene.hasPrefix("pi-") ? 9 : 8
                let t = Date().timeIntervalSince(start)
                // Progress scenes: mid-render, with the ETA shown (`-late`: the step count too).
                let progress = model.stats?.progress
                let progressReady = scene.hasPrefix("progress")
                    && (progress?.etaSeconds ?? -1) > 0
                    && (!scene.hasSuffix("-late") || (progress?.stepsReached ?? 0) > 0)
                    && t > 6
                // failing: once the HUD says so (frames panic from 4 s on; the view never settles).
                let failingReady = scene == "failing" && !model.renderFailure.isEmpty && t > 6
                let early = progressReady || failingReady
                if early || !scene.hasPrefix("progress") && scene != "failing" && t > (moving ? movingAt : 8) && stopReady,
                   early || model.stats?.settled == true || moving,
                   let w = NSApplication.shared.windows.first(where: { $0.isVisible && $0.contentView != nil && $0 !== helpWindow
                       && !String(describing: type(of: $0)).contains("Popover") }) {
                    // help-canvas: press the cosmic scale's badge, capture once its popover is up.
                    // help-cockpit, help-julia: that panel's badge, pressed through the real hit test.
                    if scene == "help-cockpit" || scene == "help-julia" {
                        let topic = String(scene.dropFirst("help-".count))
                        if helpShownAt == nil, let root = w.contentView, let fractal = findFractalView(root) {
                            let badges = explorer.helpBadges()
                            print("ui-demo: badges " + badges.map { "\($0.topic) \(Int($0.x)),\(Int($0.y))" }.joined(separator: " · "))
                            if let b = badges.first(where: { $0.topic == topic }) {
                                let hit = model.helpPress(x: b.x, y: b.y, size: fractal.bounds.size)
                                print("ui-demo: \(topic) badge press hit=\(hit) popover=\(model.canvasHelp?.topic.rawValue ?? "none")")
                            }
                            helpShownAt = Date()
                        }
                        if Date().timeIntervalSince(helpShownAt ?? Date()) < 2 { return }
                    }
                    if scene.hasSuffix("map-large") {
                        if helpShownAt == nil, let root = w.contentView, let fractal = findFractalView(root) {
                            centreAtPress = explorer.stats().shown.re + "," + explorer.stats().shown.im
                            if let b = explorer.helpBadges().first(where: { $0.topic == "map-enlarge" }) {
                                let hit = model.helpPress(x: b.x, y: b.y, size: fractal.bounds.size)
                                pressLine = "map-enlarge press hit=\(hit) large=\(model.mapLarge)"
                            } else {
                                pressLine = "no map-enlarge badge"
                            }
                            helpShownAt = Date()
                        }
                        if Date().timeIntervalSince(helpShownAt ?? Date()) < (scene == "map-large" ? 1.5 : 10) { return }
                        let jumped = explorer.stats().shown.re + "," + explorer.stats().shown.im != centreAtPress
                        print("ui-demo: \(pressLine); after it jumped=\(jumped), panels " + explorer.overlayPanels().map {
                            "\($0.id) \(Int($0.x)),\(Int($0.y)) \(Int($0.width))x\(Int($0.height))" }.joined(separator: " · "))
                        print("ui-demo: badges " + explorer.helpBadges().map { "\($0.topic) \(Int($0.x)),\(Int($0.y))" }.joined(separator: " · "))
                    }
                    if scene == "help-canvas" {
                        if helpShownAt == nil,
                           let b = explorer.helpBadges().first(where: { $0.topic == "cosmic-scale" }),
                           let root = w.contentView, let fractal = findFractalView(root) {
                            model.showCanvasHelp(.cosmicScale, x: b.x, y: b.y, radius: b.radius, size: fractal.bounds.size)
                            helpShownAt = Date()
                            print("ui-demo: badges " + explorer.helpBadges().map { "\($0.topic) \(Int($0.x)),\(Int($0.y))" }.joined(separator: " · "))
                        }
                        if Date().timeIntervalSince(helpShownAt ?? Date()) < 2 { return }
                    }
                    timer.invalidate()
                    capture(window: w, explorer: explorer, scene: scene)
                    if scene == "accessibility" { accessibilityCheck(window: w, model: model) }
                    if scene == "tile-focus" { tileFocusCheck(window: w, model: model) }
                    if scene == "place-details" { placeDetailsCheck(window: w, model: model, explorer: explorer) }
                    if scene == "search-esc" { searchEscapeCheck(window: w, model: model, explorer: explorer) }
                    if scene.hasPrefix("help") || scene == "orbit-dots" { captureWithPopovers(window: w, scene: scene) }
                    if let h = helpWindow { captureWithPopovers(window: h, scene: scene + "-help") }
                    // The View menu as built (AppKit adds "Enter Full Screen", ⌃⌘F).
                    if let view = NSApplication.shared.mainMenu?.items.first(where: { $0.title == "View" })?.submenu {
                        view.update()
                        let items = view.items.filter { !$0.isSeparatorItem }.map { item in
                            let mods = item.keyEquivalentModifierMask
                            let key = item.keyEquivalent.isEmpty ? "" : " [" + (mods.contains(.control) ? "⌃" : "")
                                + (mods.contains(.option) ? "⌥" : "") + (mods.contains(.shift) ? "⇧" : "")
                                + (mods.contains(.command) ? "⌘" : "") + item.keyEquivalent.uppercased() + "]"
                            return item.title + key
                        }
                        print("ui-demo: view menu: " + items.joined(separator: " | "))
                    }
                    print("ui-demo: window \(w.windowNumber) orbit: \(model.orbit?.text ?? "")")
                    fflush(stdout)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 20) { exit(0) }
                }
                #endif
            }
        }
    }
}

#if os(macOS)
extension UIDemo {
    /// A real click (down, up) on a recorded tile (`DemoTileFrame`) of the background window: its
    /// frame as SwiftUI laid it out (global = the window's content, top-left origin) → window
    /// coordinates (bottom-left origin). False: no such tile.
    @MainActor
    static func clickTile(_ tile: String, in window: NSWindow) -> Bool {
        guard let f = tileFrames[tile], let content = window.contentView else { return false }
        let p = NSPoint(x: f.midX, y: content.bounds.height - f.midY)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            if let ev = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                NSApp.sendEvent(ev)
            }
        }
        return true
    }

    /// `--ui-demo=search-esc`: the search field ("limit") takes the focus (⌘F's path), then an Esc
    /// press and release go through the event queue (the canvas's key monitor) of the background
    /// window. The canvas must have the keyboard focus afterwards and the field must be empty.
    /// Captures `window-search-esc-after.png`;
    /// ends with "ui-demo: search esc OK" or "... FAILED: reasons".
    @MainActor
    static func searchEscapeCheck(window: NSWindow, model: ExplorerModel, explorer: Explorer) {
        func field(_ v: NSView) -> NSTextField? {
            if let t = v as? NSTextField, t.placeholderString == "Search settings" { return t }
            for s in v.subviews { if let f = field(s) { return f } }
            return nil
        }
        model.requestSearchFocus()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            var failures: [String] = []
            let before = String(describing: window.firstResponder.map { type(of: $0) })
            print("ui-demo: search esc: before: responder \(before), field focused \(model.searchFieldFocused), "
                  + "text \"\(window.contentView.flatMap(field)?.stringValue ?? "?")\"")
            if !(window.firstResponder is NSText) || !model.searchFieldFocused { failures.append("the search field did not take the focus") }
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                if let ev = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                             windowNumber: window.windowNumber, context: nil, characters: "\u{1b}",
                                             charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53) {
                    NSApp.postEvent(ev, atStart: false)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                let after = String(describing: window.firstResponder.map { type(of: $0) })
                let text = window.contentView.flatMap(field)?.stringValue ?? "?"
                print("ui-demo: search esc: after: responder \(after), field focused \(model.searchFieldFocused), text \"\(text)\"")
                if !(window.firstResponder is FractalNSView) { failures.append("the canvas has not the focus (\(after))") }
                if !text.isEmpty { failures.append("the field still says \"\(text)\"") }
                if model.searchFieldFocused { failures.append("the field still counts as focused") }
                capture(window: window, explorer: explorer, scene: "search-esc-after")
                print(failures.isEmpty ? "ui-demo: search esc OK" : "ui-demo: search esc FAILED: " + failures.joined(separator: "; "))
                fflush(stdout)
            }
        }
    }

    /// The recorded tiles of a kind ("place:", "palette:") laid out inside the window, in reading order.
    @MainActor
    static func shownTiles(_ kind: String, in window: NSWindow) -> [String] {
        let height = window.contentView?.bounds.height ?? 0
        return tileFrames.filter { $0.key.hasPrefix(kind) && $0.value.midY > 0 && $0.value.midY < height }
            .sorted { ($0.value.minY, $0.value.minX) < ($1.value.minY, $1.value.minX) }.map(\.key)
    }

    /// `--ui-demo=place-details` (with `--ui-demo-search=text`: on the search results): a real
    /// click on the first place tile must show that place in the pinned details bar; then Go
    /// (the bar's action; another fractal's place switches the fractal) and, after a click on the
    /// last of the first five tiles, Fly must leave the selected place's details shown. Captures
    /// `window-place-details-<step>.png`; ends with "ui-demo: place details OK" or "... FAILED: reasons".
    @MainActor
    static func placeDetailsCheck(window: NSWindow, model: ExplorerModel, explorer: Explorer) {
        let places = shownTiles("place:", in: window)
        var failures: [String] = []
        func card() -> String {
            guard let f = tileFrames["card:places"] else { return "card none" }
            return "card \(Int(f.minY))..\(Int(f.maxY)) (\(Int(f.height)) pt)"
        }
        func expect(_ step: String, _ tile: String) {
            let want = String(tile.dropFirst("place:".count))
            let got = shownDetails
            print("ui-demo: details \(step) → \(got ?? "none") [fractal \(model.formula), \(card())]")
            if got != want { failures.append("\(step): details \(got ?? "none") != \(want)") }
            capture(window: window, explorer: explorer, scene: "place-details-" + step)
        }
        print("ui-demo: details on screen: \(places.count) place tiles: \(places.prefix(6).joined(separator: " "))")
        // (A later tile: the last of the first five; further down a tile can be under the
        // pinned bar itself, and a click there hits the bar.)
        guard let first = places.first, let last = places.prefix(5).last else {
            print("ui-demo: place details FAILED: no place tiles on screen")
            fflush(stdout)
            return
        }
        let id = { (t: String) in String(t.dropFirst("place:".count)) }
        let steps: [(Double, () -> Void)] = [
            (0, { _ = clickTile(first, in: window) }),
            (1, { expect("click", first); model.goToPlace(id(first)) }),
            (3, { expect("go", first); _ = clickTile(last, in: window) }),
            (4, { expect("click-last", last); model.flyToPlace(id(last)) }),
            (7, {
                expect("fly", last)
                print(failures.isEmpty ? "ui-demo: place details OK" : "ui-demo: place details FAILED: " + failures.joined(separator: "; "))
                fflush(stdout)
            }),
        ]
        for (t, f) in steps { DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: f) }
    }

    /// `--ui-demo=tile-focus`: keyboard focus in the control center's tile grids, through real
    /// events sent to the background window (no focus taken, the real mouse never moves): a
    /// click on a place tile, then Tab, →, ⇧Tab; a click on a palette swatch, then Tab. Each
    /// step prints the tile with the keyboard focus; ends with "ui-demo: tile focus OK" or
    /// "... FAILED: reasons".
    @MainActor
    static func tileFocusCheck(window: NSWindow, model: ExplorerModel) {
        func click(_ tile: String) -> Bool { clickTile(tile, in: window) }
        func key(_ chars: String, _ code: UInt16, shift: Bool = false) {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                if let ev = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: shift ? [.shift] : [],
                                             timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                             context: nil, characters: chars, charactersIgnoringModifiers: chars,
                                             isARepeat: false, keyCode: code) {
                    NSApp.sendEvent(ev)
                }
            }
        }
        // The tiles laid out inside the window, in reading order (with `--ui-demo-search=` the
        // grids hold the search results).
        func shown(_ kind: String) -> [String] { shownTiles(kind, in: window) }
        let places = shown("place:"), palettes = shown("palette:")
        var failures: [String] = []
        var log: [String] = []
        func expect(_ step: String, _ want: String?) {
            let got = model.keyFocusTile
            log.append("\(step) → \(got ?? "none") (\(window.firstResponder.map { String(describing: type(of: $0)) } ?? "-"))")
            if got != want { failures.append("\(step): \(got ?? "none") != \(want ?? "none")") }
        }
        var steps: [() -> Void] = []
        // A click on the second tile, Tab, → and ⇧Tab (places); a click and Tab (palettes).
        if places.count >= 4 {
            steps += [
                { if !click(places[1]) { failures.append("no tile \(places[1])") } },
                { expect("click \(places[1])", places[1]); key("\t", 48) },
                { expect("tab", places[2]); key("\u{F703}", 124) },
                { expect("right", places[3]); key("\u{19}", 48, shift: true) },
                { expect("shift-tab", places[2]) },
            ]
        }
        if palettes.count >= 2 {
            steps += [
                { if !click(palettes[0]) { failures.append("no swatch \(palettes[0])") } },
                { expect("click \(palettes[0])", palettes[0]); key("\t", 48) },
                { expect("tab", palettes[1]); key("\u{F702}", 123) },
                { expect("left", palettes[0]) },
            ]
        }
        if steps.isEmpty { failures.append("no tiles on screen") }
        steps.append {
            log.insert("on screen: \(places.count) places, \(palettes.count) palettes", at: 0)
            for l in log { print("ui-demo: focus \(l)") }
            print(failures.isEmpty ? "ui-demo: tile focus OK" : "ui-demo: tile focus FAILED: " + failures.joined(separator: "; "))
            fflush(stdout)
        }
        for (i, f) in steps.enumerated() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 * Double(i), execute: f) }
    }

    /// `--ui-demo=accessibility` (kb: plans/a11y-canvas-controls): prints the fractal view's
    /// accessibility tree as AppKit serves it (role, identifier, label, value, frame), checks the
    /// expected elements, the hit test at the cruise icon, AXPress on the cruise icon (the level
    /// switches) and on the cockpit's help badge (its popover opens), and that the view's window
    /// observers go when it leaves its window and do not pile up over 20 round trips (review I1).
    /// Ends with "ui-demo: accessibility OK" or "... FAILED: reasons".
    @MainActor
    static func accessibilityCheck(window: NSWindow, model: ExplorerModel) {
        var failures: [String] = []
        guard let root = window.contentView, let view = findFractalView(root) as? FractalNSView else {
            print("ui-demo: accessibility FAILED: no fractal view")
            return
        }
        let children = (view.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityElement }
        print("ui-demo: a11y view role=\(view.accessibilityRole()?.rawValue ?? "none") label=\"\(view.accessibilityLabel() ?? "")\" children=\(children.count)")
        for e in children {
            let value = e.accessibilityValue().map { "\($0)" } ?? ""
            let f = e.accessibilityFrame()
            print("ui-demo: a11y \(e.accessibilityRole()?.rawValue ?? "?") id=\(e.accessibilityIdentifier() ?? "") "
                  + "label=\"\(e.accessibilityLabel() ?? "")\" value=\"\(value)\" selected=\(e.isAccessibilitySelected()) "
                  + "frame=\(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height))")
        }
        func element(_ id: String) -> NSAccessibilityElement? { children.first { $0.accessibilityIdentifier() == id } }
        for id in ["fractal", "compass", "map-0", "map-1", "julia", "cosmic", "pi", "cockpit-manual", "cockpit-cruise",
                   "cockpit-autopilot", "cockpit-journey", "cockpit-lane", "help-cockpit", "help-mini-map"]
        where element(id) == nil {
            failures.append("no \(id)")
        }
        if element("cockpit-manual")?.isAccessibilitySelected() != true { failures.append("manual not selected") }
        if let v = element("fractal")?.accessibilityValue() as? String, !v.hasPrefix("zoom ") || !v.contains("turned 35°") {
            failures.append("canvas value \(v)")
        }
        if (element("compass")?.accessibilityValue() as? String) != "turned 35° counter-clockwise" { failures.append("compass value") }
        if !((element("map-0")?.accessibilityValue() as? String) ?? "").hasPrefix("whole set, level 1 of 2") { failures.append("map-0 value") }
        // The hit test at the cruise icon's centre (screen points) is the cruise element; at the
        // canvas's middle, the canvas.
        if let cruise = element("cockpit-cruise") {
            let f = cruise.accessibilityFrame()
            let hit = view.accessibilityHitTest(NSPoint(x: f.midX, y: f.midY)) as? NSAccessibilityElement
            if hit?.accessibilityIdentifier() != "cockpit-cruise" { failures.append("hit test at cruise: \(hit?.accessibilityIdentifier() ?? "nil")") }
        }
        let mid = NSAccessibility.screenRect(fromView: view, rect: NSRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0))
        if (view.accessibilityHitTest(mid.origin) as? NSAccessibilityElement)?.accessibilityIdentifier() != "fractal" {
            failures.append("hit test at the middle is not the canvas")
        }
        // AXPress: cruise, then (a second later) the cockpit's help badge.
        let pressed = element("cockpit-cruise")?.accessibilityPerformPress() ?? false
        if !pressed { failures.append("cruise press not taken") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            model.refreshStats()
            if model.drivingLevel != .cruise { failures.append("level after the cruise press: \(model.drivingLevel)") }
            view.refreshAccessibility()
            let cruise = (view.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityElement }
                .first { $0.accessibilityIdentifier() == "cockpit-cruise" }
            print("ui-demo: a11y after press: cruise selected=\(cruise?.isAccessibilitySelected() ?? false) value=\"\(cruise?.accessibilityValue() ?? "")\"")
            if cruise?.isAccessibilitySelected() != true { failures.append("cruise not selected after the press") }
            _ = element("cockpit-manual")?.accessibilityPerformPress()
            if element("help-cockpit")?.accessibilityPerformPress() != true || model.canvasHelp?.topic != .cockpit {
                failures.append("help badge press: popover \(model.canvasHelp?.topic.rawValue ?? "none")")
            }
            model.canvasHelp = nil
            // Review I1: observers while in a window, none once out of it, no pile-up.
            let attached = view.windowObserverCount
            var detached = -1
            if let parent = view.superview {
                for _ in 0..<20 {
                    view.removeFromSuperview()
                    detached = max(detached, view.windowObserverCount)
                    parent.addSubview(view)
                }
            }
            let reattached = view.windowObserverCount
            print("ui-demo: observers attached=\(attached) detached=\(detached) after 20 round trips=\(reattached)")
            if attached == 0 || detached != 0 || reattached != attached { failures.append("observers \(attached)/\(detached)/\(reattached)") }
            print("ui-demo: accessibility " + (failures.isEmpty ? "OK" : "FAILED: " + failures.joined(separator: "; ")))
            fflush(stdout)
        }
    }

    /// `--ui-demo=interior-cycle`: switches the interior colouring as the control center's picker
    /// does (bubbles, period, angle, distance, flat; the view stays) and captures each once the
    /// view settled (`window-interior-cycle-<mode>.png`); prints how long each took to settle.
    @MainActor
    static func runInteriorCycle(_ model: ExplorerModel, explorer: Explorer) {
        let modes: [InteriorColoring] = [.bubbles, .period, .angle, .distance, .flat]
        var index = 0
        var entered = Date()
        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { timer in
            MainActor.assumeIsolated {
                model.refreshStats()
                guard let w = NSApplication.shared.windows.first(where: { $0.isVisible && $0.contentView != nil
                    && !String(describing: type(of: $0)).contains("Popover") }) else { return }
                let t = Date().timeIntervalSince(entered)
                // At least 2 s: the stats are polled, the first ones after a switch are old.
                guard t > 2, model.stats?.settled == true || t > 20 else { return }
                let mode = modes[index]
                capture(window: w, explorer: explorer, scene: "interior-cycle-\(mode.rawValue)")
                let settled = model.stats?.settled == true
                print("interior-cycle: \(mode.rawValue) settled \(settled) after \(String(format: "%.1f", t)) s")
                fflush(stdout)
                index += 1
                if index == modes.count {
                    timer.invalidate()
                    print("ui-demo: interior-cycle done")
                    fflush(stdout)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { exit(0) }
                    return
                }
                model.interiorColoring = modes[index]
                entered = Date()
            }
        }
    }
}
#endif
