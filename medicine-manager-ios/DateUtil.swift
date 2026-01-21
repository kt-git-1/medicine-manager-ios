import Foundation

enum DateUtil {

    // ISO文字列をDateに変換（ミリ秒あり/なし両対応）
    static func parseISO(_ iso: String) -> Date? {
        // まずミリ秒なし
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime]
        if let d = f1.date(from: iso) { return d }

        // ミリ秒あり
        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f2.date(from: iso) { return d }

        return nil
    }

    // JST: "HH:mm"
    static func toJstHHmm(_ date: Date) -> String {
        return formatJst(date, format: "HH:mm")
    }

    // JST: "MM/dd HH:mm"（必要なら通知一覧などで使える）
    static func toJstMdHm(_ date: Date) -> String {
        return formatJst(date, format: "MM/dd HH:mm")
    }

    // MARK: - Private

    private static func formatJst(_ date: Date, format: String) -> String {
        let df = DateFormatter()
        df.timeZone = TimeZone(identifier: "Asia/Tokyo")
        df.locale = Locale(identifier: "ja_JP")
        df.dateFormat = format
        return df.string(from: date)
    }
}
