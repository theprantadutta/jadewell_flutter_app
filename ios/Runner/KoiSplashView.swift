import CoreText
import Flutter
import UIKit

/// The animated splash, laid over Flutter's view while Flutter starts.
///
/// It opens on LaunchScreen.storyboard's frame (flat water, blossom in the
/// middle), plays the pond in, idles gently, and fades out over Flutter's
/// first frame, which paints this scene's still pose. It never takes a touch,
/// and `maxWait` removes it even if Flutter never reports a frame.
///
/// Coordinates are the design's own 390 x 824 canvas. Keep them in step with
/// SplashLayout (lib/ui/screens/splash/splash_screen.dart) and KoiScene.kt.
final class KoiSplashView: UIView {
  private static let middle: CGFloat = 436.5
  private static let canvas = CGSize(width: 390, height: 824)
  private static let bloomY: CGFloat = 229
  private static let bloomScale: CGFloat = 66.0 / 78.0
  private static let launchScale: CGFloat = 1.62
  private static let wordX: CGFloat = 195.25
  private static let wordBaseline: CGFloat = 321
  private static let artTop: CGFloat = 385

  private static let arrived: CFTimeInterval = 0.64
  private static let fade: TimeInterval = 0.22
  private static let maxWait: TimeInterval = 8

  private let night: Bool
  private let still = UIAccessibility.isReduceMotionEnabled

  private let water = CAGradientLayer()
  /// Everything but the blossom, in design units.
  private let stage = CALayer()
  private let bloom = CALayer()
  /// Layers that idle around their identity transform.
  private var idlers: [CALayer] = []

  private var startedAt: CFTimeInterval?
  private var isReady = false
  private var isLeaving = false

  override init(frame: CGRect) {
    night = UIScreen.main.traitCollection.userInterfaceStyle == .dark
    super.init(frame: frame)
    isUserInteractionEnabled = false
    accessibilityElementsHidden = true
    backgroundColor = night ? color(0x154145) : color(0xE8F8F0)
    buildWater()
    buildStage()
    buildBloom()
    place()
  }

  required init?(coder: NSCoder) {
    fatalError("KoiSplashView is created in code")
  }

  // MARK: - Life cycle

  override func layoutSubviews() {
    super.layoutSubviews()
    place()
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    guard window != nil, startedAt == nil else { return }
    startedAt = CACurrentMediaTime()
    if !still { play() }
    DispatchQueue.main.asyncAfter(deadline: .now() + KoiSplashView.maxWait) { [weak self] in
      self?.leave()
    }
  }

  /// Flutter has drawn its first frame: leave as soon as the scene has arrived.
  func flutterReady() {
    guard !isReady else { return }
    isReady = true
    if still {
      // Reduced motion: a cut to the same still picture in Flutter.
      removeFromSuperview()
      return
    }
    let shown = CACurrentMediaTime() - (startedAt ?? 0)
    let wait = max(0, KoiSplashView.arrived - shown)
    DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
      self?.leave()
    }
  }

  // First: the koi and ripples settle to rest. Driver: Flutter's first frame.
  // Ending: this view is gone and the same still scene is Flutter's.
  private func leave() {
    guard !isLeaving else { return }
    isLeaving = true
    for layer in idlers {
      let now = layer.presentation()?.transform ?? CATransform3DIdentity
      layer.removeAnimation(forKey: "idle")
      let settle = CABasicAnimation(keyPath: "transform")
      settle.fromValue = NSValue(caTransform3D: now)
      settle.toValue = NSValue(caTransform3D: CATransform3DIdentity)
      settle.duration = 0.16
      settle.timingFunction = CAMediaTimingFunction(name: .easeOut)
      layer.add(settle, forKey: "settle")
    }
    UIView.animate(
      withDuration: KoiSplashView.fade,
      delay: 0,
      options: [.curveEaseInOut],
      animations: { self.alpha = 0 },
      completion: { _ in self.removeFromSuperview() }
    )
  }

  // MARK: - Layout

  private var unit: CGFloat {
    min(bounds.width / KoiSplashView.canvas.width, bounds.height / KoiSplashView.canvas.height)
  }

  private var anchor: CGPoint {
    CGPoint(x: bounds.width / 2, y: bounds.height * KoiSplashView.middle / KoiSplashView.canvas.height)
  }

  private var seat: CGPoint {
    CGPoint(x: anchor.x, y: anchor.y + (KoiSplashView.bloomY - KoiSplashView.middle) * unit)
  }

  private func place() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    water.frame = bounds
    stage.position = anchor
    stage.transform = CATransform3DMakeScale(unit, unit, 1)
    bloom.position = seat
    let s = KoiSplashView.bloomScale * unit
    bloom.transform = CATransform3DMakeScale(s, s, 1)
    CATransaction.commit()
  }

  // MARK: - Drawing

  private func buildWater() {
    if night {
      // CSS radial-gradient(ellipse at 60% 46%, #17464a, #09272f 76%), farthest corner.
      water.type = .radial
      water.colors = [color(0x17464A).cgColor, color(0x09272F).cgColor]
      water.locations = [0, 0.76]
      water.startPoint = CGPoint(x: 0.6, y: 0.46)
      water.endPoint = CGPoint(x: 0.6 + 0.6 * 1.41421, y: 0.46 + 0.54 * 1.41421)
    } else {
      water.colors = [color(0xCDF2E7).cgColor, color(0xEDF9F2).cgColor, color(0xC2E9E2).cgColor]
      water.locations = [0, 0.6, 1]
      water.startPoint = CGPoint(x: 0.5, y: 0)
      water.endPoint = CGPoint(x: 0.5, y: 1)
    }
    layer.addSublayer(water)
  }

  private var rings: [CALayer] = []
  private var bigKoi = CALayer()
  private var smallKoi = CALayer()
  private var pads: [(layer: CALayer, side: CGFloat)] = []
  private let lotus = CALayer()
  private var word: CALayer?

  private func buildStage() {
    // A zero-size layer whose origin is the design's (195, 436.5).
    layer.addSublayer(stage)
    let art = CALayer()
    art.position = CGPoint(x: -195, y: KoiSplashView.artTop - KoiSplashView.middle)

    for j in 0..<6 {
      let rx = CGFloat(55 + 41 * j)
      let ry = CGFloat(28 + 21 * j)
      let shape = CAShapeLayer()
      shape.path = UIBezierPath(ovalIn: CGRect(x: -rx, y: -ry, width: 2 * rx, height: 2 * ry)).cgPath
      shape.fillColor = nil
      shape.lineWidth = 2
      shape.strokeColor = UIColor(white: 1, alpha: night ? 0.1 : 0.6).cgColor
      let ring = CALayer()
      ring.position = CGPoint(x: 195, y: 135)
      ring.addSublayer(shape)
      art.addSublayer(ring)
      rings.append(ring)
      idlers.append(shape)
    }

    bigKoi = makeKoi(at: CGPoint(x: 240, y: 85), heading: -22, scale: 1, into: art)
    smallKoi = makeKoi(at: CGPoint(x: 147, y: 157), heading: 158, scale: 0.82, into: art)

    let padPath = UIBezierPath()
    padPath.move(to: .zero)
    padPath.addArc(
      withCenter: CGPoint(x: -0.087, y: 0.981), radius: 45,
      startAngle: radians(-16.766), endAngle: radians(-348.439), clockwise: false)
    padPath.close()
    let spots: [(CGFloat, CGFloat, CGFloat, UInt32, CGFloat)] = [
      (35, 47, 1, 0x399D84, -1), (75, 81, 0.56, 0x7AC899, -1),
      (351, 180, 1, 0x399D84, 1), (306, 215, 0.6, 0x7AC899, 1),
    ]
    for (x, y, scale, hex, side) in spots {
      let pad = CALayer()
      pad.position = CGPoint(x: x, y: y)
      let leaf = shape(padPath.cgPath, tone(hex))
      leaf.transform = CATransform3DMakeScale(scale, scale, 1)
      pad.addSublayer(leaf)
      art.addSublayer(pad)
      pads.append((pad, side))
    }

    lotus.position = CGPoint(x: 57, y: 56)
    let petal = path("M0 0Q-19-19 0-33Q19-19 0 0")
    for j in 0..<9 {
      let leaf = shape(petal, tone(j % 2 == 1 ? 0xFFD5CE : 0xFFF1EB))
      leaf.transform = turn(CGFloat(40 * j))
      lotus.addSublayer(leaf)
    }
    lotus.addSublayer(dot(at: .zero, radius: 7, tone(0xFFAC56)))
    art.addSublayer(lotus)

    if let glyphs = wordPath() {
      let name = shape(glyphs, night ? color(0xDDFBF2) : color(0x084D50))
      let box = glyphs.boundingBoxOfPath
      name.position = CGPoint(
        x: KoiSplashView.wordX - 195 - box.midX,
        y: KoiSplashView.wordBaseline - KoiSplashView.middle)
      stage.addSublayer(name)
      word = name
    }
    stage.addSublayer(art)
  }

  /// A koi facing `heading` degrees. The returned layer slides along that
  /// heading; its body and fins idle inside it.
  private func makeKoi(at point: CGPoint, heading: CGFloat, scale: CGFloat, into art: CALayer) -> CALayer {
    let frame = CALayer()
    frame.position = point
    frame.transform = CATransform3DScale(turn(heading), scale, scale, 1)
    art.addSublayer(frame)

    let slide = CALayer()
    frame.addSublayer(slide)
    let sway = CALayer()
    slide.addSublayer(sway)
    idlers.append(sway)

    let fin = tone(0x58B5A4)
    let fins: [(String, CGPoint)] = [
      ("M-49 8Q-103-16-115 31Q-113 55-144 53L-123 43L-145 34Q-128 40-121 23Q-109-17-60-13", CGPoint(x: -54, y: -1)),
      ("M-13-12Q-36-50-51-32L-37-8", CGPoint(x: -25, y: -10)),
      ("M-9 11Q-26 51-46 39L-32 6", CGPoint(x: -20, y: 8)),
    ]
    for (d, pivot) in fins {
      // Drawn around its own pivot, so rotating the layer flaps the fin.
      var shift = CGAffineTransform(translationX: -pivot.x, y: -pivot.y)
      let outline = path(d)
      let part = shape(outline.copy(using: &shift) ?? outline, fin)
      let hinge = CALayer()
      hinge.position = pivot
      hinge.addSublayer(part)
      sway.addSublayer(hinge)
      idlers.append(part)
    }
    sway.addSublayer(shape(path("M-101 7C-28-17-23-40 19-28C59-18 53 22 16 28Q-9 34-49 11Q-66 4-101 7"), tone(0xFFFEF2)))
    sway.addSublayer(
      shape(path("M4-30Q26-29 32-18Q19 12 4 7Q-13 3 4-30M-45-12L-26-22Q-8-13-22 6L-35 17L-50 11Z"), tone(0xFF6944)))
    sway.addSublayer(dot(at: CGPoint(x: 31, y: -12), radius: 3, color(0x073D47)))
    sway.addSublayer(dot(at: CGPoint(x: 31, y: 12), radius: 3, color(0x073D47)))
    return slide
  }

  /// The launch blossom keeps its daylight colours at night, like the icon.
  private func buildBloom() {
    let petal = path("M0 0Q-21-17 0-37Q21-17 0 0")
    for j in 0..<10 {
      let leaf = shape(petal, color(j % 2 == 1 ? 0xFF98A4 : 0xFFC4C9))
      leaf.transform = turn(CGFloat(36 * j))
      bloom.addSublayer(leaf)
    }
    let heart = path("M0 0Q-15-13 0-23Q15-13 0 0")
    for j in 0..<7 {
      let leaf = shape(heart, color(0xFFF0E7))
      leaf.transform = turn(CGFloat(51 * j))
      bloom.addSublayer(leaf)
    }
    bloom.addSublayer(dot(at: .zero, radius: 8, color(0xFFAD48)))
    layer.addSublayer(bloom)
  }

  /// "Jadewell" in the app's own Outfit Bold, as an outline on its baseline.
  private func wordPath() -> CGPath? {
    let key = FlutterDartProject.lookupKey(forAsset: "assets/fonts/Outfit-Bold.ttf")
    guard let file = Bundle.main.path(forResource: key, ofType: nil),
      let data = CGDataProvider(url: URL(fileURLWithPath: file) as CFURL),
      let face = CGFont(data)
    else { return nil }
    let font = CTFontCreateWithGraphicsFont(face, 48, nil, nil)
    let attributes: [NSAttributedString.Key: Any] = [
      NSAttributedString.Key(kCTFontAttributeName as String): font,
      NSAttributedString.Key(kCTKernAttributeName as String): -2,
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Jadewell", attributes: attributes))
    let runs = CTLineGetGlyphRuns(line) as! [CTRun]
    let result = CGMutablePath()
    for run in runs {
      let count = CTRunGetGlyphCount(run)
      var glyphs = [CGGlyph](repeating: 0, count: count)
      var positions = [CGPoint](repeating: .zero, count: count)
      CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
      CTRunGetPositions(run, CFRange(location: 0, length: 0), &positions)
      for i in 0..<count {
        // Font outlines point up; layers point down.
        let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: positions[i].x, ty: 0)
        if let outline = CTFontCreatePathForGlyph(font, glyphs[i], nil) {
          result.addPath(outline, transform: flip)
        }
      }
    }
    return result.isEmpty ? nil : result
  }

  // MARK: - Motion

  // First: the blossom rises; water, ripples (from the centre out), koi, pads
  // and the name follow it.
  // Driver: time since the launch screen.
  // Ending: every part decelerates into the still scene, then only a slow
  // current moves it.
  private func play() {
    let centre = CGPoint(x: bounds.midX, y: bounds.midY)
    arrive(bloom, "position", from: NSValue(cgPoint: centre), delay: 0.04, duration: 0.52)
    arrive(bloom, "transform.scale", from: KoiSplashView.launchScale, delay: 0.04, duration: 0.52)
    arrive(water, "opacity", from: 0, delay: 0, duration: 0.26)

    for (j, ring) in rings.enumerated() {
      let delay = 0.1 + 0.034 * Double(j)
      arrive(ring, "transform.scale", from: 0.78, delay: delay, duration: 0.37)
      arrive(ring, "opacity", from: 0, delay: delay, duration: 0.37)
    }
    for (koi, delay, duration) in [(bigKoi, 0.12, 0.5), (smallKoi, 0.17, 0.47)] {
      arrive(koi, "transform.translation.x", from: -70, delay: delay, duration: duration)
      arrive(koi, "opacity", from: 0, delay: delay, duration: duration * 0.45)
    }
    for pad in pads {
      arrive(pad.layer, "transform.translation.x", from: 30 * pad.side, delay: 0.16, duration: 0.4)
      arrive(pad.layer, "opacity", from: 0, delay: 0.16, duration: 0.4)
    }
    arrive(lotus, "transform.scale", from: 0.4, delay: 0.26, duration: 0.38)
    arrive(lotus, "transform.rotation.z", from: -radians(24), delay: 0.26, duration: 0.38)
    arrive(lotus, "opacity", from: 0, delay: 0.26, duration: 0.24)
    if let word = word {
      arrive(word, "transform.translation.y", from: 10, delay: 0.22, duration: 0.34)
      arrive(word, "opacity", from: 0, delay: 0.22, duration: 0.34)
    }

    // idlers: six rings, then (body, tail, fin, fin) for each koi.
    for (i, layer) in idlers.enumerated() {
      if i < 6 {
        idle(layer, "transform.scale", [1, 1.015, 1, 0.99, 1], period: 2.8, delay: 0.2 * Double(i))
      } else {
        let part = (i - 6) % 4
        let swing: CGFloat = [1.3, 6, 4, -4][part]
        let values = [0, swing, 0, -swing, 0].map { radians($0) }
        idle(layer, "transform.rotation.z", values, period: part == 0 ? 3 : 1.5, delay: i < 10 ? 0 : 0.35)
      }
    }
  }

  private func arrive(_ layer: CALayer, _ keyPath: String, from: Any, delay: CFTimeInterval, duration: CFTimeInterval) {
    let move = CABasicAnimation(keyPath: keyPath)
    move.fromValue = from  // to the layer's own value
    move.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
    move.duration = duration
    move.fillMode = .backwards
    move.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0, 0, 1)
    layer.add(move, forKey: "arrive." + keyPath)
  }

  private func idle(_ layer: CALayer, _ keyPath: String, _ values: [CGFloat], period: CFTimeInterval, delay: CFTimeInterval) {
    let drift = CAKeyframeAnimation(keyPath: keyPath)
    drift.values = values
    drift.calculationMode = .cubic
    drift.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + KoiSplashView.arrived + delay
    drift.duration = period
    drift.repeatCount = .infinity
    layer.add(drift, forKey: "idle")
  }

  // MARK: - Helpers

  private func shape(_ path: CGPath, _ fill: UIColor) -> CAShapeLayer {
    let layer = CAShapeLayer()
    layer.path = path
    layer.fillColor = fill.cgColor
    return layer
  }

  private func dot(at point: CGPoint, radius: CGFloat, _ fill: UIColor) -> CAShapeLayer {
    let box = CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius)
    return shape(UIBezierPath(ovalIn: box).cgPath, fill)
  }

  private func radians(_ degrees: CGFloat) -> CGFloat { degrees * .pi / 180 }

  private func turn(_ degrees: CGFloat) -> CATransform3D {
    CATransform3DMakeRotation(radians(degrees), 0, 0, 1)
  }

  private func color(_ hex: UInt32) -> UIColor {
    UIColor(
      red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
      blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
  }

  /// The artwork's night tone: saturate(.85) brightness(.92), like KoiInks in the theme.
  private func tone(_ hex: UInt32) -> UIColor {
    guard night else { return color(hex) }
    let r = CGFloat((hex >> 16) & 0xFF) / 255
    let g = CGFloat((hex >> 8) & 0xFF) / 255
    let b = CGFloat(hex & 0xFF) / 255
    let grey = 0.213 * r + 0.715 * g + 0.072 * b
    func mix(_ c: CGFloat) -> CGFloat { min(1, max(0, (0.85 * c + 0.15 * grey) * 0.92)) }
    return UIColor(red: mix(r), green: mix(g), blue: mix(b), alpha: 1)
  }

  /// Absolute M, L, Q, C and Z with whole numbers, as the design file writes them.
  private func path(_ d: String) -> CGPath {
    var tokens: [String] = []
    for ch in d {
      if ch.isLetter {
        tokens.append(String(ch))
      } else if ch == "-" || ch == " " {
        tokens.append(ch == "-" ? "-" : "")
      } else if let last = tokens.last, last == "-" || last.isEmpty || Int(last) != nil {
        tokens[tokens.count - 1] = last + String(ch)
      } else {
        tokens.append(String(ch))
      }
    }
    tokens.removeAll { $0.isEmpty }

    let result = CGMutablePath()
    var i = 0
    var command = ""
    func point() -> CGPoint {
      defer { i += 2 }
      guard i + 1 < tokens.count, let x = Double(tokens[i]), let y = Double(tokens[i + 1]) else { return .zero }
      return CGPoint(x: x, y: y)
    }
    while i < tokens.count {
      if Double(tokens[i]) == nil {
        command = tokens[i]
        i += 1
      }
      switch command {
      case "M": result.move(to: point())
      case "L": result.addLine(to: point())
      case "Q":
        let control = point()
        result.addQuadCurve(to: point(), control: control)
      case "C":
        let first = point()
        let second = point()
        result.addCurve(to: point(), control1: first, control2: second)
      case "Z": result.closeSubpath()
      default: return result
      }
    }
    return result
  }
}
