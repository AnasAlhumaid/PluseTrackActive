//
//  PiecewiseLinear.swift
//  PulseTrack
//
//  Product-heuristic interpolation only. These points are not clinically validated.
//

import Foundation

enum PiecewiseLinear {
    /// Linear interpolation between sorted `(x, y)` control points.
    /// Values at or beyond the first/last x use that endpoint's y (plateau).
    static func interpolate(x: Double, points: [(Double, Double)]) -> Double {
        guard x.isFinite, !points.isEmpty else { return .nan }
        let sorted = points.sorted { $0.0 < $1.0 }
        guard let first = sorted.first, let last = sorted.last else { return .nan }
        if x <= first.0 { return first.1 }
        if x >= last.0 { return last.1 }
        for index in 1..<sorted.count {
            let (x0, y0) = sorted[index - 1]
            let (x1, y1) = sorted[index]
            if x <= x1 {
                if x1 == x0 { return y1 }
                let t = (x - x0) / (x1 - x0)
                return y0 + t * (y1 - y0)
            }
        }
        return last.1
    }

    static func clampScore(_ value: Double) -> Double {
        guard value.isFinite else { return .nan }
        return min(100, max(0, value))
    }
}

enum StatsMath {
    static func median(_ values: [Double]) -> Double? {
        let valid = values.filter { $0.isFinite && $0 > 0 }.sorted()
        guard !valid.isEmpty else { return nil }
        let middle = valid.count / 2
        if valid.count.isMultiple(of: 2) {
            return (valid[middle - 1] + valid[middle]) / 2
        }
        return valid[middle]
    }

    static func isValidPositive(_ value: Double) -> Bool {
        value.isFinite && value > 0
    }
}
