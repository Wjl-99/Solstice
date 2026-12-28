import SwiftUI

/// Unified four-season tactile border & particle feedback for Solstice desktop widgets
/// and Desktop Shelf file cards. Idle cost is zero: the TimelineView pauses automatically
/// once hover/interaction fades out.
struct SeasonalInteractionBorderModifier: ViewModifier {
    let season: AtmosphereState.Season
    let enabled: Bool
    let cornerRadius: CGFloat
    let isDarkBackdrop: Bool
    let isHovered: Bool
    let isPressed: Bool

    @ViewState private var interactionStart: Date = .distantPast
    @ViewState private var interactionEnd: Date = .distantPast
    @ViewState private var wasActive: Bool = false
    @ViewState private var coolingDown: Bool = false

    private var active: Bool { enabled && (isHovered || isPressed) }
    private var shouldAnimate: Bool { enabled && (active || coolingDown) }

    func body(content: Content) -> some View {
        content
            .overlay {
                if enabled {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !shouldAnimate)) { context in
                        let now = context.date
                        let intensity = currentIntensity(at: now)
                        if intensity > 0.005 {
                            Canvas { graphics, size in
                                drawEffect(
                                    in: &graphics,
                                    size: size,
                                    time: now.timeIntervalSinceReferenceDate,
                                    intensity: intensity
                                )
                            }
                            .allowsHitTesting(false)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .allowsHitTesting(false)
                }
            }
            .onChange(of: active) { isNowActive in
                let now = Date()
                if isNowActive {
                    interactionStart = now
                    coolingDown = false
                    wasActive = true
                } else if wasActive {
                    interactionEnd = now
                    coolingDown = true
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(720))
                        if !active {
                            coolingDown = false
                        }
                    }
                }
            }
    }

    private func currentIntensity(at date: Date) -> Double {
        if active {
            let elapsed = max(0, date.timeIntervalSince(interactionStart))
            let t = min(1.0, elapsed / 0.38)
            let smooth = t * t * (3.0 - 2.0 * t)
            return isPressed ? min(1.0, smooth * 1.15) : smooth
        }
        guard coolingDown else { return 0 }
        let elapsed = max(0, date.timeIntervalSince(interactionEnd))
        let t = min(1.0, elapsed / 0.65)
        let ease = 1.0 - t * t * (3.0 - 2.0 * t)
        return max(0, ease)
    }

    private func drawEffect(in ctx: inout GraphicsContext, size: CGSize, time: Double, intensity: Double) {
        let rect = CGRect(origin: .zero, size: size)
        let insetRect = rect.insetBy(dx: 0.75, dy: 0.75)
        let borderPath = Path(roundedRect: insetRect, cornerRadius: max(2, cornerRadius - 0.5), style: .continuous)

        switch season {
        case .winter:
            drawWinterFrost(in: &ctx, rect: rect, borderPath: borderPath, time: time, intensity: intensity)
        case .spring:
            drawSpringBloom(in: &ctx, rect: rect, borderPath: borderPath, time: time, intensity: intensity)
        case .summer:
            drawSummerGlow(in: &ctx, rect: rect, borderPath: borderPath, time: time, intensity: intensity)
        case .autumn:
            drawAutumnDrift(in: &ctx, rect: rect, borderPath: borderPath, time: time, intensity: intensity)
        }
    }

    // MARK: - Winter Frost (Translucent ice crystals creeping inward from edges + cold-white sheen)
    private func drawWinterFrost(
        in ctx: inout GraphicsContext,
        rect: CGRect,
        borderPath: Path,
        time: Double,
        intensity: Double
    ) {
        let frostBright = isDarkBackdrop
            ? Color(red: 0.90, green: 0.96, blue: 1.00)
            : Color(red: 0.96, green: 0.99, blue: 1.00)
        let frostIce = isDarkBackdrop
            ? Color(red: 0.68, green: 0.84, blue: 0.98)
            : Color(red: 0.56, green: 0.75, blue: 0.92)

        // Subtle frosted rim veil along perimeter
        let sheenPhase = 0.5 + 0.5 * sin(time * 1.4)
        let rimGradient = Gradient(colors: [
            frostBright.opacity(0.68 * intensity),
            frostIce.opacity(0.32 * intensity),
            frostBright.opacity((0.45 + 0.35 * sheenPhase) * intensity),
            frostIce.opacity(0.28 * intensity)
        ])
        ctx.stroke(
            borderPath,
            with: .linearGradient(
                rimGradient,
                startPoint: CGPoint(x: 0, y: 0),
                endPoint: CGPoint(x: rect.width, y: rect.height)
            ),
            lineWidth: 1.5
        )

        // Soft inner icy halo
        ctx.stroke(
            borderPath,
            with: .color(frostIce.opacity(0.22 * intensity)),
            lineWidth: 4.5
        )

        // Crystalline frost dendrites growing inward from all 4 corners and mid-edges
        let corners: [(CGPoint, Double)] = [
            (CGPoint(x: 3, y: 3), Double.pi * 0.25),
            (CGPoint(x: rect.width - 3, y: 3), Double.pi * 0.75),
            (CGPoint(x: rect.width - 3, y: rect.height - 3), Double.pi * 1.25),
            (CGPoint(x: 3, y: rect.height - 3), Double.pi * 1.75)
        ]

        let maxReach = min(26.0, min(rect.width, rect.height) * 0.26) * intensity
        for (idx, (origin, baseAngle)) in corners.enumerated() {
            for ray in -1...1 {
                let angle = baseAngle + Double(ray) * 0.34
                let reach = maxReach * (ray == 0 ? 1.0 : 0.72)
                var crystal = Path()
                let tip = CGPoint(
                    x: origin.x + CGFloat(cos(angle) * reach),
                    y: origin.y + CGFloat(sin(angle) * reach)
                )
                crystal.move(to: origin)
                crystal.addLine(to: tip)

                // Fine 60-degree frost fern side-branches
                for step in 1...3 {
                    let frac = Double(step) / 3.6
                    let stemPt = CGPoint(
                        x: origin.x + CGFloat(cos(angle) * reach * frac),
                        y: origin.y + CGFloat(sin(angle) * reach * frac)
                    )
                    let branchLen = reach * (0.34 - Double(step) * 0.06)
                    for sign in [-1.0, 1.0] {
                        let bAngle = angle + sign * 0.92
                        crystal.move(to: stemPt)
                        crystal.addLine(to: CGPoint(
                            x: stemPt.x + CGFloat(cos(bAngle) * branchLen),
                            y: stemPt.y + CGFloat(sin(bAngle) * branchLen)
                        ))
                    }
                }
                let shimmer = 0.72 + 0.28 * sin(time * 2.1 + Double(idx * 3 + ray))
                ctx.stroke(
                    crystal,
                    with: .color(frostBright.opacity(0.46 * intensity * shimmer)),
                    style: StrokeStyle(lineWidth: 0.85, lineCap: .round)
                )
            }
        }

        // Delicate crystalline ice-dust sparkles along the frosted border
        let perimeterAnchors: [CGPoint] = [
            CGPoint(x: rect.width * 0.14, y: 2.5),
            CGPoint(x: rect.width * 0.48, y: 2.2),
            CGPoint(x: rect.width * 0.84, y: 3.0),
            CGPoint(x: rect.width - 2.5, y: rect.height * 0.35),
            CGPoint(x: rect.width * 0.76, y: rect.height - 2.5),
            CGPoint(x: rect.width * 0.24, y: rect.height - 2.8),
            CGPoint(x: 2.5, y: rect.height * 0.62)
        ]
        for (i, pt) in perimeterAnchors.enumerated() {
            let twinkle = pow(0.5 + 0.5 * sin(time * (2.2 + Double(i) * 0.41) + Double(i) * 1.7), 2.0)
            let radius = CGFloat(1.1 + 1.1 * twinkle) * CGFloat(intensity)
            let dotRect = CGRect(x: pt.x - radius, y: pt.y - radius, width: radius * 2, height: radius * 2)
            ctx.fill(Path(ellipseIn: dotRect), with: .color(frostBright.opacity(0.72 * intensity * twinkle)))
        }
    }

    // MARK: - Spring Bloom (Soft warm blush border + faint drifting blossom petals)
    private func drawSpringBloom(
        in ctx: inout GraphicsContext,
        rect: CGRect,
        borderPath: Path,
        time: Double,
        intensity: Double
    ) {
        let blush = Color(red: 0.99, green: 0.88, blue: 0.89)
        let warmIvory = Color(red: 1.0, green: 0.96, blue: 0.91)
        ctx.stroke(
            borderPath,
            with: .linearGradient(
                Gradient(colors: [blush.opacity(0.55 * intensity), warmIvory.opacity(0.42 * intensity)]),
                startPoint: .zero,
                endPoint: CGPoint(x: rect.width, y: rect.height)
            ),
            lineWidth: 1.25
        )
        ctx.stroke(borderPath, with: .color(blush.opacity(0.16 * intensity)), lineWidth: 3.5)

        for i in 0..<5 {
            let fi = Double(i)
            let phase = (time * 0.34 + fi * 0.21).truncatingRemainder(dividingBy: 1.0)
            let anchorX = i % 2 == 0 ? rect.width * (0.12 + fi * 0.14) : rect.width * (0.88 - fi * 0.10)
            let anchorY = i < 3 ? 4.0 : rect.height - 6.0
            let driftX = anchorX + CGFloat(sin(phase * Double.pi * 2 + fi) * 12.0 * intensity)
            let driftY = anchorY + CGFloat(phase * 14.0 * (i < 3 ? 1 : -1) * intensity)
            let alpha = sin(phase * Double.pi) * 0.58 * intensity
            var petalCtx = ctx
            petalCtx.translateBy(x: driftX, y: driftY)
            petalCtx.rotate(by: .radians(phase * 2.2 + fi))
            let petal = Path(ellipseIn: CGRect(x: -3.2, y: -1.6, width: 6.4, height: 3.2))
            petalCtx.fill(petal, with: .color(blush.opacity(alpha)))
        }
    }

    // MARK: - Summer Fireflies / Sunbeam (Warm amber rim + calm nighttime fireflies)
    private func drawSummerGlow(
        in ctx: inout GraphicsContext,
        rect: CGRect,
        borderPath: Path,
        time: Double,
        intensity: Double
    ) {
        let amber = Color(red: 0.99, green: 0.80, blue: 0.44)
        let gold = Color(red: 1.0, green: 0.92, blue: 0.72)
        ctx.stroke(
            borderPath,
            with: .linearGradient(
                Gradient(colors: [amber.opacity(0.52 * intensity), gold.opacity(0.38 * intensity), amber.opacity(0.45 * intensity)]),
                startPoint: CGPoint(x: 0, y: rect.height),
                endPoint: CGPoint(x: rect.width, y: 0)
            ),
            lineWidth: 1.3
        )
        ctx.stroke(borderPath, with: .color(amber.opacity(0.16 * intensity)), lineWidth: 4.0)

        let fireflyStrength = isDarkBackdrop ? 1.0 : 0.42
        let seeds: [(Double, Double)] = [(0.16, 0.22), (0.84, 0.28), (0.76, 0.82)]
        for (i, (ux, uy)) in seeds.enumerated() {
            let fi = Double(i)
            let pulse = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(time * (1.7 + fi * 0.45) + fi * 2.1), 2.0)
            let x = rect.width * ux + CGFloat(sin(time * 0.7 + fi * 2.0) * 6.0)
            let y = rect.height * uy + CGFloat(cos(time * 0.6 + fi * 1.5) * 4.5)
            let haloR: CGFloat = 5.5
            ctx.fill(
                Path(ellipseIn: CGRect(x: x - haloR, y: y - haloR, width: haloR * 2, height: haloR * 2)),
                with: .color(amber.opacity(0.24 * intensity * pulse * fireflyStrength))
            )
            let coreR: CGFloat = 1.6
            ctx.fill(
                Path(ellipseIn: CGRect(x: x - coreR, y: y - coreR, width: coreR * 2, height: coreR * 2)),
                with: .color(gold.opacity(0.82 * intensity * pulse * fireflyStrength))
            )
        }
    }

    // MARK: - Autumn Drift (Warm terracotta-gold rim + drifting low-saturation leaves)
    private func drawAutumnDrift(
        in ctx: inout GraphicsContext,
        rect: CGRect,
        borderPath: Path,
        time: Double,
        intensity: Double
    ) {
        let terracotta = Color(red: 0.84, green: 0.53, blue: 0.35)
        let warmGold = Color(red: 0.91, green: 0.74, blue: 0.47)
        ctx.stroke(
            borderPath,
            with: .linearGradient(
                Gradient(colors: [warmGold.opacity(0.54 * intensity), terracotta.opacity(0.46 * intensity)]),
                startPoint: .zero,
                endPoint: CGPoint(x: rect.width, y: rect.height)
            ),
            lineWidth: 1.3
        )
        ctx.stroke(borderPath, with: .color(terracotta.opacity(0.14 * intensity)), lineWidth: 3.5)

        for i in 0..<4 {
            let fi = Double(i)
            let phase = (time * 0.28 + fi * 0.27).truncatingRemainder(dividingBy: 1.0)
            let x = (i % 2 == 0 ? 10.0 : rect.width - 10.0) + CGFloat(sin(phase * Double.pi * 2 + fi) * 7.0)
            let y = 6.0 + CGFloat(phase * min(Double(rect.height) - 12.0, 34.0))
            let alpha = sin(phase * Double.pi) * 0.56 * intensity
            var leafCtx = ctx
            leafCtx.translateBy(x: x, y: y)
            leafCtx.rotate(by: .radians(sin(phase * Double.pi * 2) * 0.8 + fi))
            let leaf = Path(ellipseIn: CGRect(x: -3.4, y: -1.5, width: 6.8, height: 3.0))
            leafCtx.fill(leaf, with: .color((i % 2 == 0 ? terracotta : warmGold).opacity(alpha)))
        }
    }
}

extension View {
    func seasonalInteractionBorder(
        season: AtmosphereState.Season,
        enabled: Bool,
        cornerRadius: CGFloat = 14,
        isDarkBackdrop: Bool = true,
        isHovered: Bool,
        isPressed: Bool = false
    ) -> some View {
        modifier(
            SeasonalInteractionBorderModifier(
                season: season,
                enabled: enabled,
                cornerRadius: cornerRadius,
                isDarkBackdrop: isDarkBackdrop,
                isHovered: isHovered,
                isPressed: isPressed
            )
        )
    }
}
