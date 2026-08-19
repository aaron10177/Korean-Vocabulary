import SwiftUI
import AVFAudio
import StoreKit
import GoogleMobileAds
// MARK: - APP
@main
struct DeureosseoApp: App {

    init() {
        MobileAds.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

// MARK: - WORD MODEL

struct SavedWord: Identifiable, Codable {
    var id: UUID
    var korean: String
    var definition: String
    var example: String
    var note: String
    var isFavorite: Bool
    var isSelectedForPractice: Bool
    var isLearned: Bool

    init(
        id: UUID = UUID(),
        korean: String,
        definition: String,
        example: String = "",
        note: String = "",
        isFavorite: Bool = false,
        isSelectedForPractice: Bool = true,
        isLearned: Bool = false
    ) {
        self.id = id
        self.korean = korean
        self.definition = definition
        self.example = example
        self.note = note
        self.isFavorite = isFavorite
        self.isSelectedForPractice = isSelectedForPractice
        self.isLearned = isLearned
    }

    // Allows old saved words to load even though
    // isLearned did not exist in the older version.
    enum CodingKeys: String, CodingKey {
        case id
        case korean
        case definition
        case example
        case note
        case isFavorite
        case isSelectedForPractice
        case isLearned
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        korean = try container.decode(String.self, forKey: .korean)
        definition = try container.decode(String.self, forKey: .definition)
        example = try container.decodeIfPresent(String.self, forKey: .example) ?? ""
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        isFavorite = try container.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        isSelectedForPractice = try container.decodeIfPresent(
            Bool.self,
            forKey: .isSelectedForPractice
        ) ?? true
        isLearned = try container.decodeIfPresent(Bool.self, forKey: .isLearned) ?? false
    }
}

// MARK: - MY WORDS FILTER

enum WordLibrarySection: String, CaseIterable, Identifiable {
    case learning = "Learning"
    case learned = "Learned"

    var id: String { rawValue }
}

// MARK: - SAVE FEEDBACK

enum SaveFeedback {
    case normal
    case saved
    case alreadySaved
}

// MARK: - SPEECH

final class KoreanSpeech {
    static let shared = KoreanSpeech()

    private let synthesizer = AVSpeechSynthesizer()

    private init() {}

    func speak(_ text: String) {
        synthesizer.stopSpeaking(at: .immediate)

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ko-KR")
        utterance.rate = 0.42

        synthesizer.speak(utterance)
    }
}

// MARK: - MAIN VIEW

struct ContentView: View {
    @ObservedObject private var purchaseManager = PurchaseManager.shared
    // Lookup
    @State private var koreanWord = ""
    @State private var definition = ""
    @State private var example = ""
    @State private var isLoading = false
    @State private var saveFeedback: SaveFeedback = .normal

    // Words
    @State private var savedWords: [SavedWord] = []
    @State private var wordSearch = ""
    @State private var selectedLibrarySection: WordLibrarySection = .learning
    @State private var editingWord: SavedWord?
    @State private var showingClearAllAlert = false

    // Practice
    @State private var practiceIndex = 0
    @State private var showAnswer = false

    // Keyboard
    @FocusState private var keyboardIsFocused: Bool

    var body: some View {
        TabView {

            // MARK: LOOKUP

            NavigationStack {
                ScrollView {
                    VStack(spacing: 20) {

                        Text("Korean Word")
                            .font(.largeTitle)
                            .bold()

                        TextField(
                            "Type a Korean word",
                            text: $koreanWord
                        )
                        .focused($keyboardIsFocused)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.search)
                        .onSubmit {
                            lookupWord()
                            keyboardIsFocused = false
                        }
                        .onChange(of: koreanWord) {
                            saveFeedback = .normal
                        }

                        Button {
                            lookupWord()
                            keyboardIsFocused = false
                        } label: {
                            Label(
                                "Look Up",
                                systemImage: "magnifyingglass"
                            )
                        }
                        .buttonStyle(.borderedProminent)

                        if isLoading {
                            ProgressView()
                        }

                        if !definition.isEmpty {
                            VStack(alignment: .leading, spacing: 16) {

                                HStack {
                                    Text(koreanWord)
                                        .font(.title)
                                        .bold()

                                    Spacer()

                                    Button {
                                        KoreanSpeech.shared.speak(koreanWord)
                                    } label: {
                                        Image(systemName: "speaker.wave.2.fill")
                                    }
                                }

                                Text(definition)
                                    .font(.title3)

                                if !example.isEmpty {
                                    Divider()

                                    Text("Example")
                                        .font(.headline)

                                    Text(example)
                                }

                                Button {
                                    saveCurrentWord()
                                } label: {
                                    switch saveFeedback {
                                    case .normal:
                                        Label(
                                            "Save Word",
                                            systemImage: "plus.circle.fill"
                                        )

                                    case .saved:
                                        Label(
                                            "Saved",
                                            systemImage: "checkmark.circle.fill"
                                        )

                                    case .alreadySaved:
                                        Label(
                                            "Already Saved",
                                            systemImage: "checkmark.circle.fill"
                                        )
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            .padding()
                            .background(
                                .thinMaterial,
                                in: RoundedRectangle(cornerRadius: 20)
                            )
                        }
                    }
                    .padding()
                }
            }
            .tabItem {
                Label(
                    "Lookup",
                    systemImage: "magnifyingglass"
                )
            }

            // MARK: MY WORDS

            NavigationStack {
                VStack(spacing: 12) {

                    Picker(
                        "Word Library",
                        selection: $selectedLibrarySection
                    ) {
                        ForEach(WordLibrarySection.allCases) { section in
                            Text(section.rawValue)
                                .tag(section)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)

                    HStack {
                        Text(
                            selectedLibrarySection == .learning
                            ? "\(learningWords.count) learning"
                            : "\(learnedWords.count) learned"
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                        Spacer()

                        Text("\(savedWords.count) total")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal)

                    TextField(
                        "Search words",
                        text: $wordSearch
                    )
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal)

                    if selectedLibrarySection == .learning {
                        HStack {

                            Button("Select All") {
                                for index in savedWords.indices
                                where !savedWords[index].isLearned {
                                    savedWords[index].isSelectedForPractice = true
                                }

                                saveWords()
                            }

                            Spacer()

                            Button("Deselect All") {
                                for index in savedWords.indices
                                where !savedWords[index].isLearned {
                                    savedWords[index].isSelectedForPractice = false
                                }

                                saveWords()
                            }

                            Spacer()

                            Button(
                                "Clear All",
                                role: .destructive
                            ) {
                                showingClearAllAlert = true
                            }
                        }
                        .padding(.horizontal)
                    }

                    List {
                        ForEach(filteredLibraryWords) { word in

                            HStack(spacing: 14) {

                                if selectedLibrarySection == .learning {
                                    Button {
                                        togglePracticeSelection(word)
                                    } label: {
                                        Image(
                                            systemName:
                                                word.isSelectedForPractice
                                                ? "checkmark.circle.fill"
                                                : "circle"
                                        )
                                        .font(.title2)
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.title2)
                                        .foregroundStyle(.secondary)
                                }

                                VStack(
                                    alignment: .leading,
                                    spacing: 5
                                ) {
                                    HStack {
                                        Text(word.korean)
                                            .font(.headline)

                                        if word.isFavorite {
                                            Image(systemName: "star.fill")
                                        }
                                    }

                                    Text(word.definition)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)

                                    if !word.note.isEmpty {
                                        Text(word.note)
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer()

                                Button {
                                    KoreanSpeech.shared.speak(word.korean)
                                } label: {
                                    Image(systemName: "speaker.wave.2")
                                }
                                .buttonStyle(.plain)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                editingWord = word
                            }
                            .swipeActions(
                                edge: .leading,
                                allowsFullSwipe: false
                            ) {
                                if word.isLearned {
                                    Button {
                                        reviewAgain(word)
                                    } label: {
                                        Label(
                                            "Review Again",
                                            systemImage: "arrow.counterclockwise"
                                        )
                                    }
                                    .tint(.blue)
                                } else {
                                    Button {
                                        markAsLearned(word)
                                    } label: {
                                        Label(
                                            "Learned",
                                            systemImage: "checkmark.seal"
                                        )
                                    }
                                    .tint(.green)
                                }
                            }
                        }
                        .onDelete { indexSet in
                            deleteFilteredWords(indexSet)
                        }
                    }
                }
                .navigationTitle("My Words")
            }
            .sheet(item: $editingWord) { word in
                EditWordView(word: word) { updatedWord in

                    if let index = savedWords.firstIndex(
                        where: { $0.id == updatedWord.id }
                    ) {
                        savedWords[index] = updatedWord
                        saveWords()
                    }
                }
            }
            .alert(
                "Delete All Words?",
                isPresented: $showingClearAllAlert
            ) {
                Button(
                    "Cancel",
                    role: .cancel
                ) {}

                Button(
                    "Delete All",
                    role: .destructive
                ) {
                    savedWords.removeAll()
                    practiceIndex = 0
                    showAnswer = false
                    saveWords()
                }
            } message: {
                Text(
                    "This will permanently delete both Learning and Learned words."
                )
            }
            .tabItem {
                Label(
                    "My Words",
                    systemImage: "book.fill"
                )
            }

            // MARK: PRACTICE

            NavigationStack {
                VStack(spacing: 25) {

                    Text("Practice")
                        .font(.largeTitle)
                        .bold()

                    Text(
                        "\(selectedPracticeWords.count) selected • \(learnedWords.count) learned"
                    )
                    .foregroundStyle(.secondary)

                    Spacer()

                    if learningWords.isEmpty && !savedWords.isEmpty {

                        VStack(spacing: 18) {
                            Text("🎉")
                                .font(.system(size: 60))

                            Text("All words learned!")
                                .font(.title2)
                                .bold()

                            Text(
                                "Your learned words are saved permanently in My Words. Choose Review Again anytime you want one back in your flashcards."
                            )
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                        }

                    } else if selectedPracticeWords.isEmpty {

                        ContentUnavailableView(
                            "No Practice Words",
                            systemImage: "rectangle.stack",
                            description: Text(
                                learningWords.isEmpty
                                ? "Save some words first."
                                : "Select some Learning words in My Words."
                            )
                        )

                    } else {

                        let word =
                            selectedPracticeWords[
                                practiceIndex %
                                selectedPracticeWords.count
                            ]

                        VStack(spacing: 22) {

                            HStack {
                                Text(word.korean)
                                    .font(
                                        .system(
                                            size: 44,
                                            weight: .bold
                                        )
                                    )

                                Button {
                                    KoreanSpeech.shared.speak(word.korean)
                                } label: {
                                    Image(
                                        systemName: "speaker.wave.2.fill"
                                    )
                                }
                            }

                            if showAnswer {

                                Text(word.definition)
                                    .font(.title3)
                                    .multilineTextAlignment(.center)

                                if !word.example.isEmpty {
                                    Text(word.example)
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.center)
                                }

                                HStack {

                                    Button("Still Learning") {
                                        nextPracticeWord()
                                    }
                                    .buttonStyle(.bordered)

                                    Button("Known") {
                                        markAsLearned(word)
                                    }
                                    .buttonStyle(.borderedProminent)
                                }

                            } else {

                                Button("Reveal Answer") {
                                    showAnswer = true
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                        .padding(30)
                        .frame(maxWidth: 500)
                        .background(
                            .thinMaterial,
                            in: RoundedRectangle(cornerRadius: 24)
                        )
                    }

                    Spacer()
                }
                .padding()
            }
            .tabItem {
                Label(
                    "Practice",
                    systemImage: "brain.head.profile"
                )
            }
            // MARK: SETTINGS

            NavigationStack {
                List {
                    Section("Premium") {
                        if purchaseManager.adsRemoved {
                            Label(
                                "Ads Removed",
                                systemImage: "checkmark.circle.fill"
                            )
                        } else {
                            Button {
                                Task {
                                    await purchaseManager.purchaseRemoveAds()
                                }
                            } label: {
                                HStack {
                                    Label(
                                        "Remove Ads",
                                        systemImage: "nosign"
                                    )

                                    Spacer()

                                    if let product = purchaseManager.removeAdsProduct {
                                        Text(product.price.formatted(.currency(code: product.priceFormatStyle.currencyCode)))
                                            .foregroundStyle(.secondary)
                                    } else {
                                        Text("$2.99")
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }

                        Button("Restore Purchases") {
                            Task {
                                await purchaseManager.restorePurchases()
                            }
                        }
                    }

                    Section("About") {
                        LabeledContent("App", value: "Deureosseo")
                        LabeledContent("Version", value: "1.0")
                    }
                }
                .navigationTitle("Settings")
            }
            .tabItem {
                Label(
                    "Settings",
                    systemImage: "gearshape.fill"
                )
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !purchaseManager.adsRemoved {
                BannerAdView()
                    .frame(height: 50)
            }
        }
        .onAppear {
            loadWords()
        }
    }

    // MARK: - LIBRARY LISTS

    var learningWords: [SavedWord] {
        savedWords.filter {
            !$0.isLearned
        }
    }

    var learnedWords: [SavedWord] {
        savedWords.filter {
            $0.isLearned
        }
    }

    var filteredLibraryWords: [SavedWord] {

        let baseWords: [SavedWord]

        switch selectedLibrarySection {
        case .learning:
            baseWords = learningWords

        case .learned:
            baseWords = learnedWords
        }

        guard !wordSearch.isEmpty else {
            return baseWords
        }

        return baseWords.filter {
            $0.korean.localizedCaseInsensitiveContains(wordSearch)
            ||
            $0.definition.localizedCaseInsensitiveContains(wordSearch)
            ||
            $0.note.localizedCaseInsensitiveContains(wordSearch)
        }
    }

    // MARK: - PRACTICE

    var selectedPracticeWords: [SavedWord] {
        savedWords.filter {
            !$0.isLearned &&
            $0.isSelectedForPractice
        }
    }

    func nextPracticeWord() {
        showAnswer = false

        guard selectedPracticeWords.count > 1 else {
            practiceIndex = 0
            return
        }

        var newIndex = practiceIndex

        while newIndex == practiceIndex {
            newIndex = Int.random(
                in: 0..<selectedPracticeWords.count
            )
        }

        practiceIndex = newIndex
    }

    func markAsLearned(_ word: SavedWord) {
        guard let index = savedWords.firstIndex(
            where: { $0.id == word.id }
        ) else {
            return
        }

        savedWords[index].isLearned = true
        savedWords[index].isSelectedForPractice = false

        practiceIndex = 0
        showAnswer = false

        saveWords()
    }

    func reviewAgain(_ word: SavedWord) {
        guard let index = savedWords.firstIndex(
            where: { $0.id == word.id }
        ) else {
            return
        }

        savedWords[index].isLearned = false
        savedWords[index].isSelectedForPractice = true

        practiceIndex = 0
        showAnswer = false

        saveWords()
    }

    func togglePracticeSelection(_ word: SavedWord) {
        guard let index = savedWords.firstIndex(
            where: { $0.id == word.id }
        ) else {
            return
        }

        savedWords[index].isSelectedForPractice.toggle()

        practiceIndex = 0
        showAnswer = false

        saveWords()
    }

    // MARK: - SAVE WORD

    func saveCurrentWord() {

        let cleanedWord =
            koreanWord.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

        guard !cleanedWord.isEmpty else {
            return
        }

        let alreadyExists =
            savedWords.contains {
                $0.korean
                    .trimmingCharacters(
                        in: .whitespacesAndNewlines
                    )
                    .localizedCaseInsensitiveCompare(cleanedWord)
                == .orderedSame
            }

        if alreadyExists {
            saveFeedback = .alreadySaved

            DispatchQueue.main.asyncAfter(
                deadline: .now() + 1.5
            ) {
                saveFeedback = .normal
            }

            return
        }

        let word = SavedWord(
            korean: cleanedWord,
            definition: definition,
            example: example
        )

        savedWords.append(word)
        saveWords()

        saveFeedback = .saved

        DispatchQueue.main.asyncAfter(
            deadline: .now() + 1.5
        ) {
            saveFeedback = .normal
        }
    }

    // MARK: - DELETE

    func deleteFilteredWords(_ offsets: IndexSet) {

        let wordsToDelete =
            offsets.map {
                filteredLibraryWords[$0]
            }

        for word in wordsToDelete {
            savedWords.removeAll {
                $0.id == word.id
            }
        }

        practiceIndex = 0
        showAnswer = false

        saveWords()
    }

    // MARK: - PERSISTENCE

    func saveWords() {

        if let data =
            try? JSONEncoder()
                .encode(savedWords) {

            UserDefaults.standard.set(
                data,
                forKey: "savedWords"
            )
        }
    }

    func loadWords() {

        guard
            let data = UserDefaults.standard.data(
                forKey: "savedWords"
            ),
            let words = try? JSONDecoder().decode(
                [SavedWord].self,
                from: data
            )
        else {
            return
        }

        savedWords = words

        // MIGRATE THE OLD "KNOWN" SYSTEM
        if let oldLearnedIDs =
            UserDefaults.standard.stringArray(
                forKey: "learnedWordIDs"
            ) {

            let oldIDs =
                Set(
                    oldLearnedIDs.compactMap {
                        UUID(uuidString: $0)
                    }
                )

            for index in savedWords.indices {
                if oldIDs.contains(
                    savedWords[index].id
                ) {
                    savedWords[index].isLearned = true
                    savedWords[index].isSelectedForPractice = false
                }
            }

            UserDefaults.standard.removeObject(
                forKey: "learnedWordIDs"
            )

            saveWords()
        }
    }

    // MARK: - DICTIONARY LOOKUP

    func lookupWord() {

        guard !koreanWord.isEmpty else {
            return
        }

        isLoading = true
        definition = ""
        example = ""
        saveFeedback = .normal

        // KEEP YOUR EXISTING KOREAN DICTIONARY API KEY HERE.
        let apiKey = "0605C249091E9395E49C5FC0C7F751EC"

        let encodedWord =
            koreanWord.addingPercentEncoding(
                withAllowedCharacters: .urlQueryAllowed
            )
            ?? koreanWord

        let urlString =
            "https://krdict.korean.go.kr/api/search?key=\(apiKey)&q=\(encodedWord)&translated=y&trans_lang=1"

        guard let url =
                URL(string: urlString)
        else {
            isLoading = false
            definition = "Invalid request."
            return
        }

        URLSession.shared
            .dataTask(with: url) {
                data,
                response,
                error in

                DispatchQueue.main.async {

                    isLoading = false

                    if let error = error {
                        definition =
                            "Error: \(error.localizedDescription)"
                        return
                    }

                    guard
                        let data = data,
                        let text =
                            String(
                                data: data,
                                encoding: .utf8
                            )
                    else {
                        definition =
                            "No definition found."
                        return
                    }

                    definition =
                        extractXMLValue(
                            from: text,
                            tag: "trans_dfn"
                        )
                        ?? "No English definition found."

                    example =
                        extractXMLValue(
                            from: text,
                            tag: "example"
                        )
                        ?? ""
                }
            }
            .resume()
    }

    // MARK: - XML

    func extractXMLValue(
        from text: String,
        tag: String
    ) -> String? {

        guard
            let start =
                text.range(
                    of: "<\(tag)>"
                ),

            let end =
                text.range(
                    of: "</\(tag)>",
                    range:
                        start.upperBound..<text.endIndex
                )

        else {
            return nil
        }

        return String(
            text[
                start.upperBound
                ..<
                end.lowerBound
            ]
        )
        .replacingOccurrences(
            of: "<![CDATA[",
            with: ""
        )
        .replacingOccurrences(
            of: "]]>",
            with: ""
        )
        .trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }
}

// MARK: - EDIT WORD

struct EditWordView: View {

    @Environment(\.dismiss)
    private var dismiss

    @State private var korean: String
    @State private var definition: String
    @State private var example: String
    @State private var note: String
    @State private var isFavorite: Bool

    let originalWord: SavedWord
    let onSave: (SavedWord) -> Void

    init(
        word: SavedWord,
        onSave: @escaping (SavedWord) -> Void
    ) {

        originalWord = word
        self.onSave = onSave

        _korean =
            State(
                initialValue: word.korean
            )

        _definition =
            State(
                initialValue: word.definition
            )

        _example =
            State(
                initialValue: word.example
            )

        _note =
            State(
                initialValue: word.note
            )

        _isFavorite =
            State(
                initialValue: word.isFavorite
            )
    }

    var body: some View {

        NavigationStack {

            Form {

                Section("Word") {

                    TextField(
                        "Korean word",
                        text: $korean
                    )

                    Button {
                        KoreanSpeech.shared.speak(korean)
                    } label: {
                        Label(
                            "Pronounce",
                            systemImage: "speaker.wave.2"
                        )
                    }
                }

                Section("Definition") {

                    TextField(
                        "Definition",
                        text: $definition,
                        axis: .vertical
                    )
                    .lineLimit(2...6)
                }

                Section("Example") {

                    TextField(
                        "Example sentence",
                        text: $example,
                        axis: .vertical
                    )
                    .lineLimit(2...6)
                }

                Section("Personal Note") {

                    TextField(
                        "Where did you hear this?",
                        text: $note,
                        axis: .vertical
                    )
                    .lineLimit(2...6)
                }

                Section {
                    Toggle(
                        "Favorite",
                        isOn: $isFavorite
                    )
                }

                Section("Status") {
                    Label(
                        originalWord.isLearned
                        ? "Learned"
                        : "Learning",
                        systemImage:
                            originalWord.isLearned
                            ? "checkmark.seal.fill"
                            : "brain.head.profile"
                    )
                }
            }
            .navigationTitle("Edit Word")
            .toolbar {

                ToolbarItem(
                    placement: .cancellationAction
                ) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(
                    placement: .confirmationAction
                ) {
                    Button("Save") {

                        let updatedWord =
                            SavedWord(
                                id: originalWord.id,
                                korean: korean,
                                definition: definition,
                                example: example,
                                note: note,
                                isFavorite: isFavorite,
                                isSelectedForPractice:
                                    originalWord
                                        .isSelectedForPractice,
                                isLearned:
                                    originalWord
                                        .isLearned
                            )

                        onSave(updatedWord)

                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    ContentView()
}
