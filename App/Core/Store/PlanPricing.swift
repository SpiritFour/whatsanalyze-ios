import Foundation
import StoreKit

/// What a Pro plan costs per month, what the yearly plan saves and what the
/// introductory offer is, worked out from the products' own prices and
/// periods. Nothing is hard-coded, so every storefront shows its own numbers:
/// "€5/month · Save 50%" in Germany, "¥750/month · Save 50%" in Japan.
enum PlanPricing {
    /// Months in one billing period: 1 for monthly, 12 for yearly. Nil for
    /// days and weeks, which no plan uses.
    static func months(in period: Product.SubscriptionPeriod) -> Int? {
        switch period.unit {
        case .month: period.value
        case .year: period.value * 12
        default: nil
        }
    }

    /// `price` spread over `months`.
    static func perMonth(_ price: Decimal, months: Int) -> Decimal {
        price / Decimal(months)
    }

    /// The whole percent saved by paying `price` for `months` instead of
    /// `monthlyPrice` each month, rounded to the nearest percent (€59.99 a
    /// year against €9.99 a month: 49.96 %, so 50). Nil below 1 %.
    static func savingPercent(price: Decimal, months: Int, monthlyPrice: Decimal) -> Int? {
        let full = monthlyPrice * Decimal(months)
        guard full > 0 else { return nil }
        let percent = rounded((full - price) / full * 100, scale: 0)
        let whole = NSDecimalNumber(decimal: percent).intValue
        return whole >= 1 ? whole : nil
    }

    /// `amount` in `style`'s currency, without the cents when it comes to a
    /// whole amount once rounded to cents: €4.9992 is "€5", €4.17 stays "€4.17".
    static func format(_ amount: Decimal, style: Decimal.FormatStyle.Currency) -> String {
        if rounded(amount, scale: 2) == rounded(amount, scale: 0) {
            return rounded(amount, scale: 0).formatted(style.precision(.fractionLength(0)))
        }
        return amount.formatted(style)
    }

    static func rounded(_ value: Decimal, scale: Int) -> Decimal {
        var value = value
        var result = Decimal()
        NSDecimalRound(&result, &value, scale, .plain)
        return result
    }
}

extension Product {
    /// Months in one billing period of this subscription (1, 12, …).
    var monthsPerPeriod: Int? {
        subscription.flatMap { PlanPricing.months(in: $0.subscriptionPeriod) }
    }

    /// "€5": the price per month of a plan billed for more than a month.
    var pricePerMonthText: String? {
        guard let months = monthsPerPeriod, months > 1 else { return nil }
        return PlanPricing.format(PlanPricing.perMonth(price, months: months), style: priceFormatStyle)
    }

    /// The percent this plan saves against paying `monthly` every month.
    func savingPercent(comparedTo monthly: Product) -> Int? {
        guard let months = monthsPerPeriod, months > 1, monthly.monthsPerPeriod == 1,
              monthly.priceFormatStyle.currencyCode == priceFormatStyle.currencyCode else { return nil }
        return PlanPricing.savingPercent(price: price, months: months, monthlyPrice: monthly.price)
    }

    /// "€59.99/year", "€9.99/month": the price as billed.
    var billedPriceText: String {
        guard let period = subscription?.subscriptionPeriod else { return displayPrice }
        switch (period.unit, period.value) {
        case (.month, 1): return String(localized: "\(displayPrice)/month")
        case (.year, 1): return String(localized: "\(displayPrice)/year")
        case (.week, 1): return String(localized: "\(displayPrice)/week")
        default: return String(localized: "\(displayPrice) every \(PlanPricing.duration(period, count: 1))")
        }
    }
}

extension Product.SubscriptionOffer {
    /// "First month €4.99", "1 week free": the offer in a few words, in the
    /// app's language.
    var summary: String {
        let total = PlanPricing.duration(period, count: paymentMode == .payAsYouGo ? periodCount : 1)
        switch paymentMode {
        case .freeTrial:
            return String(localized: "\(total) free")
        case .payAsYouGo where periodCount > 1:
            return String(localized: "\(displayPrice) a \(PlanPricing.unitName(period.unit)) for \(total)")
        default:
            if period.value == 1, paymentMode != .payAsYouGo || periodCount == 1 {
                switch period.unit {
                case .month: return String(localized: "First month \(displayPrice)")
                case .year: return String(localized: "First year \(displayPrice)")
                case .week: return String(localized: "First week \(displayPrice)")
                default: break
                }
            }
            return String(localized: "\(displayPrice) for the first \(total)")
        }
    }
}

extension PlanPricing {
    /// "1 month", "3 months", "1 year": `count` periods, in the app's language.
    static func duration(_ period: Product.SubscriptionPeriod, count: Int) -> String {
        let value = period.value * count
        var components = DateComponents()
        switch period.unit {
        case .day: components.day = value
        case .week: components.weekOfMonth = value
        case .month: components.month = value
        case .year: components.year = value
        @unknown default: components.day = value
        }
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.maximumUnitCount = 1
        return formatter.string(from: components) ?? ""
    }

    /// "month", "year": one period's unit, for "€4.99 a month for 3 months".
    static func unitName(_ unit: Product.SubscriptionPeriod.Unit) -> String {
        switch unit {
        case .day: String(localized: "day")
        case .week: String(localized: "week")
        case .month: String(localized: "month")
        case .year: String(localized: "year")
        @unknown default: ""
        }
    }
}
