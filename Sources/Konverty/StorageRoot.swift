import Foundation

enum StorageRoot {
    static var url: URL {
        if let path = ProcessInfo.processInfo.environment["AVIAPOCHTA_TEST_DIR"], path.hasPrefix("/") {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("AviapochtaMac", isDirectory: true)
    }
}

enum Demo {
    static let sender = Contact(name: "Демо · Отправитель", index: "000000", city: "г. Демо", street: "ул. Примерная, д. 1", unit: "кв. 1")
    static let recipient = Contact(name: "Демо · Получатель", index: "000001", city: "г. Образец", street: "ул. Тестовая, д. 2", unit: "")
}
