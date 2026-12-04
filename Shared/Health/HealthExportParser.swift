import Foundation

/// 解析「健康」App 导出的 export.xml。
///
/// 这条路完全绕开 HealthKit：导出文件就是你自己的数据，跟 App 有没有
/// HealthKit entitlement 无关，所以免费 Apple ID 侧载也能用。
/// 文件可能上百 MB（几年记录），用 XMLParser 流式读取，只留两种 Record，
/// 内存占用与文件大小无关。
enum HealthExportParser {

    struct Result: Sendable {
        var readings: [ImportedReading] = []
        var hrvCount = 0
        var restingHRCount = 0
        var scannedRecords = 0
        var error: String?
    }

    static func parse(url: URL) -> Result {
        // 通过文件选择器拿到的 URL 需要显式开启安全作用域，否则读不到内容
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        guard let parser = XMLParser(contentsOf: url) else {
            var failed = Result()
            failed.error = "无法打开文件，请确认选的是健康导出的 导出.xml"
            return failed
        }

        let delegate = ExportDelegate()
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        let ok = parser.parse()

        var result = Result()
        result.readings = delegate.readings
        result.hrvCount = delegate.hrvCount
        result.restingHRCount = delegate.restingHRCount
        result.scannedRecords = delegate.scannedRecords

        if !ok {
            result.error = delegate.errorText
                ?? parser.parserError?.localizedDescription
                ?? "解析中断，文件可能不完整"
        } else if delegate.readings.isEmpty {
            result.error = "文件里没有找到心率变异性或静息心率记录"
        }
        return result
    }
}

private final class ExportDelegate: NSObject, XMLParserDelegate {

    var readings: [ImportedReading] = []
    var hrvCount = 0
    var restingHRCount = 0
    var scannedRecords = 0
    var errorText: String?

    private let hrvType = "HKQuantityTypeIdentifierHeartRateVariabilitySDNN"
    private let restingHRType = "HKQuantityTypeIdentifierRestingHeartRate"

    /// 健康导出的时间格式形如 `2024-01-15 08:30:00 +0800`
    private let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return f
    }()

    func parser(_ parser: XMLParser,
                didStartElement elementName: String,
                namespaceURI: String?,
                qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        guard elementName == "Record" else { return }
        scannedRecords += 1

        guard let type = attributeDict["type"] else { return }
        let isHRV = type == hrvType
        let isResting = type == restingHRType
        guard isHRV || isResting else { return }

        guard let rawDate = attributeDict["startDate"],
              let rawValue = attributeDict["value"],
              let value = Double(rawValue),
              let date = formatter.date(from: rawDate) else {
            return
        }

        if isHRV {
            hrvCount += 1
            readings.append(ImportedReading(timestamp: date, hrv: value, restingHR: nil))
        } else {
            restingHRCount += 1
            readings.append(ImportedReading(timestamp: date, hrv: nil, restingHR: value))
        }
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        errorText = parseError.localizedDescription
    }
}
