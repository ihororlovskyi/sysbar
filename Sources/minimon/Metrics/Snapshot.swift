import Foundation

struct Snapshot: Equatable, Sendable {
  let cpuUsage: CPUUsage?
  var cpu: Double? { cpuUsage?.total }
  let gpu: Double?
  let ram: Double?
  let memory: MemorySample

  init(cpuUsage: CPUUsage?, gpu: Double?, ram: Double?, memory: MemorySample = MemorySample()) {
    self.memory = memory
    self.cpuUsage = cpuUsage
    self.gpu = gpu.flatMap { $0.isFinite ? Self.clamp($0) : nil }
    self.ram = ram.flatMap { $0.isFinite ? Self.clamp($0) : nil }
  }

  static let zero = Snapshot(cpuUsage: CPUUsage(total: 0, system: 0), gpu: 0, ram: 0)

  private static func clamp(_ v: Double) -> Double {
    min(1.0, max(0.0, v))
  }
}
