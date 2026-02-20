import Foundation

/// Centralized error type for the application.
enum AppError: Error, LocalizedError {
    // Import
    case fileAccessDenied
    case unsupportedFormat
    case invalidFileName
    case bookAlreadyExists
    case parseFailed
    case importFailed(Error)
    
    // CRUD
    case saveFailed(Error)
    case deleteFailed(Error)
    case folderError(String, Error)
    
    // Cover
    case coverSaveFailed(Error)
    
    // Metadata
    case metadataUpdateFailed(Error)
    
    var errorDescription: String? {
        switch self {
        case .fileAccessDenied:
            return "Не удалось получить доступ к файлу"
        case .unsupportedFormat:
            return AppConfiguration.FileTypes.unsupportedErrorMessage
        case .invalidFileName:
            return "Некорректное имя файла"
        case .bookAlreadyExists:
            return "Книга уже существует в библиотеке"
        case .parseFailed:
            return "Не удалось распарсить файл"
        case .importFailed(let error):
            return "Ошибка импорта: \(error.localizedDescription)"
        case .saveFailed(let error):
            return "Ошибка сохранения: \(error.localizedDescription)"
        case .deleteFailed(let error):
            return "Ошибка при удалении: \(error.localizedDescription)"
        case .folderError(let action, let error):
            return "Ошибка \(action): \(error.localizedDescription)"
        case .coverSaveFailed(let error):
            return "Ошибка сохранения обложки: \(error.localizedDescription)"
        case .metadataUpdateFailed(let error):
            return "Ошибка обновления метаданных: \(error.localizedDescription)"
        }
    }
}
