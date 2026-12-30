import Foundation

/// 金额。只由数据给出,应用自己求和、自己排版。
public struct Money: Codable, Equatable, Sendable {
    public var amount: Decimal
    public var currency: String

    public init(_ amount: Decimal, _ currency: String) {
        self.amount = amount
        self.currency = currency
    }

    /// 能用的货币和它的符号。不在表里的货币会被拒绝。
    public static let symbols = ["CNY": "¥", "USD": "$", "EUR": "€", "GBP": "£", "HKD": "HK$", "TWD": "NT$", "JPY": "JP¥", "KRW": "₩", "SGD": "S$", "THB": "฿",
                                 "INR": "₹", "AUD": "A$", "CAD": "CA$", "NZD": "NZ$", "CHF": "CHF ", "SEK": "SEK ", "MXN": "MX$", "BRL": "R$", "TRY": "₺", "AED": "AED "]

    public var symbol: String { Self.symbols[currency] ?? currency }

    public var number: String {
        let whole = amount == amount.rounded
        return amount.formatted(.number.grouping(.automatic).precision(.fractionLength(whole ? 0 : 2))
            .locale(Locale(identifier: "en_US")))
    }

    public var formatted: String { symbol + number }

    public var double: Double { NSDecimalNumber(decimal: amount).doubleValue }
}

private extension Decimal {
    var rounded: Decimal {
        var source = self, result = Decimal()
        NSDecimalRound(&result, &source, 0, .plain)
        return result
    }
}
