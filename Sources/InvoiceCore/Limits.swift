/// Every limit in one place, because everything has one and a limit that is written down can be
/// checked and tested.
///
/// The command line tool has the same limits under the same names in `src/limits.rs`. Both read and
/// write one store file, so a value that one of them accepts and the other refuses would leave a
/// person with a store that only opens in one program. Change both or neither.
public enum Limits {
    /// A store of this size holds hundreds of thousands of invoices. A larger file is not a store,
    /// and reading it whole would only take the memory away from other programs.
    public static let storeSizeBytesMax: Int64 = 256 * 1_024 * 1_024

    public static let quantityMax: Double = 1_000_000
    public static let moneyMinorUnitsMax: Int64 = 100_000_000_000
    public static let taxRatePercentMin: Double = 0
    public static let taxRatePercentMax: Double = 100

    public static let paymentTermsDaysMin: Int64 = 0
    public static let paymentTermsDaysMax: Int64 = 120

    public static let autoGenerationIntervalDaysMin: Int64 = 1
    public static let autoGenerationIntervalDaysMax: Int64 = 3_650

    /// How many missed invoices one run writes for one source invoice. After a long absence the
    /// rest follow in later runs, so that a single run stays short.
    public static let automaticInvoicesPerRunMax: Int64 = 24
}

public extension Limits {
    static let moneyMinorUnits: ClosedRange<Int64> = 0...moneyMinorUnitsMax
    static let taxRatePercent: ClosedRange<Double> = taxRatePercentMin...taxRatePercentMax
    static let paymentTermsDays: ClosedRange<Int64> = paymentTermsDaysMin...paymentTermsDaysMax
    static let autoGenerationIntervalDays: ClosedRange<Int64> =
        autoGenerationIntervalDaysMin...autoGenerationIntervalDaysMax
}
