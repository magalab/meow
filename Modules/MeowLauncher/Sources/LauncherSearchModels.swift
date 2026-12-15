import Foundation
import MeowClipboard

public struct FileEntry: Identifiable, Hashable, Sendable {
    public let path: String
    public let name: String
    public let displayDirectory: String
    public let isDirectory: Bool
    public let modifiedAt: Date

    public init(
        path: String,
        name: String,
        displayDirectory: String,
        isDirectory: Bool,
        modifiedAt: Date
    ) {
        self.path = path
        self.name = name
        self.displayDirectory = displayDirectory
        self.isDirectory = isDirectory
        self.modifiedAt = modifiedAt
    }

    public var id: String { path }
    public var url: URL { URL(fileURLWithPath: path) }
}

public struct CalculationEntry: Identifiable, Hashable, Sendable {
    public let expression: String
    public let result: String

    public init(expression: String, result: String) {
        self.expression = expression
        self.result = result
    }

    public var id: String { "calculation:\(expression)" }
}

public struct DevUtilityEntry: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let copyText: String
    public let symbolName: String

    public init(
        id: String,
        title: String,
        subtitle: String,
        copyText: String,
        symbolName: String
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.copyText = copyText
        self.symbolName = symbolName
    }
}

public enum SearchItem: Identifiable, Hashable {
    case app(AppEntry)
    case command(CommandEntry)
    case clipboard(ClipboardEntry)
    case calculation(CalculationEntry)
    case devUtility(DevUtilityEntry)
    case file(FileEntry)

    public var id: String {
        switch self {
        case let .app(app):
            return "app:\(app.id)"
        case let .command(command):
            return "command:\(command.id)"
        case let .clipboard(entry):
            return "clipboard:\(entry.id)"
        case let .calculation(calculation):
            return calculation.id
        case let .devUtility(utility):
            return utility.id
        case let .file(file):
            return "file:\(file.id)"
        }
    }

    public var primaryText: String {
        switch self {
        case let .app(app):
            return app.name
        case let .command(command):
            return command.title
        case let .clipboard(entry):
            return entry.preview
        case let .calculation(calculation):
            return calculation.result
        case let .devUtility(utility):
            return utility.title
        case let .file(file):
            return file.name
        }
    }
}
