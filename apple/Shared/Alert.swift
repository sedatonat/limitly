/// Uyarı eşikleri (üst bar, panel ve widget'ta aynı):
/// limitin %65'i kullanılınca sarı, %85'i kullanılınca kırmızı.
/// Bakiye olarak: %35 ve altı sarı, %15 ve altı kırmızı.
enum Alert: Equatable {
    case none, warn, bad

    static let warnUsed = 65
    static let badUsed = 85

    init(remaining: Int?) {
        guard let remaining else { self = .none; return }
        let used = 100 - remaining
        self = used >= Alert.badUsed ? .bad : used >= Alert.warnUsed ? .warn : .none
    }
}
