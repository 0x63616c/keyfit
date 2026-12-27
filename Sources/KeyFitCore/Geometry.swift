import Foundation

public struct Point2D: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Point2D(x: 0, y: 0)

    public func distance(to other: Point2D) -> Double {
        let dx = x - other.x
        let dy = y - other.y
        return (dx * dx + dy * dy).squareRoot()
    }

    public static func + (lhs: Point2D, rhs: Point2D) -> Point2D {
        Point2D(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    public static func - (lhs: Point2D, rhs: Point2D) -> Point2D {
        Point2D(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    public static func * (lhs: Point2D, rhs: Double) -> Point2D {
        Point2D(x: lhs.x * rhs, y: lhs.y * rhs)
    }
}

public struct Rect2D: Codable, Equatable, Hashable, Sendable {
    public var minX: Double
    public var minY: Double
    public var maxX: Double
    public var maxY: Double

    public var width: Double { max(0, maxX - minX) }
    public var height: Double { max(0, maxY - minY) }
    public var midX: Double { (minX + maxX) * 0.5 }
    public var midY: Double { (minY + maxY) * 0.5 }
    public var center: Point2D { Point2D(x: midX, y: midY) }

    public init(minX: Double, minY: Double, maxX: Double, maxY: Double) {
        self.minX = minX
        self.minY = minY
        self.maxX = maxX
        self.maxY = maxY
    }
}

public struct Polygon2D: Codable, Equatable, Hashable, Sendable {
    public var vertices: [Point2D]

    public init(vertices: [Point2D]) {
        self.vertices = vertices
    }

    public var boundingBox: Rect2D {
        guard let first = vertices.first else {
            return Rect2D(minX: 0, minY: 0, maxX: 0, maxY: 0)
        }
        var minX = first.x
        var maxX = first.x
        var minY = first.y
        var maxY = first.y
        for v in vertices.dropFirst() {
            minX = min(minX, v.x)
            maxX = max(maxX, v.x)
            minY = min(minY, v.y)
            maxY = max(maxY, v.y)
        }
        return Rect2D(minX: minX, minY: minY, maxX: maxX, maxY: maxY)
    }

    public var centroid: Point2D {
        guard !vertices.isEmpty else { return .zero }
        var sx = 0.0
        var sy = 0.0
        for v in vertices {
            sx += v.x
            sy += v.y
        }
        let inv = 1.0 / Double(vertices.count)
        return Point2D(x: sx * inv, y: sy * inv)
    }

    /// Signed shoelace area (positive for clockwise in y-down screen coordinates).
    public var signedArea: Double {
        guard vertices.count >= 3 else { return 0 }
        var sum = 0.0
        for i in 0..<vertices.count {
            let a = vertices[i]
            let b = vertices[(i + 1) % vertices.count]
            sum += (a.x * b.y - b.x * a.y)
        }
        return sum * 0.5
    }

    public var area: Double {
        abs(signedArea)
    }

    public func contains(_ point: Point2D) -> Bool {
        guard vertices.count >= 3 else { return false }
        let box = boundingBox
        if point.x < box.minX - 1e-9 || point.x > box.maxX + 1e-9 ||
            point.y < box.minY - 1e-9 || point.y > box.maxY + 1e-9 {
            return false
        }
        var inside = false
        var j = vertices.count - 1
        for i in 0..<vertices.count {
            let pi = vertices[i]
            let pj = vertices[j]
            let intersects = ((pi.y > point.y) != (pj.y > point.y)) &&
                (point.x < (pj.x - pi.x) * (point.y - pi.y) / ((pj.y - pi.y) == 0 ? 1e-12 : (pj.y - pi.y)) + pi.x)
            if intersects {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    /// Insets a convex polygon uniformly inward along each edge normal.
    /// Falls back gracefully toward the centroid if the inset exceeds the polygon's half-width.
    public func inset(by amount: Double) -> Polygon2D {
        guard vertices.count >= 3, amount > 0 else { return self }
        let n = vertices.count
        let cwSign: Double = signedArea >= 0 ? 1.0 : -1.0

        var shiftedLines: [(Point2D, Point2D)] = []
        shiftedLines.reserveCapacity(n)

        for i in 0..<n {
            let a = vertices[i]
            let b = vertices[(i + 1) % n]
            let dx = b.x - a.x
            let dy = b.y - a.y
            let len = (dx * dx + dy * dy).squareRoot()
            guard len > 1e-9 else {
                shiftedLines.append((a, b))
                continue
            }
            // In y-down coordinates, clockwise polygon has inward normal (-dy, dx) / len
            let nx = (-dy / len) * cwSign
            let ny = (dx / len) * cwSign
            let shift = Point2D(x: nx * amount, y: ny * amount)
            shiftedLines.append((a + shift, b + shift))
        }

        var result: [Point2D] = []
        result.reserveCapacity(n)
        for i in 0..<n {
            let prev = shiftedLines[(i + n - 1) % n]
            let curr = shiftedLines[i]
            if let inter = Self.lineIntersection(prev.0, prev.1, curr.0, curr.1) {
                result.append(inter)
            } else {
                result.append(curr.0)
            }
        }

        let insetPoly = Polygon2D(vertices: result)
        // Guard against self-inversion on extreme insets
        if insetPoly.area <= 1e-6 || (insetPoly.signedArea * signedArea) <= 0 {
            let c = centroid
            let shrunk = vertices.map { v in
                Point2D(x: c.x + (v.x - c.x) * 0.75, y: c.y + (v.y - c.y) * 0.75)
            }
            return Polygon2D(vertices: shrunk)
        }
        return insetPoly
    }

    /// Insets a convex polygon inward with independent horizontal and vertical amounts, so the
    /// gutter between side-by-side keys can differ from the gutter between rows (native iOS uses
    /// ~6 pt horizontally and ~11 pt vertically).
    public func inset(horizontal: Double, vertical: Double) -> Polygon2D {
        guard vertices.count >= 3, horizontal > 0 || vertical > 0 else { return self }
        if abs(horizontal - vertical) < 1e-9 { return inset(by: horizontal) }
        let n = vertices.count
        let cwSign: Double = signedArea >= 0 ? 1.0 : -1.0

        var shiftedLines: [(Point2D, Point2D)] = []
        shiftedLines.reserveCapacity(n)

        for i in 0..<n {
            let a = vertices[i]
            let b = vertices[(i + 1) % n]
            let dx = b.x - a.x
            let dy = b.y - a.y
            let len = (dx * dx + dy * dy).squareRoot()
            guard len > 1e-9 else {
                shiftedLines.append((a, b))
                continue
            }
            let nx = (-dy / len) * cwSign
            let ny = (dx / len) * cwSign
            // Move the edge inward by `horizontal` along x and `vertical` along y.
            let shift = Point2D(x: nx * horizontal, y: ny * vertical)
            shiftedLines.append((a + shift, b + shift))
        }

        var result: [Point2D] = []
        result.reserveCapacity(n)
        for i in 0..<n {
            let prev = shiftedLines[(i + n - 1) % n]
            let curr = shiftedLines[i]
            if let inter = Self.lineIntersection(prev.0, prev.1, curr.0, curr.1) {
                result.append(inter)
            } else {
                result.append(curr.0)
            }
        }

        let insetPoly = Polygon2D(vertices: result)
        if insetPoly.area <= 1e-6 || (insetPoly.signedArea * signedArea) <= 0 {
            let c = centroid
            let shrunk = vertices.map { v in
                Point2D(x: c.x + (v.x - c.x) * 0.75, y: c.y + (v.y - c.y) * 0.75)
            }
            return Polygon2D(vertices: shrunk)
        }
        return insetPoly
    }

    public func scaled(width: Double, height: Double, offsetX: Double = 0, offsetY: Double = 0) -> Polygon2D {
        Polygon2D(vertices: vertices.map {
            Point2D(x: $0.x * width + offsetX, y: $0.y * height + offsetY)
        })
    }

    public func distanceSquared(to point: Point2D) -> Double {
        if contains(point) { return 0 }
        guard vertices.count >= 2 else { return .infinity }
        var best = Double.infinity
        for i in 0..<vertices.count {
            let a = vertices[i]
            let b = vertices[(i + 1) % vertices.count]
            let d2 = Self.pointToSegmentDistanceSquared(point, a, b)
            if d2 < best { best = d2 }
        }
        return best
    }

    private static func pointToSegmentDistanceSquared(_ p: Point2D, _ a: Point2D, _ b: Point2D) -> Double {
        let abx = b.x - a.x
        let aby = b.y - a.y
        let len2 = abx * abx + aby * aby
        if len2 < 1e-12 {
            let dx = p.x - a.x
            let dy = p.y - a.y
            return dx * dx + dy * dy
        }
        let t = max(0, min(1, ((p.x - a.x) * abx + (p.y - a.y) * aby) / len2))
        let projX = a.x + t * abx
        let projY = a.y + t * aby
        let dx = p.x - projX
        let dy = p.y - projY
        return dx * dx + dy * dy
    }

    private static func lineIntersection(_ p1: Point2D, _ p2: Point2D, _ p3: Point2D, _ p4: Point2D) -> Point2D? {
        let d1x = p2.x - p1.x
        let d1y = p2.y - p1.y
        let d2x = p4.x - p3.x
        let d2y = p4.y - p3.y
        let denom = d1x * d2y - d1y * d2x
        guard abs(denom) > 1e-10 else { return nil }
        let t = ((p3.x - p1.x) * d2y - (p3.y - p1.y) * d2x) / denom
        return Point2D(x: p1.x + t * d1x, y: p1.y + t * d1y)
    }
}
