// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation

public enum TaskFilter: String, CaseIterable, Sendable {
    case all = "全部", active = "进行中", waiting = "等待", paused = "暂停", failed = "失败"

    public func contains(_ item: DownloadItem) -> Bool {
        switch self {
        case .all: return item.status != .completed
        case .active: return item.status == .running || item.status == .merging
        case .waiting: return item.status == .queued
        case .paused: return item.status == .paused
        case .failed: return item.status == .failed
        }
    }
}

/// Presentation only. Never changes the engine queue or mutates archived tasks.
public enum TaskOrder: String, CaseIterable, Sendable {
    case added = "添加时间", finished = "完成时间", name = "文件名称"
    case bytes = "文件大小", speed = "下载速度", status = "任务状态"

    public func select(_ items: [DownloadItem], completed: Bool, filter: TaskFilter, ascending: Bool) -> [DownloadItem] {
        let result = items.filter { completed ? $0.status == .completed : filter.contains($0) }
        return result.sorted { a, b in
            let comparison = compare(a, b)
            if comparison == .orderedSame { return false } // stable tie order from the engine
            if self == .finished, (a.finishedAt == nil) != (b.finishedAt == nil) { return a.finishedAt != nil }
            if self == .bytes, (a.totalBytes < 0) != (b.totalBytes < 0) { return a.totalBytes >= 0 }
            return comparison == (ascending ? .orderedAscending : .orderedDescending)
        }
    }

    private func compare(_ a: DownloadItem, _ b: DownloadItem) -> ComparisonResult {
        func order<T: Comparable>(_ x: T, _ y: T) -> ComparisonResult {
            x == y ? .orderedSame : (x < y ? .orderedAscending : .orderedDescending)
        }
        func rank(_ status: DownloadStatus) -> Int {
            switch status {
            case .running: 0
            case .merging: 1
            case .queued: 2
            case .paused: 3
            case .failed: 4
            case .completed: 5
            }
        }
        switch self {
        case .added: return order(a.createdAt, b.createdAt)
        case .finished: return order(a.finishedAt ?? .distantPast, b.finishedAt ?? .distantPast)
        case .name: return a.displayName.localizedStandardCompare(b.displayName)
        case .bytes: return order(a.totalBytes, b.totalBytes)
        case .speed: return order(a.speed.isFinite ? a.speed : 0, b.speed.isFinite ? b.speed : 0)
        case .status: return order(rank(a.status), rank(b.status))
        }
    }
}
