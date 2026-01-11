import SwiftUI
import UniformTypeIdentifiers
import SwiftData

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

enum LibraryDisplayMode: String, CaseIterable {
    case grid
    case list
    
    var icon: String {
        switch self {
        case .grid: return "square.grid.2x2"
        case .list: return "list.bullet"
        }
    }
}

@MainActor
struct LibraryView: View {
    @EnvironmentObject var bookManager: BookManager
    
    // UI State
    @State private var showFileImporter = false
    @State private var searchText = ""
    @State private var selectedFilter: LibraryFilter = .all
    @State private var sortOption: LibrarySortOption = .recent
    @State private var displayMode: LibraryDisplayMode = .grid
    
    @State private var showAbout = false
    
    @State private var toast: ToastItem?
    @State private var isImporting = false
    @State private var bookToDelete: Book?
    @State private var showDeleteConfirmation = false
    
    @Namespace private var animation
    
    let columns = [
        GridItem(.adaptive(minimum: 150, maximum: 180), spacing: 24, alignment: .top)
    ]
    
    var filteredAndSortedBooks: [Book] {
        var books = bookManager.books
        
        // 1. Filter by Status
        switch selectedFilter {
        case .all:
            break
        case .reading:
            books = books.filter { $0.lastReadDate != nil && !$0.isFinished }
        case .finished:
            books = books.filter { $0.isFinished }
        }
        
        // 2. Filter by Search Text
        if !searchText.isEmpty {
            books = books.filter {
                $0.title.localizedCaseInsensitiveContains(searchText) ||
                $0.author.localizedCaseInsensitiveContains(searchText)
            }
        }
        
        // 3. Sort
        switch sortOption {
        case .recent:
            books.sort { ($0.lastReadDate ?? Date.distantPast) > ($1.lastReadDate ?? Date.distantPast) }
        case .title:
            books.sort { $0.title < $1.title }
        case .author:
            books.sort { $0.author < $1.author }
        case .dateAdded:
            // Assuming default order is order of addition or verify if we have dateAdded.
            // Since we don't have dateAdded in Book model, falling back to reverse index (newest last -> reverse) or implementation detail.
            // For now let's sort by ID creation or just keep order if we assume append.
            // Or better, let's treat "Recent" as `lastReadDate` and "DateAdded" as... actually we lack `dateAdded`.
            // Let's stick to what we have. If `lastReadDate` is nil, it's essentially "new/unread".
            // Let's refine: "Recent" = `lastReadDate`. If we want "Added", we might need to add field or rely on array order.
            // Reverse array for "Newest Added" if array is append-only.
            books.reverse()
        }
        
        return books
    }
    
    var recentlyReadBook: Book? {
        bookManager.books
            .filter { $0.lastReadDate != nil && !$0.isFinished }
            .sorted { $0.lastReadDate! > $1.lastReadDate! }
            .first
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                // Background
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        
                        // Header
                        headerView
                        
                        // Search Bar
                        searchBar
                        
                        // Filter Chips
                        filterChips
                        
                        // Hero Section (Only show if "All" or "Reading" and no search active)
                        if searchText.isEmpty && (selectedFilter == .all || selectedFilter == .reading) {
                            if let lastBook = recentlyReadBook {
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
                        
                        // Library Grid
                        VStack(alignment: .leading, spacing: 16) {
                            HStack {
                                Text(sectionTitle)
                                    .font(.title2)
                                    .fontWeight(.bold)
                                
                                Spacer()
                                
                                HStack(spacing: 16) {
                                    // Display Mode Toggle
                                    Button(action: {
                                        Haptics.selection()
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                            displayMode = displayMode == .grid ? .list : .grid
                                        }
                                    }) {
                                        Image(systemName: displayMode == .grid ? "list.bullet" : "square.grid.2x2")
                                            .font(.title2)
                                            .foregroundColor(.blue)
                                    }
                                    
                                    // Sort Menu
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
                            }
                            .padding(.horizontal)
                            
                            if !filteredAndSortedBooks.isEmpty {
                                if displayMode == .grid {
                                    LazyVGrid(columns: columns, spacing: 30) {
                                        ForEach(Array(filteredAndSortedBooks.enumerated()), id: \.element.id) { index, book in
                                            NavigationLink(destination: ReaderView(book: book)) {
                                                BookGridItem(book: book)
                                            }
                                            .buttonStyle(ScaleButtonStyle())
                                            .transition(.asymmetric(
                                                insertion: .scale(scale: 0.8).combined(with: .opacity),
                                                removal: .opacity
                                            ))
                                            .animation(
                                                .spring(response: 0.4, dampingFraction: 0.7)
                                                .delay(Double(index % 6) * 0.05),
                                                value: filteredAndSortedBooks.count
                                            )
                                            .accessibilityLabel("Открыть \(book.title)")
                                            .accessibilityHint("Автор: \(book.author). Прогресс: \(Int(book.progress * 100)) процентов")
                                            .contextMenu {
                                                Button(role: .destructive) {
                                                    bookToDelete = book
                                                    showDeleteConfirmation = true
                                                } label: {
                                                    Label("Удалить", systemImage: "trash")
                                                }
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 20)
                                    .padding(.bottom, 100)
                                } else {
                                    LazyVStack(spacing: 12) {
                                        ForEach(Array(filteredAndSortedBooks.enumerated()), id: \.element.id) { index, book in
                                            NavigationLink(destination: ReaderView(book: book)) {
                                                BookListItem(book: book)
                                            }
                                            .buttonStyle(ScaleButtonStyle())
                                            .transition(.asymmetric(
                                                insertion: .move(edge: .trailing).combined(with: .opacity),
                                                removal: .opacity
                                            ))
                                            .animation(
                                                .spring(response: 0.4, dampingFraction: 0.7)
                                                .delay(Double(index) * 0.03),
                                                value: filteredAndSortedBooks.count
                                            )
                                            .accessibilityLabel("Открыть \(book.title)")
                                            .accessibilityHint("Автор: \(book.author). Прогресс: \(Int(book.progress * 100)) процентов")
                                            .contextMenu {
                                                Button(role: .destructive) {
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
                            } else {
                                emptyStateView
                            }
                        }
                    }
                    .padding(.top, 10)
                }
                .scrollIndicators(.hidden)
                
                // Floating Action Button
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action: { showFileImporter = true }) {
                            Image(systemName: "plus")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 60, height: 60)
                                .background(
                                    Circle()
                                        .fill(Color.blue.gradient)
                                        .shadow(color: .blue.opacity(0.4), radius: 10, x: 0, y: 10)
                                )
                        }
                        // MARK: - Accessibility (NEW)
                        .accessibilityLabel("Добавить книгу")
                        .accessibilityHint("Открывает выбор файла для импорта книги")
                        .padding(.trailing, 24)
                        .padding(.bottom, 24)
                    }
                }
                
                ImportLoadingOverlay(isPresented: isImporting, message: "Импорт книги...")
            }
            .navigationBarHidden(true)
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [UTType.item],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
            .alert("Ошибка", isPresented: .constant(bookManager.errorMessage != nil), actions: {
                Button("OK") { bookManager.errorMessage = nil }
            }, message: {
                Text(bookManager.errorMessage ?? "")
            })
            .confirmationDialog(
                "Удалить книгу?",
                isPresented: $showDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Удалить", role: .destructive) {
                    if let book = bookToDelete {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            bookManager.deleteBook(book)
                        }
                        toast = ToastItem(message: "\"\(book.title)\" удалена", type: .success)
                    }
                    bookToDelete = nil
                }
                Button("Отмена", role: .cancel) {
                    bookToDelete = nil
                }
            } message: {
                if let book = bookToDelete {
                    Text("\"\(book.title)\" будет удалена из библиотеки.")
                }
            }
        }
        .sheet(isPresented: $showAbout) {
            AboutView()
        }
        .toast($toast)
        .task {
            await bookManager.preloadCovers(for: filteredAndSortedBooks)
        }
        .onChange(of: selectedFilter) { _, _ in
            Task {
                await bookManager.preloadCovers(for: filteredAndSortedBooks)
            }
        }
    }
    
    private var sectionTitle: String {
        switch selectedFilter {
        case .all: return "Моя библиотека"
        case .reading: return "Сейчас читаю"
        case .finished: return "Прочитанные"
        }
    }
    
    private var headerView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(getDateString())
                    .font(.caption)
                    .fontWeight(.semibold)
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
                Text("Folio")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
            }
            Spacer()
            
            // Settings/About Button
            Button(action: { showAbout.toggle() }) {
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
    
    private var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.gray)
            
            TextField("Поиск книги или автора...", text: $searchText)
                .foregroundStyle(.primary)
                .tint(.blue)
            
            if !searchText.isEmpty {
                Button(action: { searchText = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.gray)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.05), radius: 5, x: 0, y: 2)
        .padding(.horizontal)
    }
    
    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 15) {
                ForEach(LibraryFilter.allCases) { filter in
                    Button(action: {
                        Haptics.selection()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            selectedFilter = filter
                        }
                    }) {
                        Text(filter.rawValue)
                            .font(.system(.subheadline, design: .rounded))
                            .fontWeight(selectedFilter == filter ? .semibold : .medium)
                            .foregroundColor(selectedFilter == filter ? .white : .primary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background {
                                if selectedFilter == filter {
                                    Capsule()
                                        .fill(Color.blue)
                                        .matchedGeometryEffect(id: "activeTab", in: animation)
                                } else {
                                    Capsule()
                                        .fill(Color(uiColor: .secondarySystemGroupedBackground))
                                        .shadow(color: .black.opacity(0.05), radius: 2, x: 0, y: 1)
                                }
                            }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 5)
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Spacer()
            
            Image(systemName: "books.vertical")
                .font(.system(size: 60))
                .foregroundStyle(.secondary.opacity(0.5))
            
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
                    default:
                        Text("Библиотека пуста")
                            .font(.headline)
                        Text("Добавьте вашу первую книгу (.fb2)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            
            if searchText.isEmpty && selectedFilter == .all {
                Button(action: { showFileImporter = true }) {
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
    
    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if let url = urls.first {
                Task {
                    // Show loading overlay
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isImporting = true
                    }
                    
                    let success = await bookManager.importBook(from: url)
                    
                    // Hide loading overlay
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isImporting = false
                    }
                    
                    // Show toast feedback
                    if success {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        toast = ToastItem(message: "Книга успешно добавлена!", type: .success)
                    } else {
                        UINotificationFeedbackGenerator().notificationOccurred(.error)
                        toast = ToastItem(message: "Не удалось импортировать книгу", type: .error)
                    }
                }
            }
        case .failure(let error):
            toast = ToastItem(message: error.localizedDescription, type: .error)
        }
    }
    
    private func getDateString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, d MMM"
        formatter.locale = Locale(identifier: "ru_RU")
        return formatter.string(from: Date())
    }
}

struct HeroBookCard: View {
    let book: Book
    @EnvironmentObject var bookManager: BookManager
    @State private var gradientStart: Color = Color.blue.opacity(0.6)
    @State private var gradientEnd: Color = Color.purple.opacity(0.6)
    
    var body: some View {
        ZStack {
            // Animated Mesh Gradient Background
            GeometryReader { geo in
                ZStack {
                    LinearGradient(
                        colors: [gradientStart, gradientEnd],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .animation(.easeInOut(duration: 0.5), value: gradientStart)
                    
                    Circle()
                        .fill(gradientStart.opacity(0.4))
                        .frame(width: 200, height: 200)
                        .blur(radius: 60)
                        .offset(x: -50, y: -50)
                    
                    Circle()
                        .fill(gradientEnd.opacity(0.4))
                        .frame(width: 180, height: 180)
                        .blur(radius: 60)
                        .offset(x: 100, y: 80)
                }
                .mask(RoundedRectangle(cornerRadius: 28, style: .continuous))
            }
            
            // Content
            HStack(spacing: 24) {
                BookCoverView(book: book, size: CGSize(width: 90, height: 135))
                    .shadow(color: .black.opacity(0.25), radius: 12, x: 0, y: 8)
                
                VStack(alignment: .leading, spacing: 6) {
                    
                    Text(book.title)
                        .font(.title3)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .shadow(radius: 2)
                    
                    Text(book.author)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(.white.opacity(0.9))
                        .lineLimit(1)
                    
                    Spacer()
                    
                    // Progress
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(calculatePercent(book))%")
                                .font(.caption.bold())
                                .foregroundColor(.white)
                            Spacer()
                        }
                        
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.3))
                                .frame(height: 5)
                            
                            GeometryReader { progressGeo in
                                Capsule()
                                    .fill(Color.white)
                                    .frame(width: progressGeo.size.width * CGFloat(book.progress), height: 5)
                            }
                        }
                        .frame(height: 5)
                    }
                }
                .padding(.vertical, 8)
            }
            .padding(24)
        }
        .frame(height: 180)
        .padding(.horizontal)
        .shadow(color: gradientStart.opacity(0.3), radius: 15, x: 0, y: 10)
        .task(id: book.id) {
            await updateGradient()
        }
    }
    
    private func updateGradient() async {
        if let image = bookManager.loadCover(for: book),
           let avgColor = image.averageColor() {
            withAnimation(.easeInOut(duration: 0.5)) {
                self.gradientStart = avgColor.opacity(0.8)
                self.gradientEnd = avgColor.opacity(0.4)
            }
        } else {
            // Fallback to default generated gradient
            let gradient = CoverGradient.generate(for: book)
            withAnimation {
                self.gradientStart = gradient.start
                self.gradientEnd = gradient.end
            }
        }
    }
    
    private func calculatePercent(_ book: Book) -> Int {
        return Int(book.progress * 100)
    }
}

struct BookGridItem: View {
    let book: Book
    @EnvironmentObject var bookManager: BookManager
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .topTrailing) {
                BookCoverView(book: book, size: CGSize(width: 160, height: 240))
                    .aspectRatio(2/3, contentMode: .fill)
                    .cornerRadius(16)
                    .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                
                if book.isFinished {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundColor(.green)
                        .background(Circle().fill(Color.white).padding(2))
                        .padding(8)
                }
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(book.title)
                    .font(.system(.subheadline, design: .rounded))
                    .fontWeight(.bold)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(height: 40, alignment: .topLeading)
                
                Text(book.author)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                if book.progress > 0 && !book.isFinished {
                     ProgressView(value: book.progress)
                        .progressViewStyle(LinearProgressViewStyle())
                        .tint(.blue)
                        .scaleEffect(x: 1, y: 2, anchor: .center) // Make it slightly thicker
                        .frame(height: 4)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 4)
        }
    }
}

struct BookListItem: View {
    let book: Book
    @EnvironmentObject var bookManager: BookManager
    
    var body: some View {
        HStack(spacing: 16) {
            // Cover
            BookCoverView(book: book, size: CGSize(width: 60, height: 90))
                .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
            
            // Info
            VStack(alignment: .leading, spacing: 6) {
                Text(book.title)
                    .font(.system(.body, design: .rounded))
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                
                Text(book.author)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                if book.progress > 0 {
                    HStack(spacing: 8) {
                        ProgressView(value: book.progress)
                            .progressViewStyle(LinearProgressViewStyle())
                            .tint(.blue)
                            .frame(maxWidth: 120)
                        
                        Text("\(Int(book.progress * 100))%")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            
            Spacer()
            
            // Status indicator
            if book.isFinished {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundColor(.green)
            } else {
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(.gray.opacity(0.5))
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .cornerRadius(16)
    }
}
struct BookCoverView: View {
    let book: Book
    let size: CGSize
    @EnvironmentObject var bookManager: BookManager
    @State private var coverImage: UIImage?
    
    var body: some View {
        ZStack {
            if let coverImage = coverImage {
                Image(uiImage: coverImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .clipped()
            } else {
                // Premium Fallback Cover
                fallbackCover
            }
            
            // Premium Texture / Glare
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
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .task(id: book.id) {
            coverImage = nil
            let image = bookManager.loadCover(for: book)
            await MainActor.run { self.coverImage = image }
        }
    }
    
    private var fallbackCover: some View {
        let palette = CoverGradient.getPalette(for: book)
        
        return ZStack {
            // Base gradient
            LinearGradient(
                colors: [palette.primary, palette.secondary],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            
            // Decorative circles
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
            
            // Title initial with decorative frame
            VStack(spacing: 8) {
                Spacer()
                
                // Decorative top line
                RoundedRectangle(cornerRadius: 1)
                    .fill(.white.opacity(0.3))
                    .frame(width: size.width * 0.4, height: 2)
                
                // Large initial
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
                
                // Decorative bottom line
                RoundedRectangle(cornerRadius: 1)
                    .fill(.white.opacity(0.3))
                    .frame(width: size.width * 0.4, height: 2)
                
                Spacer()
                
                // Author initial at bottom
                Text(book.author.prefix(1).uppercased())
                    .font(.system(size: size.width * 0.12, weight: .medium, design: .serif))
                    .foregroundColor(.white.opacity(0.5))
                    .padding(.bottom, 12)
            }
        }
    }
}

struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

#Preview {
    LibraryView()
        .environmentObject(BookManager(modelContainer: AiReaderApp.sharedModelContainer))
        .modelContainer(AiReaderApp.sharedModelContainer)
}