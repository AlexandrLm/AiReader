import SwiftUI

struct UserAgreementView: View {
    @Environment(\.colorScheme) private var colorScheme
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                VStack(alignment: .leading, spacing: 12) {
                    Text("Пользовательское соглашение")
                        .font(.title.bold())
                    
                    Text("Последнее обновление: 11 января 2026")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 8)
                
                Divider()
                
                // 1. Общие положения
                SectionView(
                    number: "1",
                    title: "Общие положения",
                    icon: "doc.text.fill",
                    iconColor: .blue
                ) {
                    Text("Настоящее Пользовательское соглашение (далее — «Соглашение») регулирует использование мобильного приложения **Lectio AI** (далее — «Приложение»).")
                    
                    Text("Используя Приложение, вы соглашаетесь со всеми условиями настоящего Соглашения. Если вы не согласны с какими-либо условиями, пожалуйста, прекратите использование Приложения.")
                    
                    Text("Приложение предоставляется «как есть». Разработчик оставляет за собой право изменять условия Соглашения в любое время без предварительного уведомления.")
                }
                
                // 2. Описание функциональности
                SectionView(
                    number: "2",
                    title: "Описание функциональности",
                    icon: "book.fill",
                    iconColor: .purple
                ) {
                    Text("**Lectio AI** — это умное приложение для чтения электронных книг с поддержкой искусственного интеллекта для перевода текста. Приложение предоставляет следующие возможности:")
                    
                    FeatureList(items: [
                        "Чтение электронных книг в форматах FB2, EPUB и TXT",
                        "Настройка внешнего вида: шрифты, размеры, цветовые темы, межстрочные интервалы",
                        "Два режима чтения: постраничный и прокрутка",
                        "AI-перевод выделенных фрагментов текста с учетом контекста",
                        "Сохранение прогресса чтения и синхронизация через iCloud",
                        "Локальное хранение библиотеки книг на вашем устройстве"
                    ])
                }
                
                // 3. Лицензионная модель
                SectionView(
                    number: "3",
                    title: "Лицензионная модель",
                    icon: "key.fill",
                    iconColor: .orange
                ) {
                    Text("Приложение распространяется в двух версиях:")
                    
                    VStack(alignment: .leading, spacing: 12) {
                        LicenseTier(
                            title: "Базовая версия (Бесплатная)",
                            features: [
                                "Чтение книг без ограничений",
                                "Настройка внешнего вида",
                                "Сохранение прогресса чтения"
                            ],
                            color: .gray
                        )
                        
                        LicenseTier(
                            title: "PRO версия",
                            features: [
                                "Все возможности базовой версии",
                                "AI-перевод текста с сохранением стиля автора",
                                "Неограниченное количество переводов"
                            ],
                            color: .orange,
                            isPro: true
                        )
                    }
                    
                    Text("Для активации PRO версии необходимо ввести лицензионный ключ, предоставленный в рамках корпоративного или образовательного доступа. Приложение является инструментом (Viewer) для пользователей, уже обладающих правами доступа. Лицензионный ключ привязывается к вашему устройству и является персональным — его передача третьим лицам запрещена.")
                        .padding(.top, 8)
                }
                
                // 4. Использование AI и сторонних сервисов
                SectionView(
                    number: "4",
                    title: "Использование AI и сторонних сервисов",
                    icon: "sparkles",
                    iconColor: .pink
                ) {
                    Text("Для функции AI-перевода Приложение использует собственный прокси-сервер, который взаимодействует с языковыми моделями искусственного интеллекта.")
                    
                    Text("Обработка текста производится с использованием сторонних API (в том числе DeepSeek и других провайдеров). Мы не гарантируем доступность конкретной модели AI и оставляем за собой право менять поставщика услуг перевода без уведомления для улучшения качества и надежности сервиса.")
                        .padding(.top, 8)
                    
                    ImportantNote(type: .warning) {
                        Text("При использовании функции перевода:")
                        BulletList(items: [
                            "Выделенный фрагмент текста и окружающий контекст отправляются на прокси-сервер",
                            "Данные используются исключительно для генерации перевода",
                            "Полный текст книг НЕ передается и НЕ хранится на серверах",
                            "Переводы могут кэшироваться локально на вашем устройстве"
                        ])
                    }
                    
                    Text("Функция перевода доступна только пользователям PRO версии после активации лицензионного ключа.")
                }
                
                // 5. Конфиденциальность и обработка данных
                SectionView(
                    number: "5",
                    title: "Конфиденциальность и обработка данных",
                    icon: "lock.shield.fill",
                    iconColor: .green
                ) {
                    Text("Мы серьезно относимся к конфиденциальности ваших данных. Приложение собирает и обрабатывает следующую информацию:")
                    
                    DataCollectionItem(
                        category: "Идентификатор устройства",
                        purpose: "Используется для привязки лицензионного ключа и предотвращения несанкционированного использования PRO функций",
                        storage: "Хранится локально на устройстве"
                    )
                    
                    DataCollectionItem(
                        category: "Лицензионный ключ",
                        purpose: "Активация и проверка доступа к PRO функциям",
                        storage: "Хранится в Keychain (безопасное хранилище iOS) и синхронизируется через iCloud Keychain (при наличии)"
                    )
                    
                    DataCollectionItem(
                        category: "Фрагменты текста для перевода",
                        purpose: "Отправляются на прокси-сервер только при активном запросе перевода",
                        storage: "НЕ хранятся на серверах после выполнения перевода"
                    )
                    
                    DataCollectionItem(
                        category: "Логи обращений к API",
                        purpose: "Временное хранение метаданных запросов (без текста книг) для борьбы с мошенничеством и превышением лимитов",
                        storage: "Хранятся временно на прокси-сервере, автоматически удаляются"
                    )
                    
                    DataCollectionItem(
                        category: "Данные книг и прогресс чтения",
                        purpose: "Хранение библиотеки и позиции чтения",
                        storage: "Исключительно локально на вашем устройстве, синхронизация через iCloud (опционально)"
                    )
                    
                    ImportantNote(type: .important) {
                        Text("**Мы НЕ собираем:**")
                        BulletList(items: [
                            "Личную информацию (имя, email, адрес)",
                            "Полное содержимое ваших книг",
                            "Историю чтения",
                            "Аналитические данные или метрики использования"
                        ])
                    }
                }
                
                // 6. Ограничение ответственности
                SectionView(
                    number: "6",
                    title: "Ограничение ответственности",
                    icon: "exclamationmark.triangle.fill",
                    iconColor: .red
                ) {
                    ImportantNote(type: .caution) {
                        Text("**ПРИЛОЖЕНИЕ НЕ ЯВЛЯЕТСЯ ИЗДАТЕЛЕМ.**")
                            .font(.body.weight(.heavy))
                        Text("МЫ НЕ ПРОВЕРЯЕМ НАЛИЧИЕ У ПОЛЬЗОВАТЕЛЯ ПРАВ НА ЗАГРУЖАЕМЫЕ КНИГИ. ВСЯ ОТВЕТСТВЕННОСТЬ ЗА ЗАГРУЖЕННЫЙ КОНТЕНТ ЛЕЖИТ НА ПОЛЬЗОВАТЕЛЕ.")
                            .font(.body.weight(.semibold))
                        Text("Вы несете полную ответственность за легальность использования книг, загружаемых в Приложение. Приложение является только инструментом для чтения (Viewer), и разработчик не несет ответственности за нарушение авторских прав или других прав интеллектуальной собственности.")
                            .padding(.top, 4)
                    }
                    
                    ImportantNote(type: .caution) {
                        Text("**Точность переводов:**")
                        Text("AI-перевод выполняется автоматически с использованием языковых моделей. Разработчик не гарантирует 100% точность, корректность или сохранение нюансов оригинального текста. Переводы предоставляются «как есть» и используются на ваш страх и риск.")
                    }
                    
                    Text("Разработчик не несет ответственности за:")
                    BulletList(items: [
                        "Потерю данных, книг или настроек",
                        "Сбои в работе Приложения",
                        "Недоступность функции перевода",
                        "Любые убытки, возникшие в результате использования Приложения"
                    ])
                }
                
                // 7. Условия использования
                SectionView(
                    number: "7",
                    title: "Допустимое использование",
                    icon: "checkmark.shield.fill",
                    iconColor: .teal
                ) {
                    Text("**Разрешенные действия:**")
                    BulletList(items: [
                        "Использование Приложения для личного, некоммерческого чтения",
                        "Настройка внешнего вида под свои предпочтения",
                        "Использование функции перевода для понимания текста"
                    ])
                    
                    Text("**Запрещенные действия:**")
                        .padding(.top, 12)
                    BulletList(items: [
                        "Обход системы лицензирования или попытки взлома PRO функций",
                        "Распространение лицензионных ключей третьим лицам",
                        "Использование функции перевода для массового перевода книг с целью публикации",
                        "Декомпиляция, реверс-инжиниринг или модификация Приложения",
                        "Использование Приложения для нарушения законов или прав третьих лиц"
                    ])
                }
                
                // 8. Изменения в Соглашении
                SectionView(
                    number: "8",
                    title: "Изменения в Соглашении",
                    icon: "arrow.triangle.2.circlepath",
                    iconColor: .indigo
                ) {
                    Text("Разработчик оставляет за собой право изменять условия настоящего Соглашения в любое время. Изменения вступают в силу с момента их публикации в новой версии Приложения.")
                    
                    Text("Продолжая использовать Приложение после внесения изменений, вы соглашаетесь с обновленными условиями.")
                        .padding(.top, 4)
                }
                
                // 9. Контактная информация
                SectionView(
                    number: "9",
                    title: "Контактная информация",
                    icon: "envelope.fill",
                    iconColor: .blue
                ) {
                    Text("Если у вас есть вопросы по настоящему Соглашению или работе Приложения, вы можете связаться с нами:")
                    
                    VStack(alignment: .leading, spacing: 8) {
                        ContactRow(icon: "envelope.fill", text: "support@folio-app.com")
                        ContactRow(icon: "globe", text: "www.folio-app.com")
                    }
                    .padding(.vertical, 8)
                }
                
                Divider()
                    .padding(.top, 12)
                
                // Footer
                Text("Используя Приложение, вы подтверждаете, что прочитали, поняли и согласны с условиями настоящего Пользовательского соглашения.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .italic()
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 20)
            }
            .padding(20)
        }
        .navigationTitle("Соглашение")
        .navigationBarTitleDisplayMode(.inline)
        .background(Color(uiColor: .systemGroupedBackground))
    }
}

// MARK: - Supporting Components

struct SectionView<Content: View>: View {
    let number: String
    let title: String
    let icon: String
    let iconColor: Color
    @ViewBuilder let content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(iconColor.gradient)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(number). \(title)")
                        .font(.headline)
                        .foregroundStyle(.primary)
                }
            }
            
            VStack(alignment: .leading, spacing: 12) {
                content
            }
            .font(.body)
            .foregroundStyle(.secondary)
        }
    }
}

struct FeatureList: View {
    let items: [String]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.body)
                        .frame(width: 20)
                    Text(item)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct BulletList: View {
    let items: [String]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 8) {
                    Text("•")
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 12)
                    Text(item)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct LicenseTier: View {
    let title: String
    let features: [String]
    let color: Color
    var isPro: Bool = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                
                if isPro {
                    Image(systemName: "star.fill")
                        .foregroundStyle(color)
                        .font(.caption)
                }
            }
            
            ForEach(features, id: \.self) { feature in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "checkmark")
                        .foregroundStyle(color)
                        .font(.caption)
                        .frame(width: 16)
                    Text(feature)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(color.opacity(0.1))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(color.opacity(0.3), lineWidth: 1)
        )
    }
}

struct ImportantNote<Content: View>: View {
    enum NoteType {
        case important, warning, caution
        
        var color: Color {
            switch self {
            case .important: return .blue
            case .warning: return .orange
            case .caution: return .red
            }
        }
        
        var icon: String {
            switch self {
            case .important: return "info.circle.fill"
            case .warning: return "exclamationmark.triangle.fill"
            case .caution: return "exclamationmark.octagon.fill"
            }
        }
    }
    
    let type: NoteType
    @ViewBuilder let content: Content
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: type.icon)
                .foregroundStyle(type.color)
                .font(.title3)
                .frame(width: 24)
            
            VStack(alignment: .leading, spacing: 8) {
                content
            }
            .font(.callout)
            .foregroundStyle(.primary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(type.color.opacity(0.1))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(type.color.opacity(0.3), lineWidth: 1)
        )
    }
}

struct DataCollectionItem: View {
    let category: String
    let purpose: String
    let storage: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(category)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 6) {
                    Text("Цель:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 70, alignment: .leading)
                    Text(purpose)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                HStack(alignment: .top, spacing: 6) {
                    Text("Хранение:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 70, alignment: .leading)
                    Text(storage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
    }
}

struct ContactRow: View {
    let icon: String
    let text: String
    
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(.blue)
                .frame(width: 20)
            Text(text)
                .font(.body)
                .foregroundStyle(.primary)
        }
    }
}

#Preview {
    NavigationStack {
        UserAgreementView()
    }
}
