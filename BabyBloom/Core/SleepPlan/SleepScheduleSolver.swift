import Foundation

/// The parent's own nap times: some edges fixed, the rest filled so the day
/// keeps every limit of the age. Pure, like `SleepBasePlan`.
///
/// The points are the nap edges in day order, start 1, end 1, start 2, …;
/// wake and bedtime close the chain and are the schedule's. Every point sits
/// on the 5-minute grid. An answer keeps each window between the shortest
/// and the cap, each nap between the short and the longest nap, and the
/// naps' sum inside the day sleep range of the count.
///
/// Among the answers the one nearest the table's plan at the same count is
/// taken, measured in lengths: a nap's difference weighs twice a window's,
/// so a nap keeps its length unless a fixed time or a limit forces it, and
/// the windows give way.
enum SleepScheduleSolver {
    enum Outcome: Equatable, Sendable {
        /// The 2n points in day order.
        case answer([Int])
        /// No answer with these times; freeing this point is the way to one.
        case free(point: Int)
        /// No answer even with every point free: the day cannot hold the count.
        case countDoesNotFit
    }

    static let grid = 5

    /// The answer, or the one point to free.
    /// - Parameter changed: the point the parent just changed. Without one
    ///   (an age, count, wake or bedtime change) the points are tried in day
    ///   order and the last fixed one is named when no single one solves.
    static func outcome(row: SleepUsualRow?, wakeMinutes: Int, bedtimeMinutes: Int, fixed: [Int?],
                        changed: Int? = nil) -> Outcome {
        guard let row else { return .countDoesNotFit }
        let solve = { (points: [Int?]) in
            answer(row: row, wakeMinutes: wakeMinutes, bedtimeMinutes: bedtimeMinutes, fixed: points)
        }
        if let points = solve(fixed) { return .answer(points) }
        guard solve(fixed.map { _ in nil }) != nil else { return .countDoesNotFit }
        let set = fixed.indices.filter { fixed[$0] != nil }
        let changed = changed.flatMap { fixed.indices.contains($0) && fixed[$0] != nil ? $0 : nil }
        // The nearest other time first, the earlier of two as near.
        let order = changed.map { at in
            set.filter { $0 != at }.sorted { (abs($0 - at), $0) < (abs($1 - at), $1) }
        } ?? set
        for point in order {
            var tried = fixed
            tried[point] = nil
            if solve(tried) != nil { return .free(point: point) }
        }
        return .free(point: changed ?? set.last!)
    }

    /// The nearest answer, or nil when the fixed points leave none. Cached:
    /// every screen of the day lays the same plan many times.
    static func answer(row: SleepUsualRow, wakeMinutes: Int, bedtimeMinutes: Int, fixed: [Int?]) -> [Int]? {
        let key = SolverCache.Key(row: row, wake: wakeMinutes, bedtime: bedtimeMinutes, fixed: fixed)
        return SolverCache.shared.answer(for: key) {
            solve(row: row, wake: wakeMinutes, bedtime: bedtimeMinutes, fixed: fixed)
        }
    }

    /// The lengths the answer is measured against: the table's plan at the
    /// count, its points on the grid.
    static func targets(row: SleepUsualRow, wakeMinutes wake: Int, bedtimeMinutes bedtime: Int,
                        napCount n: Int) -> (windows: [Int], naps: [Int]) {
        let table = SleepBasePlan.make(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime, napCount: n)
        let points = table.naps.flatMap { [nearestGrid($0.start), nearestGrid($0.end)] }
        let chain = [wake] + points + [bedtime]
        let gaps = zip(chain.dropFirst(), chain).map { $0 - $1 }
        return (stride(from: 0, to: gaps.count, by: 2).map { gaps[$0] },
                stride(from: 1, to: gaps.count, by: 2).map { gaps[$0] })
    }

    static func nearestGrid(_ minutes: Int) -> Int { (minutes + grid / 2) / grid * grid }

    // MARK: - The search

    /// A DP over the points: for each point, each grid time and each day
    /// sleep so far, the least cost of the rest of the day. Exact, so a day
    /// with an answer always gets one; a walk forward from wake then takes
    /// the earliest time of equal cost at each point, so the answer is the
    /// same for the same input.
    private static func solve(row: SleepUsualRow, wake: Int, bedtime: Int, fixed: [Int?]) -> [Int]? {
        let points = fixed.count, n = points / 2
        guard n > 0, points % 2 == 0, bedtime > wake,
              let range = row.daySleepRange(napCount: n) else { return nil }
        let g = grid
        let first = (wake / g + 1) * g, last = (bedtime - 1) / g * g
        guard first <= last else { return nil }
        // A fixed time off the grid or outside the day has no answer.
        guard fixed.allSatisfy({ $0 == nil || ($0! % g == 0 && $0! >= first && $0! <= last) }) else { return nil }
        let times = (last - first) / g + 1
        let sleeps = range.upperBound / g + 1
        // Gaps between two grid points are grid lengths: the limits round inward.
        let window = ((row.shortestWindow + g - 1) / g, row.windowCap / g)
        let nap = ((row.shortNap + g - 1) / g, row.longestNap / g)
        guard window.0 <= window.1, nap.0 <= nap.1 else { return nil }
        let target = targets(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime, napCount: n)
        let infinity = Int.max / 4
        let fixedIndex = fixed.map { $0.map { ($0 - first) / g } }

        /// The day sleep a point can carry: the naps ended by it, and room
        /// left for the naps after it inside the range.
        func sleepBounds(_ k: Int) -> (Int, Int) {
            let ended = (k + 1) / 2, left = n - ended
            let low = max(ended * nap.0, (range.lowerBound - left * row.longestNap + g - 1) / g, 0)
            let high = min(ended * nap.1, (range.upperBound - left * row.shortNap) / g, sleeps - 1)
            return (low, high)
        }
        func timeBounds(_ k: Int) -> ClosedRange<Int> {
            fixedIndex[k].map { $0...$0 } ?? 0...(times - 1)
        }

        // cost[k][t * sleeps + s]: the least cost from point k at time index
        // t with day sleep s (in grid steps) to bedtime.
        var cost = [[Int]](repeating: [], count: points)
        var tail = [Int](repeating: infinity, count: times * sleeps)
        let (lastLow, lastHigh) = sleepBounds(points - 1)
        if lastLow <= lastHigh {
            for t in timeBounds(points - 1) {
                let gap = bedtime - (first + t * g)
                guard gap >= row.shortestWindow, gap <= row.windowCap else { continue }
                for s in lastLow...lastHigh where range.contains(s * g) {
                    tail[t * sleeps + s] = abs(gap - target.windows[n])
                }
            }
        }
        cost[points - 1] = tail
        // One line of states a gap moves along: a window keeps the day sleep
        // (a row of t), a nap adds its own length to it (a diagonal).
        let longest = max(times, sleeps)
        var line = [Int](repeating: infinity, count: longest)
        var below = [Int](repeating: infinity, count: longest)
        var above = [Int](repeating: infinity, count: longest)
        var queue = [Int](repeating: 0, count: longest)
        for k in stride(from: points - 2, through: 0, by: -1) {
            var layer = [Int](repeating: infinity, count: times * sleeps)
            let toNap = (k + 1) % 2 == 1
            let steps = toNap ? nap : window
            let weight = toNap ? 2 : 1
            let aim = toNap ? target.naps[(k + 1) / 2] : target.windows[(k + 1) / 2]
            let (low, high) = sleepBounds(k)
            let span = timeBounds(k)
            guard low <= high else { cost[k] = layer; continue }
            // The cost of a gap is |length - aim|: below the aim it falls by
            // the step, above it rises, so each side is a sliding minimum of
            // the next layer tilted by the step.
            let split = aim / g
            let under = (steps.0, min(steps.1, split)), over = (max(steps.0, split + 1), steps.1)
            let slope = weight * g
            cost[k + 1].withUnsafeBufferPointer { next in
                layer.withUnsafeMutableBufferPointer { out in
                    line.withUnsafeMutableBufferPointer { line in
                        below.withUnsafeMutableBufferPointer { below in
                            above.withUnsafeMutableBufferPointer { above in
                                queue.withUnsafeMutableBufferPointer { queue in
                                    /// A line from (t0, s0), `count` long, moving s by `ds` per step of t.
                                    func run(t0: Int, s0: Int, ds: Int, count: Int) {
                                        var any = false
                                        for p in 0..<count {
                                            let v = next[(t0 + p) * sleeps + s0 + ds * p]
                                            line[p] = v
                                            if v != infinity { any = true }
                                        }
                                        guard any else { return }
                                        slidingMin(line, count, tilt: -slope, lo: under.0, hi: under.1,
                                                   into: below, queue: queue, infinity: infinity)
                                        slidingMin(line, count, tilt: slope, lo: over.0, hi: over.1,
                                                   into: above, queue: queue, infinity: infinity)
                                        for p in 0..<count {
                                            let t = t0 + p, s = s0 + ds * p
                                            guard span.contains(t), s >= low, s <= high else { continue }
                                            var best = infinity
                                            if below[p] != infinity { best = below[p] + slope * p + weight * aim }
                                            if above[p] != infinity { best = min(best, above[p] - slope * p - weight * aim) }
                                            out[t * sleeps + s] = best
                                        }
                                    }
                                    if toNap {
                                        // Diagonals s - t = d that reach a day sleep in low...high.
                                        for d in (low - (times - 1))...high {
                                            let t0 = max(0, -d), t1 = min(times - 1, sleeps - 1 - d)
                                            if t0 <= t1 { run(t0: t0, s0: t0 + d, ds: 1, count: t1 - t0 + 1) }
                                        }
                                    } else {
                                        for s in low...high { run(t0: 0, s0: s, ds: 0, count: times) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            cost[k] = layer
        }

        // The first point after wake's window, then forward.
        var best = infinity, at = -1
        for t in timeBounds(0) {
            let gap = first + t * g - wake
            guard gap >= row.shortestWindow, gap <= row.windowCap else { continue }
            let rest = cost[0][t * sleeps]
            if rest == infinity { continue }
            let total = rest + abs(gap - target.windows[0])
            if total < best { (best, at) = (total, t) }
        }
        guard at >= 0 else { return nil }
        var path = [at], sleep = 0
        for k in 0..<(points - 1) {
            let toNap = (k + 1) % 2 == 1
            let steps = toNap ? nap : window
            let weight = toNap ? 2 : 1
            let aim = toNap ? target.naps[(k + 1) / 2] : target.windows[(k + 1) / 2]
            let here = cost[k][path[k] * sleeps + sleep]
            var found = false
            for step in steps.0...steps.1 {
                let t2 = path[k] + step, s2 = toNap ? sleep + step : sleep
                guard t2 < times, s2 < sleeps else { break }
                let rest = cost[k + 1][t2 * sleeps + s2]
                if rest != infinity, rest + weight * abs(step * g - aim) == here {
                    path.append(t2)
                    sleep = s2
                    found = true
                    break
                }
            }
            guard found else { return nil }
        }
        return path.map { first + $0 * g }
    }

    /// out[p] = the least of values[q] + tilt * q over q in p + lo ... p + hi
    /// (inside the line), or infinity: a deque of the candidates, oldest in
    /// front, walked from the line's end so the window slides left.
    private static func slidingMin(_ values: UnsafeMutableBufferPointer<Int>, _ count: Int, tilt: Int,
                                   lo: Int, hi: Int, into out: UnsafeMutableBufferPointer<Int>,
                                   queue: UnsafeMutableBufferPointer<Int>, infinity: Int) {
        guard lo <= hi else {
            for p in 0..<count { out[p] = infinity }
            return
        }
        var head = 0, end = 0
        var added = count  // the lowest q pushed so far
        for p in stride(from: count - 1, through: 0, by: -1) {
            let left = p + lo
            while added > left, added > 0 {
                added -= 1
                let q = added
                guard q < count, values[q] != infinity else { continue }
                let v = values[q] + tilt * q
                while end > head, values[queue[end - 1]] + tilt * queue[end - 1] >= v { end -= 1 }
                queue[end] = q
                end += 1
            }
            while end > head, queue[head] > p + hi { head += 1 }
            out[p] = end > head && left < count ? values[queue[head]] + tilt * queue[head] : infinity
        }
    }
}

/// The answers read in this process. The key is everything an answer is
/// read from.
private final class SolverCache: @unchecked Sendable {
    static let shared = SolverCache()
    static let capacity = 32

    struct Key: Hashable {
        let row: SleepUsualRow
        let wake: Int
        let bedtime: Int
        let fixed: [Int?]
    }

    private let lock = NSLock()
    /// Guarded by `lock`; the newest last.
    private var entries: [(key: Key, answer: [Int]?)] = []

    func answer(for key: Key, read: () -> [Int]?) -> [Int]? {
        let hit: [Int]?? = lock.withLock {
            guard let index = entries.firstIndex(where: { $0.key == key }) else { return nil }
            let entry = entries.remove(at: index)
            entries.append(entry)
            return .some(entry.answer)
        }
        if let hit { return hit }
        let answer = read()
        lock.withLock {
            entries.removeAll { $0.key == key }
            entries.append((key, answer))
            if entries.count > Self.capacity { entries.removeFirst(entries.count - Self.capacity) }
        }
        return answer
    }
}
