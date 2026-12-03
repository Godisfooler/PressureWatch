import Foundation

/// 压力计算引擎 —— 基于个人基线做个性化解读。
///
/// 原理（与 StressWatch 类似）：
/// - HRV 越低 → 身体越处于应激状态 → 压力越大
/// - 静息心率越高 → 交感神经越活跃 → 压力越大
/// - 用个人历史基线（均值 + 标准差）计算 z 分数，消除个体差异
/// - HRV 权重 0.6，静息心率权重 0.4，综合成 0-100 分数
enum StressEngine {

    /// 计算单次压力结果。
    /// - Parameters:
    ///   - hrv: 当前 HRV（ms）
    ///   - restingHR: 当前静息心率（bpm）
    ///   - baseline: 个人基线
    static func evaluate(hrv: Double, restingHR: Double, baseline: StressBaseline) -> StressResult {
        // HRV 低于基线 → z 为负，取反后为正 = 压力方向的偏离
        let hrvZ = (baseline.hrvMean - hrv) / baseline.hrvSD
        // 静息心率高于基线 → z 为正 = 压力方向的偏离
        let hrZ = (restingHR - baseline.hrMean) / baseline.hrSD

        // 加权综合偏离度
        let combined = 0.6 * hrvZ + 0.4 * hrZ

        // 基线处为 50 分，每 1 个标准差偏离约 18 分
        let score = min(max(50 + combined * 18, 0), 100)

        return StressResult(
            score: score,
            level: StressLevel.from(score: score),
            hrv: hrv,
            restingHR: restingHR,
            hrvZ: hrvZ,
            hrZ: hrZ
        )
    }

    /// 批量计算：先用全部样本建立基线，再逐条评估。
    static func evaluateAll(_ readings: [(timestamp: Date, hrv: Double, restingHR: Double)]) -> [StressSample] {
        let temp = readings.map {
            StressSample(timestamp: $0.timestamp, hrv: $0.hrv, restingHR: $0.restingHR, score: 50, level: .normal)
        }
        let baseline = StressBaseline.from(samples: temp)
        return readings.map { r in
            let result = evaluate(hrv: r.hrv, restingHR: r.restingHR, baseline: baseline)
            return StressSample(
                timestamp: r.timestamp,
                hrv: r.hrv,
                restingHR: r.restingHR,
                score: result.score,
                level: result.level
            )
        }
    }
}
