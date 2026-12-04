import Foundation

/// 身体年龄 + AI 健康洞察引擎（本地规则版，数据不出设备）。
enum InsightEngine {

    // MARK: - 身体年龄

    /// 基于 HRV、静息心率、睡眠、BMI 等推算"身体年龄"。
    /// 参考公开研究：HRV 高、静息心率低、睡眠充足、BMI 正常 → 生物学年龄更年轻。
    static func bioAge(
        age: Int,
        avgHRV: Double?,
        avgRestingHR: Double?,
        avgSleepHours: Double?,
        bmi: Double?,
        avgBloodOxygen: Double?
    ) -> BioAgeResult {
        var delta = 0.0

        // HRV：以 50ms 为参考，每高 5ms 年轻约 0.6 岁（上限 ±8）
        if let hrv = avgHRV, hrv > 0 {
            delta += clamp((50 - hrv) / 5 * 0.6, -8, 8)
        }
        // 静息心率：以 60bpm 为参考，每高 3bpm 老约 0.7 岁
        if let rhr = avgRestingHR, rhr > 0 {
            delta += clamp((rhr - 60) / 3 * 0.7, -6, 10)
        }
        // 睡眠：以 7.5h 为参考
        if let sleep = avgSleepHours, sleep > 0 {
            delta += clamp((7.5 - sleep) * 1.2, -3, 6)
        }
        // BMI：22 为最佳
        if let b = bmi, b > 0 {
            delta += clamp(abs(b - 22) * 0.4, 0, 6)
        }
        // 血氧：97% 为参考
        if let o2 = avgBloodOxygen, o2 > 0 {
            delta += clamp((97 - o2) * 1.5, 0, 5)
        }

        let bio = max(age - 12, min(age + 15, age + Int(delta.rounded())))
        return BioAgeResult(chronologicalAge: age, bioAge: bio, delta: bio - age)
    }

    // MARK: - 洞察建议

    /// 根据健康数据生成个性化建议卡片。
    static func insights(days: [HealthDay], pressure: StressResult?, sleep: [SleepSession]) -> [HealthInsight] {
        var result: [HealthInsight] = []
        let recent = Array(days.prefix(14))

        func avg(_ key: (HealthDay) -> Double?) -> Double? {
            let vals = recent.compactMap(key).filter { $0 > 0 }
            guard !vals.isEmpty else { return nil }
            return vals.reduce(0, +) / Double(vals.count)
        }

        // 压力洞察
        if let p = pressure {
            if p.score >= 70 {
                result.append(HealthInsight(
                    category: "压力", title: "身体正在发出警报",
                    detail: "当前压力值 \(Int(p.score))，HRV 比你的基线低 \(Int(abs(p.hrvZ))) 个标准差，静息心率偏高。",
                    action: "试试 5 分钟腹式呼吸，或去户外走一走。今晚尽量 23 点前入睡。",
                    icon: "exclamationmark.triangle.fill"))
            } else if p.score <= 35 {
                result.append(HealthInsight(
                    category: "压力", title: "状态非常好",
                    detail: "压力值 \(Int(p.score))，HRV 高于个人基线，身体处于良好的恢复状态。",
                    action: "状态好时适合安排高强度工作或运动，趁热打铁。",
                    icon: "checkmark.circle.fill"))
            }
        }

        // HRV 趋势
        if let hrv = avg({ $0.hrv }), let first = recent.compactMap({ $0.hrv }).first, first > 0 {
            let change = (hrv - first) / first * 100
            if change < -10 {
                result.append(HealthInsight(
                    category: "HRV", title: "HRV 近两周走低",
                    detail: "平均 HRV 较两周前下降 \(Int(abs(change)))%，通常与疲劳、饮酒或睡眠不足有关。",
                    action: "减少酒精摄入、保证睡眠时长，3-5 天后通常能回升。",
                    icon: "heart.fill"))
            }
        }

        // 睡眠
        if let sleepH = avg({ $0.sleepHours }) {
            if sleepH < 7 {
                result.append(HealthInsight(
                    category: "睡眠", title: "睡眠时长不足",
                    detail: "近两周平均睡眠 \(String(format: "%.1f", sleepH)) 小时，低于推荐的 7-8 小时。",
                    action: "睡前 1 小时远离屏幕，固定起床时间比固定入睡时间更有效。",
                    icon: "moon.fill"))
            }
            if let last = sleep.last, last.efficiency < 0.85 && last.efficiency > 0 {
                result.append(HealthInsight(
                    category: "睡眠", title: "睡眠效率偏低",
                    detail: "昨晚在床 \(String(format: "%.1f", last.hours)) 小时，但深睡+REM 占比只有 \(Int(last.efficiency * 100))%。",
                    action: "避免睡前大量进食和饮酒，卧室保持凉爽黑暗。",
                    icon: "bed.double.fill"))
            }
        }

        // 静息心率
        if let rhr = avg({ $0.restingHR }), rhr > 70 {
            result.append(HealthInsight(
                category: "心脏", title: "静息心率偏高",
                detail: "近两周平均静息心率 \(Int(rhr)) bpm，高于理想区间（55-65）。",
                action: "增加有氧运动、减少咖啡因，持续偏高建议咨询医生。",
                icon: "heart.circle.fill"))
        }

        // 活动量
        if let steps = avg({ $0.steps }), steps < 6000 {
            result.append(HealthInsight(
                category: "活动", title: "日常活动量偏少",
                detail: "日均 \(Int(steps)) 步，低于推荐的 8000 步。",
                action: "每工作 1 小时起身活动 5 分钟，累积效果明显。",
                icon: "figure.walk"))
        }

        // 正念
        if let mindful = avg({ $0.mindfulMinutes }), mindful < 5 {
            result.append(HealthInsight(
                category: "习惯", title: "试试正念练习",
                detail: "正念冥想已被证实能降低交感神经活跃度、提升 HRV。",
                action: "每天 5-10 分钟呼吸练习，坚持 2 周看 HRV 变化。",
                icon: "leaf.fill"))
        }

        // 血氧
        if let o2 = avg({ $0.bloodOxygen }), o2 < 95 {
            result.append(HealthInsight(
                category: "血氧", title: "血氧饱和度偏低",
                detail: "近两周平均血氧 \(String(format: "%.1f", o2))%，低于 95% 的健康区间。",
                action: "观察是否伴随打鼾/睡眠呼吸暂停，持续偏低建议就医检查。",
                icon: "lungs.fill"))
        }

        // 呼吸频率
        if let resp = avg({ $0.respiratoryRate }), resp > 18 {
            result.append(HealthInsight(
                category: "呼吸", title: "呼吸频率偏快",
                detail: "近两周平均呼吸频率 \(String(format: "%.1f", resp)) 次/分，高于静息参考值 12-18。",
                action: "尝试缓慢腹式呼吸（吸 4 秒、呼 6 秒），有助于激活副交感神经。",
                icon: "wind"))
        }

        // 体重趋势
        let weightVals = recent.compactMap { $0.weight }.filter { $0 > 0 }
        if weightVals.count >= 8, let first = weightVals.first, let last = weightVals.last {
            let change = last - first
            if abs(change) >= 2 {
                result.append(HealthInsight(
                    category: "体重", title: change > 0 ? "体重近期上升" : "体重近期下降",
                    detail: "近两周体重变化 \(String(format: "%+.1f", change)) kg。",
                    action: change > 0 ? "留意饮食热量与活动量的平衡，保持规律运动。" : "若非刻意减重，注意营养摄入与休息。",
                    icon: "scalemass.fill"))
            }
        }

        // 睡眠规律性（起床时间波动）
        if sleep.count >= 7 {
            let wakes = sleep.suffix(14).map { $0.end }
            let hours = wakes.map { Calendar.current.component(.hour, from: $0) }
            if let minH = hours.min(), let maxH = hours.max(), maxH - minH >= 3 {
                result.append(HealthInsight(
                    category: "睡眠", title: "作息不太规律",
                    detail: "近两周起床时间波动 \(maxH - minH) 小时，生物钟不稳定会削弱 HRV。",
                    action: "尽量固定起床时间（包括周末），比固定入睡时间更有效。",
                    icon: "clock.fill"))
            }
        }

        // 压力恢复趋势：最近 28 天的前半段 vs 后半段（days 按最新在前排序）
        if days.count >= 14 {
            let window = Array(days.prefix(28))
            let half = window.count / 2
            let earlier = Array(window[half...]).compactMap { $0.hrv }.filter { $0 > 0 }
            let later = Array(window[..<half]).compactMap { $0.hrv }.filter { $0 > 0 }
            if !earlier.isEmpty && !later.isEmpty {
                let eAvg = earlier.reduce(0, +) / Double(earlier.count)
                let lAvg = later.reduce(0, +) / Double(later.count)
                if lAvg > eAvg * 1.08 {
                    result.append(HealthInsight(
                        category: "恢复", title: "恢复状态在变好",
                        detail: "近期 HRV 较两周前提升 \(Int((lAvg / eAvg - 1) * 100))%，说明身体正在恢复。",
                        action: "保持当前的作息与运动节奏，继续观察趋势。",
                        icon: "arrow.up.right.circle.fill"))
                }
            }
        }

        if result.isEmpty {
            result.append(HealthInsight(
                category: "概览", title: "数据还在积累中",
                detail: "继续佩戴 Apple Watch，积累更多健康数据后，这里会给出个性化洞察。",
                action: "保持佩戴习惯，尤其睡觉时也戴着。",
                icon: "sparkles"))
        }

        return result
    }

    private static func clamp(_ v: Double, _ min: Double, _ max: Double) -> Double {
        Swift.min(Swift.max(v, min), max)
    }
}
