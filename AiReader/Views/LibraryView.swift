import SwiftUI
import UniformTypeIdentifiers
import SwiftData

// MARK: - Enums

enum LibraryFilter: String, CaseIterable, Identifiable {
    case all = "Все"
    case reading = "Читаю"
    case finished = "Прочитанные"
    
    var id: String { rawValue }
}

enum LibrarySortOption: String, CaseIterable, Identifiable {
    case recent = "Недавно открытые"
    case title = "По названию"
    case author = "По автору"
    case dateAdded = "Недавно добавленные"
    
    var id: String { rawValue }
}


// MARK: - LibraryView

@MainActor
struct LibraryView: View {
    @EnvironmentObject private var bookManager: BookManager
    @EnvironmentObject private var subscriptionManager: RevenueCatSubscriptionManager
    
    @State private var showFileImporter = false
    @State private var searchText = ""
    @State private var selectedFilter: LibraryFilter = .all
    @State private var sortOption: LibrarySortOption = .recent
    @State private var showAbout = false
    @State private var showSubscriptionSettings = false
    @State private var toast: ToastItem?
    @State private var isImporting = false
    @State private var bookToDelete: Book?
    @State private var showDeleteConfirmation = false
    @State private var cachedBooks: [Book] = []
    @State private var cachedRecentBook: Book?
    @State private var searchDebounceTask: Task<Void, Never>?
    
    // P1 FIX: Cache gradient colors to avoid repeated image processing
    @State private var gradientColorCache: [UUID: (start: Color, end: Color)] = [:]
    
    @Namespace private var animation
    
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, d MMM"
        formatter.locale = Locale(identifier: "ru_RU")
        return formatter
    }()
    
    private var filteredAndSortedBooks: [Book] {
        cachedBooks
    }
    
    private var recentlyReadBook: Book? {
        cachedRecentBook
    }
    
    private func updateCachedBooks() {
        // Update recently read book
        cachedRecentBook = bookManager.books
            .filter { $0.lastReadDate != nil && !$0.isFinished }
            .max { ($0.lastReadDate ?? .distantPast) < ($1.lastReadDate ?? .distantPast) }
        
        var books = bookManager.books
        
        switch selectedFilter {
        case .all: break
        case .reading: books = books.filter { $0.lastReadDate != nil && !$0.isFinished }
        case .finished: books = books.filter { $0.isFinished }
        }
        
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            books = books.filter {
                $0.title.localizedCaseInsensitiveContains(query) ||
                $0.author.localizedCaseInsensitiveContains(query)
            }
        }
        
        switch sortOption {
        case .recent:
            books.sort { ($0.lastReadDate ?? .distantPast) > ($1.lastReadDate ?? .distantPast) }
        case .title:
            books.sort { $0.title.localizedCompare($1.title) == .orderedAscending }
        case .author:
            books.sort { $0.author.localizedCompare($1.author) == .orderedAscending }
        case .dateAdded:
            books.reverse()
        }
        
        cachedBooks = books
    }
    
    private var sectionTitle: String {
        switch selectedFilter {
        case .all: return "Моя библиотека"
        case .reading: return "Сейчас читаю"
        case .finished: return "Прочитанные"
        }
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()
                
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 24, pinnedViews: []) {
                        headerView
                        searchBar
                        filterChips
                        heroSection
                        librarySection
                    }
                    .padding(.top, 10)
                }
                .scrollIndicators(.hidden)
                
                floatingAddButton
                
                ImportLoadingOverlay(isPresented: isImporting, message: "Импорт книги...")
            }
            .navigationBarHidden(true)
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [UTType.item],
                allowsMultipleSelection: false,
                onCompletion: handleFileImport
            )
            .alert("Ошибка", isPresented: .constant(bookManager.errorMessage != nil)) {
                Button("OK") { bookManager.errorMessage = nil }
            } message: {
                Text(bookManager.errorMessage ?? "")
            }
            .confirmationDialog(
                "Удалить книгу?",
                isPresented: $showDeleteConfirmation,
                titleVisibility: .visible
            ) {
                deleteDialogButtons
            } message: {
                if let book = bookToDelete {
                    Text("\"\(book.title)\" будет удалена из библиотеки.")
                }
            }
        }
        .sheet(isPresented: $showAbout) { AboutView() }
        .sheet(isPresented: $showSubscriptionSettings) {
            NavigationStack {
                SubscriptionSettingsView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Готово") {
                                showSubscriptionSettings = false
                            }
                        }
                    }
            }
        }
        .toast($toast)
        .task {
            updateCachedBooks()
            await bookManager.preloadCovers(for: filteredAndSortedBooks)
        }
        .onChange(of: bookManager.books) { _, _ in
            updateCachedBooks()
        }
        .onChange(of: selectedFilter) { _, _ in
            updateCachedBooks()
            Task { await bookManager.preloadCovers(for: filteredAndSortedBooks) }
        }
        .onChange(of: sortOption) { _, _ in
            updateCachedBooks()
        }
        .onChange(of: searchText) { _, _ in
            // P1 FIX: Debounce search to avoid excessive filtering
            searchDebounceTask?.cancel()
            searchDebounceTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard !Task.isCancelled else { return }
                updateCachedBooks()
            }
        }
    }
}

// MARK: - Subviews

private extension LibraryView {
    
    var headerView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.dateFormatter.string(from: Date()))
                    .font(.caption)
                    .fontWeight(.semibold)
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
                
                HStack(spacing: 8) {
                    RuneLogoView(size: 34)
                    Text("Rune")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                }
            }
            
            Spacer()
            
            // Subscription button
            Button { showSubscriptionSettings.toggle() } label: {
                Image(systemName: subscriptionManager.isPro ? "crown.fill" : "crown")
                    .font(.title2)
                    .foregroundStyle(subscriptionManager.isPro ? .yellow : .primary)
                    .frame(width: 44, height: 44)
                    .background(Color.gray.opacity(0.1))
                    .clipShape(Circle())
            }
            
            Button { showAbout.toggle() } label: {
                Image(systemName: "info.circle")
                    .font(.title2)
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(Color.gray.opacity(0.1))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal)
    }
    
    var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.gray)
            
            TextField("Поиск книги или автора...", text: $searchText)
                .foregroundStyle(.primary)
                .tint(.blue)
            
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.gray)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.05), radius: 5, y: 2)
        .padding(.horizontal)
    }
    
    var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 15) {
                ForEach(LibraryFilter.allCases) { filter in
                    FilterChip(
                        title: filter.rawValue,
                        isSelected: selectedFilter == filter,
                        namespace: animation
                    ) {
                        Haptics.selection()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            selectedFilter = filter
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 5)
        }
    }
    
    @ViewBuilder
    var heroSection: some View {
        if searchText.isEmpty,
           selectedFilter == .all || selectedFilter == .reading,
           let lastBook = recentlyReadBook {
            VStack(alignment: .leading, spacing: 12) {
                Text("Продолжить чтение")
                    .font(.title3)
                    .fontWeight(.bold)
                    .padding(.horizontal)
                    .opacity(0.8)
                
                NavigationLink(destination: ReaderView(book: lastBook)) {
                    HeroBookCard(book: lastBook)
                }
                .buttonStyle(ScaleButtonStyle())
            }
        }
    }
    
    var librarySection: some View {
        VStack(alignment: .leading, spacing: 16) {
            librarySectionHeader
            
            if filteredAndSortedBooks.isEmpty {
                emptyStateView
            } else {
                booksContent
            }
        }
    }
    
    var librarySectionHeader: some View {
        HStack {
            Text(sectionTitle)
                .font(.title2)
                .fontWeight(.bold)
            
            Spacer()
            
            Menu {
                Picker("Сортировка", selection: $sortOption) {
                    ForEach(LibrarySortOption.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down.circle")
                    .font(.title2)
                    .foregroundColor(.blue)
            }
        }
        .padding(.horizontal)
    }
    
    @ViewBuilder
    var booksContent: some View {
        let books = filteredAndSortedBooks
        
        LazyVStack(spacing: 12) {
            ForEach(books) { book in
                NavigationLink(destination: ReaderView(book: book)) {
                    BookListItem(book: book)
                }
                .buttonStyle(ScaleButtonStyle())
                .contextMenu {
                    Button {
                        Haptics.light()
                        toggleFinished(book)
                    } label: {
                        Label(
                            book.isFinished ? "Отметить непрочитанной" : "Отметить прочитанной",
                            systemImage: book.isFinished ? "book.closed" : "checkmark.circle"
                        )
                    }
                    
                    Button(role: .destructive) {
                        Haptics.medium()
                        bookToDelete = book
                        showDeleteConfirmation = true
                    } label: {
                        Label("Удалить", systemImage: "trash")
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 100)
    }
    

    
    var floatingAddButton: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Button { showFileImporter = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 60, height: 60)
                        .background(
                            Circle()
                                .fill(Color.blue.gradient)
                                .shadow(color: .blue.opacity(0.4), radius: 10, y: 10)
                        )
                }
                .accessibilityLabel("Добавить книгу")
                .accessibilityHint("Открывает выбор файла для импорта книги")
                .padding(.trailing, 24)
                .padding(.bottom, 24)
            }
        }
    }
    
    var emptyStateView: some View {
        VStack(spacing: 20) {
            Spacer()
            
            Image(systemName: "books.vertical")
                .font(.system(size: 60))
                .foregroundStyle(.secondary.opacity(0.5))
            
            emptyStateText
            
            if searchText.isEmpty && selectedFilter == .all {
                Button { showFileImporter = true } label: {
                    Text("Добавить книгу")
                        .fontWeight(.semibold)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(Color.blue.opacity(0.1))
                        .foregroundColor(.blue)
                        .cornerRadius(20)
                }
                .padding(.top, 10)
            }
            
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
    
    @ViewBuilder
    var emptyStateText: some View {
        VStack(spacing: 8) {
            if !searchText.isEmpty {
                Text("Ничего не найдено")
                    .font(.headline)
                Text("Попробуйте изменить поисковый запрос")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                switch selectedFilter {
                case .reading:
                    Text("Вы пока ничего не читаете")
                        .font(.headline)
                case .finished:
                    Text("Нет прочитанных книг")
                        .font(.headline)
                    Text("Прочитайте книгу более чем на 95%, чтобы она появилась здесь")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                case .all:
                    Text("Библиотека пуста")
                        .font(.headline)
                    Text("Добавьте вашу первую книгу (.fb2)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
    
    @ViewBuilder
    var deleteDialogButtons: some View {
        Button("Удалить", role: .destructive) {
            guard let book = bookToDelete else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                bookManager.deleteBook(book)
            }
            toast = ToastItem(message: "\"\(book.title)\" удалена", type: .success)
            bookToDelete = nil
        }
        Button("Отмена", role: .cancel) { bookToDelete = nil }
    }
}

// MARK: - Actions

private extension LibraryView {
    
    func toggleFinished(_ book: Book) {
        let newPosition: Int
        let message: String
        
        if book.isFinished {
            // Mark as unread - reset position to 0
            newPosition = 0
            message = "Отмечена как непрочитанная"
        } else {
            // Mark as finished - set position to end
            newPosition = book.totalParagraphs
            message = "Отмечена как прочитанная"
        }
        
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            bookManager.saveProgress(for: book.id, position: newPosition, total: book.totalParagraphs)
            updateCachedBooks()
        }
        toast = ToastItem(message: message, type: .success)
    }
    
    func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            Task {
                withAnimation(.easeInOut(duration: 0.2)) { isImporting = true }
                let success = await bookManager.importBook(from: url)
                withAnimation(.easeInOut(duration: 0.2)) { isImporting = false }
                
                let generator = UINotificationFeedbackGenerator()
                if success {
                    generator.notificationOccurred(.success)
                    toast = ToastItem(message: "Книга успешно добавлена!", type: .success)
                } else {
                    generator.notificationOccurred(.error)
                    toast = ToastItem(message: "Не удалось импортировать книгу", type: .error)
                }
            }
        case .failure(let error):
            toast = ToastItem(message: error.localizedDescription, type: .error)
        }
    }
}

// MARK: - FilterChip

private struct FilterChip: View {
    let title: String
    let isSelected: Bool
    var namespace: Namespace.ID
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(.subheadline, design: .rounded))
                .fontWeight(isSelected ? .semibold : .medium)
                .foregroundColor(isSelected ? .white : .primary)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(Color.blue)
                            .matchedGeometryEffect(id: "activeTab", in: namespace)
                    } else {
                        Capsule()
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))
                            .shadow(color: .black.opacity(0.05), radius: 2, y: 1)
                    }
                }
        }
    }
}

// MARK: - HeroBookCard

struct HeroBookCard: View {
    let book: Book
    @EnvironmentObject private var bookManager: BookManager
    @State private var gradientColors: (start: Color, end: Color) = (.blue.opacity(0.6), .purple.opacity(0.6))
    @State private var isAppearing = false
    
    var body: some View {
        cardContent
            .background(gradientBackground)
            .padding(.horizontal)
            .shadow(color: gradientColors.start.opacity(0.4), radius: 20, y: 12)
            .scaleEffect(isAppearing ? 1.0 : 0.95)
            .opacity(isAppearing ? 1.0 : 0)
            .task(id: book.id) {
                await updateGradient()
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                    isAppearing = true
                }
            }
    }
    
    private var gradientBackground: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(
                    colors: [gradientColors.start, gradientColors.end],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                
                // Animated decorative circles
                Circle()
                    .fill(gradientColors.start.opacity(0.5))
                    .frame(width: 220, height: 220)
                    .blur(radius: 70)
                    .position(x: 40, y: 40)
                
                Circle()
                    .fill(gradientColors.end.opacity(0.5))
                    .frame(width: 200, height: 200)
                    .blur(radius: 70)
                    .position(x: proxy.size.width - 40, y: proxy.size.height - 40)
                
                // Subtle noise texture effect
                Circle()
                    .fill(.white.opacity(0.1))
                    .frame(width: 100, height: 100)
                    .blur(radius: 40)
                    .position(x: proxy.size.width / 2, y: 40)
                    
                // Glassmorphism overlay
                Rectangle()
                    .fill(.ultraThinMaterial.opacity(0.3))
            }
        }
        .mask(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
    
    private var cardContent: some View {
        HStack(spacing: 16) {
            BookCoverView(book: book, size: CGSize(width: 70, height: 105))
                .shadow(color: .black.opacity(0.3), radius: 10, y: 8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(.white.opacity(0.2), lineWidth: 1)
                )
            
            VStack(alignment: .leading, spacing: 6) {
                Text(book.title)
                    .font(.title3)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .shadow(color: .black.opacity(0.3), radius: 3)
                    .fixedSize(horizontal: false, vertical: true)
                
                Text(book.author)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
                
                Spacer(minLength: 8)
                
                progressSection
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
        }
        .padding(16)
    }
    
    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(Int(book.progress * 100))%")
                    .font(.caption.bold())
                    .foregroundColor(.white)
                
                Spacer()
                
                // "Continue" badge
                HStack(spacing: 4) {
                    Image(systemName: "play.fill")
                        .font(.caption2)
                    Text("Продолжить")
                        .font(.caption2)
                        .fontWeight(.medium)
                }
                .foregroundColor(.white.opacity(0.9))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.white.opacity(0.2))
                .clipShape(Capsule())
            }
            
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.25))
                    
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [.white, .white.opacity(0.8)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * book.progress)
                        .shadow(color: .white.opacity(0.5), radius: 2)
                }
            }
            .frame(height: 6)
        }
    }
    
    private func updateGradient() async {
        // Always call loadCover(for:) on the main actor
        let image = bookManager.loadCover(for: book)
        if let image,
           let avgColor = image.averageColor() {
            withAnimation(.easeInOut(duration: 0.5)) {
                gradientColors = (Color(avgColor).opacity(0.85), Color(avgColor).opacity(0.5))
            }
        } else {
            let gradient = CoverGradient.generate(for: book)
            withAnimation {
                gradientColors = (gradient.start, gradient.end)
            }
        }
    }
}

// MARK: - BookGridItem


// MARK: - BookListItem

struct BookListItem: View {
    let book: Book
    
    var body: some View {
        HStack(spacing: 16) {
            // Увеличенная обложка
            BookCoverView(book: book, size: CGSize(width: 70, height: 105))
                .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
            
            VStack(alignment: .leading, spacing: 8) {
                // Название книги
                Text(book.title)
                    .font(.system(.headline, design: .rounded))
                    .fontWeight(.bold)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                
                // Автор
                Text(book.author)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                Spacer()
                
                // Прогресс
                if book.progress > 0 {
                    HStack(spacing: 10) {
                        // Кастомный прогресс-бар
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.blue.opacity(0.15))
                                
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [.blue, .blue.opacity(0.7)],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: geo.size.width * book.progress)
                            }
                        }
                        .frame(height: 6)
                        .frame(maxWidth: 100)
                        
                        Text("\(Int(book.progress * 100))%")
                            .font(.caption.bold())
                            .foregroundColor(.blue)
                            .monospacedDigit()
                    }
                }
            }
            .padding(.vertical, 4)
            
            Spacer()
            
            // Статус
            VStack {
                if book.isFinished {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.green, .mint],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                } else {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary.opacity(0.5))
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.primary.opacity(0.04), lineWidth: 1)
        )
    }
}

// MARK: - BookCoverView

struct BookCoverView: View {
    let book: Book
    let size: CGSize
    @EnvironmentObject private var bookManager: BookManager
    @State private var coverImage: UIImage?
    
    var body: some View {
        ZStack {
            if let image = coverImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .clipped()
            } else {
                FallbackCoverView(book: book, size: size)
            }
            
            coverOverlay
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .task(id: book.id) {
            coverImage = nil
            coverImage = bookManager.loadCover(for: book)
        }
    }
    
    private var coverOverlay: some View {
        ZStack {
            // Glare effect
            LinearGradient(
                colors: [.white.opacity(0.15), .clear, .black.opacity(0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .blendMode(.overlay)
            
            // Spine effect
            HStack(spacing: 0) {
                LinearGradient(
                    colors: [.black.opacity(0.5), .black.opacity(0.2), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 8)
                Spacer()
            }
        }
    }
}

// MARK: - FallbackCoverView

private struct FallbackCoverView: View {
    let book: Book
    let size: CGSize
    
    private var palette: (primary: Color, secondary: Color, accent: Color) {
        CoverGradient.getPalette(for: book)
    }
    
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [palette.primary, palette.secondary],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            
            decorativeCircles
            titleContent
        }
    }
    
    private var decorativeCircles: some View {
        ZStack {
            Circle()
                .fill(palette.accent.opacity(0.15))
                .frame(width: size.width * 0.8)
                .offset(x: size.width * 0.3, y: -size.height * 0.2)
                .blur(radius: 20)
            
            Circle()
                .fill(palette.primary.opacity(0.2))
                .frame(width: size.width * 0.6)
                .offset(x: -size.width * 0.2, y: size.height * 0.3)
                .blur(radius: 15)
        }
    }
    
    private var titleContent: some View {
        VStack(spacing: 8) {
            Spacer()
            
            decorativeLine
            
            Text(book.title.prefix(1).uppercased())
                .font(.system(size: size.width * 0.35, weight: .bold, design: .serif))
                .foregroundStyle(
                    .linearGradient(
                        colors: [.white.opacity(0.9), .white.opacity(0.6)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
            
            decorativeLine
            
            Spacer()
            
            Text(book.author.prefix(1).uppercased())
                .font(.system(size: size.width * 0.12, weight: .medium, design: .serif))
                .foregroundColor(.white.opacity(0.5))
                .padding(.bottom, 12)
        }
    }
    
    private var decorativeLine: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(.white.opacity(0.3))
            .frame(width: size.width * 0.4, height: 2)
    }
}

// MARK: - ScaleButtonStyle

struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Preview

#Preview {
    LibraryView()
        .environmentObject(BookManager(modelContainer: AiReaderApp.sharedModelContainer))
        .modelContainer(AiReaderApp.sharedModelContainer)
}
