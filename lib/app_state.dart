import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:archive/archive_io.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart' as pdfx;
import 'package:shared_preferences/shared_preferences.dart';

import 'course.dart';
import 'course_worksheet.dart';
import 'flashcard_decks.dart';
import 'furigana.dart';
import 'models.dart';
import 'review.dart';
import 'services.dart';
import 'theme.dart';
import 'widgets/common.dart';

class AppState extends ChangeNotifier {
  /// Gemini Flash: benchmark trên đề JLPT cho đáp án đúng như các model
  /// mạnh, luôn giải thích bằng tiếng Việt và dịch sát nhất.
  static const defaultAiModelId = 'google/gemini-3.8-flash';
  static const defaultAiModelName = 'Gemini 3.8 Flash';

  /// Tra từ AI trả lời rất ngắn nên dùng model rẻ nhất vẫn đủ chính xác.
  static const defaultDictionaryModelId = 'anthropic/claude-haiku-5.5';
  static const defaultDictionaryModelName = 'Claude Haiku 5.5';

  /// Mặc định khi dùng key Gemini trực tiếp: mọi chức năng dùng 3.8 Flash.
  static const defaultGeminiModelId = 'gemini-3.8-flash';
  static const defaultGeminiModelName = 'Gemini 3.8 Flash';

  static const vercelFastModel = OpenRouterModel(
    id: 'openai/gpt-5.2',
    name: 'GPT-5.2',
    contextLength: 400000,
    vision: true,
    free: false,
  );

  static ({String id, String name}) defaultModelFor(AiModelSlot slot) =>
      slot == AiModelSlot.dictionary
      ? (id: defaultDictionaryModelId, name: defaultDictionaryModelName)
      : (id: defaultAiModelId, name: defaultAiModelName);

  /// Mặc định cũ hay viết giải thích bằng tiếng Nhật; mục nào còn dùng nó
  /// được chuyển một lần sang mặc định mới.
  static const _legacyDefaultModelIds = {'openai/gpt-5.6-luna'};
  static const _defaultModelMigrationKey = 'defaultModelMigratedToGemini';
  static const defaultToolbarTools = <EditorTool>[
    EditorTool.pen,
    EditorTool.highlighter,
    EditorTool.eraser,
    EditorTool.lasso,
    EditorTool.text,
    EditorTool.ruler,
    EditorTool.image,
    EditorTool.dictionary,
    EditorTool.quickDictionary,
    EditorTool.furigana,
    EditorTool.aiDictionary,
    EditorTool.translate,
    EditorTool.explain,
    EditorTool.quickCheck,
    EditorTool.weakness,
  ];

  /// Tools added after a user may already have saved a custom toolbar. They
  /// are shown once so existing users discover them; removing them later is
  /// respected because the introduction flag is stored.
  static const _introducedToolbarTools = <EditorTool>[
    EditorTool.quickCheck,
    EditorTool.lasso,
    EditorTool.text,
    EditorTool.furigana,
  ];
  static const _keyStorageName = 'openrouter_api_key';
  static const _geminiKeyStorageName = 'gemini_api_key';
  static const _vercelKeyStorageName = 'vercel_api_key';
  static const _modelIdsStorageName = 'ai_model_ids';
  static const _modelNamesStorageName = 'ai_model_names';
  static const _savedModelsStorageName = 'ai_saved_models';
  static const _libraryStorageName = 'notebook_library_v2';
  static const _standaloneReviewKey = 'standaloneFlashcardReview';
  static const _backupDirectoryName = 'Backups';
  static const _maxRetainedBackups = 2;
  static const _persistenceDebounce = Duration(seconds: 1);
  static const _preferencesMirrorLimit = 512 * 1024;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  final OpenRouterService aiService = OpenRouterService();
  DictionaryRepository dictionary = LocalDictionaryRepository();
  final OcrService ocr = AppleVisionJapaneseOcrService();

  AppDestination destination = AppDestination.library;
  NotebookData? openNotebook;
  int openPage = 1;
  bool focusSource = false;
  bool autoSave = true;
  static const courseDailyWordGoals = [5, 10, 15, 20];
  int courseDailyWordGoal = 10;

  /// Banner "Hôm nay nên ôn" khi mở app lần đầu trong ngày (Cài đặt).
  bool courseRecapReminder = true;

  /// Nhật ký học khoá N2 (luyện ngữ pháp, tạo trang vở). Lượt học từ vựng
  /// đọc từ báo cáo bộ thẻ, xem [courseStudyLog].
  List<StudyLogEntry> studyLog = [];
  static const _studyLogKey = 'courseStudyLog';
  static const _studyLogLimit = 500;
  bool showSnackbars = true;
  bool pressureEnabled = true;
  bool drawWithFinger = false;
  bool palmRejection = true;
  bool doubleTapEraser = true;
  bool autoReturnToPenAfterAssistiveTool = false;

  /// Nhấc bút sau khi tẩy thì tự chuyển lại về Bút.
  bool returnToPenAfterEraser = false;
  double paperLineOpacity = .09;
  Color paperLineColor = defaultPaperLineColor;
  String studentName = 'Eryk';
  String jlpt = 'N3';
  String explanationLanguage = 'Tiếng Việt';
  TranslationStyle translationStyle = TranslationStyle.balanced;
  AiReasoningEffort reasoningEffort = AiReasoningEffort.high;
  bool showOcrInAiResults = false;

  /// Công cụ Điểm yếu: hiện OCR để người học tự tô cụm cần học trước khi gửi
  /// AI, thay vì để AI tự dò toàn bộ vùng khoanh.
  bool weaknessHighlightMode = true;
  String selectedModelId = defaultAiModelId;
  String selectedModelName = defaultAiModelName;

  /// Per-feature model assignments. The same API key can use different models.
  final Map<AiModelSlot, String> modelIds = {};
  final Map<AiModelSlot, String> modelNames = {};
  List<OpenRouterModel> savedModels = [];
  bool useAiVision = false;

  /// Gọi AI qua OpenRouter, Vercel hoặc thẳng Gemini. Mỗi bên có key, model và danh
  /// sách model đã lưu riêng nên đổi qua lại không mất cấu hình.
  AiProvider aiProvider = AiProvider.openRouter;
  bool aiConnected = false;
  List<OpenRouterModel> availableModels = [];
  List<EditorTool> toolbarTools = List.of(defaultToolbarTools);
  String _apiKey = '';

  AppState() {
    configureAppSnackbars(showSnackbars);
  }

  @override
  void dispose() {
    _persistenceTimer?.cancel();
    for (final timer in _pendingCropDeletes.values) {
      timer.cancel();
    }
    _pendingCropDeletes.clear();
    for (final document in _pdfDocuments.values) {
      unawaited(document.close());
    }
    _pdfDocuments.clear();
    _pdfPageCache.clear();
    _pdfPageInFlight.clear();
    _pdfPageCacheOrder.clear();
    aiService.dispose();
    super.dispose();
  }

  /// User-created notebooks only. The library starts empty on a fresh install.
  final List<NotebookData> notebooks = [];
  final List<FolderData> folders = [];
  String? selectedFolderId;
  String librarySection = 'all';
  String folderSearchQuery = '';
  VoidCallback? _folderUndo;

  final Map<String, List<InkStroke>> strokes = {};
  final Map<String, List<PinnedNote>> pinnedNotes = {};
  final Map<String, int> lastPages = {};

  /// Local images attached to a notebook page (page number -> file paths).
  final Map<String, Map<int, List<String>>> pageImages = {};
  final Map<String, PageImagePlacement> imagePlacements = {};

  /// Hộp văn bản theo trang, cùng khóa "vở:trang" với nét mực.
  final Map<String, List<PageTextBox>> textBoxes = {};
  final Map<String, List<FuriganaMark>> furigana = {};
  int _imagePlacementSequence = 0;
  final Set<String> blankPages = {};
  final Map<String, String> sourceDocuments = {};
  List<WeakPoint> weakPoints = [];
  List<FlashcardDeck> decks = [];
  DeckSession? _standaloneReview;
  DeckSession? get standaloneReview => _standaloneReview;

  /// Trộn ngẫu nhiên thứ tự thẻ khi ôn flashcard (như Quizlet).
  bool flashcardShuffle = false;

  /// Kiểu Quiz lần trước: trường hỏi (rỗng = ngẫu nhiên) và trường đáp.
  Set<QuizField> quizAskFields = {};
  QuizField? quizAnswerField;

  // Cài đặt bút được nhớ giữa các lần mở vở (màu lưu ở dạng đặc, độ đậm
  // riêng).
  Color penColor = AppColors.ink;
  double penOpacity = 1;
  double penWidth = 3;
  PenStyle penStyle = PenStyle.calligraphy;
  Color highlightColor = const Color(0xfff4c542);
  double highlightOpacity = .64;
  double highlightWidth = 22;

  /// Khung toạ độ cố định của trang (nét vẽ, ô chữ tính theo khung này).
  /// Bìa vở dùng nó để thu nhỏ nét đúng tỉ lệ.
  Size get pageCanvasSize => kPageCanvasSize;

  // Kiểu chữ lần gõ gần nhất, dùng cho hộp văn bản tiếp theo.
  double textFontSize = 18;
  Color textColor = AppColors.ink;

  /// Màu tự chọn gần đây, mới nhất trước.
  List<Color> recentColors = [];
  static const _maxRecentColors = 12;
  final ReviewScheduler reviewScheduler = const ReviewScheduler();
  Set<FlashcardField> flashcardFrontFields = {FlashcardField.word};
  Set<FlashcardField> flashcardBackFields = {
    FlashcardField.meaning,
    FlashcardField.reading,
    FlashcardField.hanViet,
  };

  /// Source crops of deleted weak points, kept until the undo window closes.
  final Map<String, Timer> _pendingCropDeletes = {};
  Future<void>? _persistenceInFlight;
  Future<File>? _backupInFlight;
  final Map<String, pdfx.PdfDocument> _pdfDocuments = {};
  final Map<String, Uint8List> _pdfPageCache = {};
  final Map<String, Future<Uint8List?>> _pdfPageInFlight = {};
  final List<String> _pdfPageCacheOrder = [];
  Timer? _persistenceTimer;
  bool _storageReady = false;
  bool _libraryNeedsRecoveryPersistence = false;
  String? lastBackupError;

  bool get hasApiKey => _apiKey.isNotEmpty;
  String get apiKey => _apiKey;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    autoSave = prefs.getBool('autoSave') ?? true;
    final dailyWordGoal = prefs.getInt('courseDailyWordGoal');
    if (courseDailyWordGoals.contains(dailyWordGoal)) {
      courseDailyWordGoal = dailyWordGoal!;
    }
    courseRecapReminder = prefs.getBool('courseRecapReminder') ?? true;
    studyLog = _parseStudyLog(prefs.getString(_studyLogKey));
    showSnackbars = prefs.getBool('showSnackbars') ?? true;
    configureAppSnackbars(showSnackbars);
    pressureEnabled = prefs.getBool('pressureEnabled') ?? true;
    drawWithFinger = prefs.getBool('drawWithFinger') ?? false;
    palmRejection = prefs.getBool('palmRejection') ?? true;
    doubleTapEraser = prefs.getBool('doubleTapEraser') ?? true;
    autoReturnToPenAfterAssistiveTool =
        prefs.getBool('autoReturnToPenAfterAssistiveTool') ?? false;
    returnToPenAfterEraser = prefs.getBool('returnToPenAfterEraser') ?? false;
    paperLineOpacity = (prefs.getDouble('paperLineOpacity') ?? .09).clamp(
      .03,
      .6,
    );
    paperLineColor = Color(
      prefs.getInt('paperLineColor') ?? defaultPaperLineColor.toARGB32(),
    );
    studentName = prefs.getString('studentName') ?? 'Eryk';
    jlpt = prefs.getString('jlpt') ?? 'N3';
    explanationLanguage =
        prefs.getString('explanationLanguage') ?? 'Tiếng Việt';
    translationStyle = TranslationStyle.values.firstWhere(
      (style) => style.name == prefs.getString('translationStyle'),
      orElse: () => TranslationStyle.balanced,
    );
    showOcrInAiResults = prefs.getBool('showOcrInAiResults') ?? false;
    weaknessHighlightMode = prefs.getBool('weaknessHighlightMode') ?? true;
    flashcardFrontFields = _loadFlashcardFields(prefs, 'flashcardFrontFields', {
      FlashcardField.word,
    });
    flashcardBackFields = _loadFlashcardFields(prefs, 'flashcardBackFields', {
      FlashcardField.meaning,
      FlashcardField.reading,
      FlashcardField.hanViet,
    });
    aiProvider = AiProvider.values.firstWhere(
      (provider) => provider.name == prefs.getString('aiProvider'),
      orElse: () => AiProvider.openRouter,
    );
    aiService.provider = aiProvider;
    _loadReasoningEffort(prefs);
    _loadSelectedModel(prefs);
    useAiVision = prefs.getBool('useAiVision') ?? false;
    final savedToolbarTools = prefs.getStringList('editorToolbarTools');
    if (savedToolbarTools != null) {
      toolbarTools = savedToolbarTools
          .map((name) => EditorTool.values.where((tool) => tool.name == name))
          .expand((matches) => matches)
          .toSet()
          .toList();
      if (!toolbarTools.contains(EditorTool.pen)) {
        toolbarTools.insert(0, EditorTool.pen);
      }
      final introduced =
          prefs.getStringList('introducedToolbarTools') ?? const <String>[];
      for (final newTool in _introducedToolbarTools) {
        if (!introduced.contains(newTool.name) &&
            !toolbarTools.contains(newTool)) {
          toolbarTools.add(newTool);
        }
      }
      toolbarTools.sort(
        (a, b) => defaultToolbarTools
            .indexOf(a)
            .compareTo(defaultToolbarTools.indexOf(b)),
      );
    }
    _loadModelAssignments(prefs);
    final migrateDefaultModel =
        !(prefs.getBool(_defaultModelMigrationKey) ?? false) &&
        _replaceLegacyDefaultModel();
    _apiKey = await _readApiKey();
    aiConnected = _apiKey.isNotEmpty && _hasTextAiModel;
    if (migrateDefaultModel) await saveAiSettings(key: '');
    // Mark the migration even when nothing changed, so choosing Luna again
    // later is respected.
    await prefs.setBool(_defaultModelMigrationKey, true);
    final savedWeakPoints = prefs.getString('weakPoints');
    if (savedWeakPoints != null) {
      try {
        weakPoints = _parseWeakPoints(jsonDecode(savedWeakPoints) as List);
      } catch (_) {
        // The library file below carries its own copy of weak points; keep
        // the list empty instead of overwriting user data with samples.
        weakPoints = [];
      }
    } else {
      weakPoints = _seedWeakPoints();
    }
    decks = _parseDecks(prefs.getString('flashcardDecks'));
    final savedReview = prefs.getString(_standaloneReviewKey);
    if (savedReview != null) {
      try {
        _standaloneReview = DeckSession.fromJson(
          jsonDecode(savedReview) as Map<String, dynamic>,
        );
      } catch (_) {
        _standaloneReview = null;
      }
    }
    flashcardShuffle = prefs.getBool('flashcardShuffle') ?? false;
    quizAskFields = {
      for (final name in prefs.getStringList('quizAskFields') ?? const [])
        ...QuizField.values.where((field) => field.name == name),
    };
    quizAnswerField = QuizField.values
        .where((field) => field.name == prefs.getString('quizAnswerField'))
        .firstOrNull;
    _loadPenSettings(prefs);
    final storedStrokes = prefs.getString('strokes');
    if (storedStrokes != null) {
      try {
        final decoded = jsonDecode(storedStrokes) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          // Older builds stored one stroke list per notebook. Preserve those
          // notes on the first page while using page-scoped keys from now on.
          final key = entry.key.contains(':') ? entry.key : '${entry.key}:1';
          strokes[key] = (entry.value as List)
              .map((item) => InkStroke.fromJson(item as Map<String, dynamic>))
              .toList();
        }
      } catch (_) {}
    }
    await _loadLibrary(prefs);
    final relocatedAttachments = await _repairRelocatedAttachmentPaths();
    final repairedAttachments = _ensureLegacyImagePlacements();
    _storageReady = true;
    if (_libraryNeedsRecoveryPersistence) {
      try {
        await flushPersistence();
        _libraryNeedsRecoveryPersistence = false;
      } catch (error) {
        debugPrint('[NoteEryk][Storage] recovery persistence failed: $error');
      }
    } else if (relocatedAttachments || repairedAttachments) {
      schedulePersistence();
    }
    notifyListeners();
    debugPrint(
      '[NoteEryk][AppState] initialized destination=$destination '
      'openNotebook=${openNotebook?.id} hasKey=$hasApiKey '
      'configuredModels=${modelIds.length}',
    );
  }

  Future<void> _loadLibrary(SharedPreferences prefs) async {
    String? fileRaw;
    String? previousRaw;
    String? temporaryRaw;
    // These files only remain after an interrupted atomic replacement. Read
    // each one independently: one corrupt temporary file must not hide a
    // complete previous file.
    try {
      final directory = await getApplicationSupportDirectory();
      final file = File('${directory.path}/notebook_library_v2.json');
      fileRaw = await _readStorageCandidate(file, 'library file');
      previousRaw = await _readStorageCandidate(
        File('${file.path}.previous'),
        'previous recovery file',
      );
      temporaryRaw = await _readStorageCandidate(
        File('${file.path}.tmp'),
        'temporary recovery file',
      );
    } catch (error) {
      debugPrint('[NoteEryk][Storage] storage directory unavailable: $error');
    }
    final preferenceRaw = prefs.getString(_libraryStorageName);
    final committedMirrorMatches = fileRaw != null && fileRaw == preferenceRaw;
    final candidates = <(String, String?)>[
      ('file', fileRaw),
      if (preferenceRaw != fileRaw) ('preferences', preferenceRaw),
      if (!committedMirrorMatches &&
          previousRaw != fileRaw &&
          previousRaw != preferenceRaw)
        ('previous recovery file', previousRaw),
      if (temporaryRaw != fileRaw &&
          temporaryRaw != preferenceRaw &&
          temporaryRaw != previousRaw)
        ('temporary recovery file', temporaryRaw),
    ];
    final decodedCandidates = <({String source, Map<String, dynamic> data})>[];
    for (final (source, raw) in candidates) {
      if (raw == null || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          decodedCandidates.add((source: source, data: decoded));
        }
      } catch (error) {
        debugPrint('[NoteEryk][Storage] $source library load failed: $error');
      }
    }
    if (decodedCandidates.isEmpty) return;
    // The file and SharedPreferences mirror can be one write apart when an
    // update or forced close interrupts persistence. Prefer the snapshot that
    // still contains the most actual notebook content, then use its timestamp
    // as a tie-breaker. This prevents a sparse file (cover only) replacing a
    // complete mirror containing page backgrounds and strokes.
    decodedCandidates.sort((a, b) {
      final score = _safeSnapshotContentScore(
        b.data,
      ).compareTo(_safeSnapshotContentScore(a.data));
      if (score != 0) return score;
      return _snapshotTimestamp(b.data).compareTo(_snapshotTimestamp(a.data));
    });
    for (final selected in decodedCandidates) {
      try {
        _applyLibrarySnapshot(selected.data);
        _libraryNeedsRecoveryPersistence =
            selected.source != 'file' || decodedCandidates.length > 1;
        debugPrint('[NoteEryk][Storage] loaded ${selected.source} snapshot');
        return;
      } catch (error) {
        debugPrint(
          '[NoteEryk][Storage] ${selected.source} snapshot is invalid: $error',
        );
      }
    }
  }

  Future<String?> _readStorageCandidate(File file, String label) async {
    try {
      return await file.exists() ? await file.readAsString() : null;
    } catch (error) {
      debugPrint('[NoteEryk][Storage] $label read failed: $error');
      return null;
    }
  }

  int _safeSnapshotContentScore(Map<String, dynamic> data) {
    try {
      return _snapshotContentScore(data);
    } catch (_) {
      return -1;
    }
  }

  int _snapshotContentScore(Map<String, dynamic> data) {
    int listLength(String key) => (data[key] as List?)?.length ?? 0;
    var score = listLength('notebooks') * 100000;
    score += listLength('weakPoints') * 100;
    score += listLength('blankPages') * 10;
    final strokes = data['strokes'] as Map?;
    if (strokes != null) {
      score += strokes.values.fold<int>(
        0,
        (sum, value) => sum + (value as List).length * 10,
      );
    }
    final images = data['pageImages'] as Map?;
    if (images != null) {
      for (final pages in images.values) {
        if (pages is Map) {
          score += pages.values.fold<int>(
            0,
            (sum, value) => sum + (value as List).length * 20,
          );
        }
      }
    }
    score += ((data['imagePlacements'] as Map?)?.length ?? 0) * 20;
    final textBoxes = data['textBoxes'] as Map?;
    if (textBoxes != null) {
      score += textBoxes.values.fold<int>(
        0,
        (sum, value) => sum + (value as List).length * 10,
      );
    }
    final furigana = data['furigana'] as Map?;
    if (furigana != null) {
      score += furigana.values.fold<int>(
        0,
        (sum, value) => sum + (value as List).length,
      );
    }
    score += ((data['sourceDocuments'] as Map?)?.length ?? 0) * 20;
    score += ((data['pinnedNotes'] as Map?)?.length ?? 0) * 10;
    return score;
  }

  String _snapshotTimestamp(Map<String, dynamic> data) =>
      data['updatedAt']?.toString() ?? '';

  void _applyLibrarySnapshot(Map<String, dynamic> data) {
    // Decode into temporary values first. A corrupt attachment/page entry must
    // not leave half of the in-memory library replaced before we try the
    // SharedPreferences mirror.
    final parsedNotebooks = (data['notebooks'] as List?)
        ?.map((item) => NotebookData.fromJson(item as Map<String, dynamic>))
        .toList();
    final parsedFolders = (data['folders'] as List?)
        ?.map((item) => FolderData.fromJson(item as Map<String, dynamic>))
        .toList();
    final parsedPinned = (data['pinnedNotes'] as Map<String, dynamic>?)?.map(
      (key, value) => MapEntry(
        key,
        (value as List)
            .map((item) => PinnedNote.fromJson(item as Map<String, dynamic>))
            .toList(),
      ),
    );
    final parsedImages = (data['pageImages'] as Map<String, dynamic>?)?.map(
      (notebookId, pages) => MapEntry(
        notebookId,
        (pages as Map<String, dynamic>).map(
          (page, paths) =>
              MapEntry(int.parse(page), List<String>.from(paths as List)),
        ),
      ),
    );
    final parsedPlacements = (data['imagePlacements'] as Map<String, dynamic>?)
        ?.map(
          (key, value) => MapEntry(
            key,
            PageImagePlacement.fromJson(value as Map<String, dynamic>),
          ),
        );
    final parsedBlankPages = List<String>.from(
      data['blankPages'] as List? ?? const [],
    );
    final parsedDocuments = Map<String, String>.from(
      data['sourceDocuments'] as Map? ?? {},
    );
    final rawWeakPoints = data['weakPoints'] as List?;
    final rawDecks = data['flashcardDecks'] as List?;
    final rawStudyLog = data[_studyLogKey] as List?;
    final parsedStandaloneReview = switch (data[_standaloneReviewKey]) {
      final Map<String, dynamic> value => DeckSession.fromJson(value),
      _ => null,
    };
    final parsedTextBoxes = _parseTextBoxes(data['textBoxes'] as Map?);
    final parsedFurigana = _parseFurigana(data['furigana'] as Map?);
    final parsedWeakPoints = rawWeakPoints == null
        ? null
        : _parseWeakPoints(rawWeakPoints);
    final parsedLastPages = (data['lastPages'] as Map?)?.map(
      (key, value) => MapEntry(key.toString(), (value as num).toInt()),
    );
    final parsedStrokes = (data['strokes'] as Map<String, dynamic>?)?.map(
      (key, value) => MapEntry(
        key,
        (value as List)
            .map((item) => InkStroke.fromJson(item as Map<String, dynamic>))
            .toList(),
      ),
    );

    if (parsedNotebooks != null) {
      notebooks
        ..clear()
        ..addAll(parsedNotebooks);
    }
    if (parsedFolders != null) {
      folders
        ..clear()
        ..addAll(parsedFolders);
    }
    if (parsedPinned != null) {
      pinnedNotes
        ..clear()
        ..addAll(parsedPinned);
    }
    if (parsedImages != null) {
      pageImages
        ..clear()
        ..addAll(parsedImages);
    }
    if (parsedPlacements != null) {
      imagePlacements
        ..clear()
        ..addAll(parsedPlacements);
    }
    blankPages
      ..clear()
      ..addAll(parsedBlankPages);
    sourceDocuments
      ..clear()
      ..addAll(parsedDocuments);
    if (parsedWeakPoints != null) {
      weakPoints = parsedWeakPoints;
    }
    if (rawDecks != null) decks = _parseDeckList(rawDecks);
    if (rawStudyLog != null) studyLog = _parseStudyLogList(rawStudyLog);
    _standaloneReview = parsedStandaloneReview;
    if (parsedTextBoxes != null) {
      textBoxes
        ..clear()
        ..addAll(parsedTextBoxes);
    }
    if (parsedFurigana != null) {
      furigana
        ..clear()
        ..addAll(parsedFurigana);
    }
    if (parsedLastPages != null) {
      lastPages
        ..clear()
        ..addAll(parsedLastPages);
    }
    if (parsedStrokes != null) {
      strokes
        ..clear()
        ..addAll(parsedStrokes);
    }
  }

  /// App/container updates can change the absolute prefix of Application
  /// Support while preserving its contents. Older snapshots stored absolute
  /// paths, so recover those references from their stable in-app suffix before
  /// treating the page images as missing.
  Future<bool> _repairRelocatedAttachmentPaths() async {
    try {
      final support = await getApplicationSupportDirectory();
      // Imported PDFs/images are stored in Documents, while rendered repair
      // backgrounds and restored backup files use Application Support. Both
      // directories can keep their contents while the absolute container
      // prefix changes after an iPad update.
      final documents = await getApplicationDocumentsDirectory();
      final roots = <String>{support.path, documents.path};
      final replacements = <String, String>{};
      for (final oldPath in _attachmentPaths().toSet()) {
        if (oldPath.isEmpty || await File(oldPath).exists()) continue;
        final normalized = oldPath.replaceAll('\\', '/');
        String? relative;
        for (final marker in const ['/imports/', '/pdf_backgrounds/']) {
          final index = normalized.indexOf(marker);
          if (index >= 0) {
            relative = normalized.substring(index + 1);
            break;
          }
        }
        if (relative == null) continue;
        for (final root in roots) {
          final candidate = File(
            '$root${Platform.pathSeparator}${relative.replaceAll('/', Platform.pathSeparator)}',
          );
          if (await _isUsableBackupFile(candidate)) {
            replacements[oldPath] = candidate.path;
            break;
          }
        }
      }
      if (replacements.isEmpty) return false;

      for (final pages in pageImages.values) {
        for (final paths in pages.values) {
          for (var index = 0; index < paths.length; index++) {
            paths[index] = replacements[paths[index]] ?? paths[index];
          }
        }
      }
      for (final entry in imagePlacements.entries.toList()) {
        final replacement = replacements[entry.value.path];
        if (replacement != null) {
          imagePlacements[entry.key] = entry.value.copyWith(path: replacement);
        }
      }
      for (final entry in sourceDocuments.entries.toList()) {
        sourceDocuments[entry.key] = replacements[entry.value] ?? entry.value;
      }
      weakPoints = weakPoints.map((point) {
        final replacement = replacements[point.sourceImagePath];
        if (replacement == null) return point;
        final json = point.toJson()..['sourceImagePath'] = replacement;
        return WeakPoint.fromJson(json);
      }).toList();
      debugPrint(
        '[NoteEryk][Storage] repaired ${replacements.length} relocated attachment paths',
      );
      return true;
    } catch (error) {
      debugPrint('[NoteEryk][Storage] attachment relocation failed: $error');
      return false;
    }
  }

  /// Older snapshots can contain page image paths without the placement
  /// records introduced later. In that case the files are present after a
  /// restore, but the editor has nothing to paint and the PDF looks white.
  bool _ensureLegacyImagePlacements() {
    var changed = false;
    pageImages.forEach((notebookId, pages) {
      pages.forEach((page, paths) {
        for (var index = 0; index < paths.length; index++) {
          final imagePath = paths[index];
          final prefix = '$notebookId:$page:';
          final alreadyPlaced = imagePlacements.values.any(
            (placement) =>
                placement.id.startsWith(prefix) && placement.path == imagePath,
          );
          if (alreadyPlaced) continue;
          final rect = paths.length == 1
              ? const Rect.fromLTWH(0, 0, 1, 1)
              : Rect.fromLTWH(
                  .02,
                  index / paths.length + .01,
                  .96,
                  1 / paths.length - .02,
                );
          final id =
              '$notebookId:$page:restored:${DateTime.now().microsecondsSinceEpoch}:${_imagePlacementSequence++}:$index';
          imagePlacements[id] = PageImagePlacement(
            id: id,
            path: imagePath,
            rect: rect,
            isBackground: true,
          );
          changed = true;
        }
      });
    });
    return changed;
  }

  Map<String, Object?> _librarySnapshot() => {
    'version': 2,
    'updatedAt': DateTime.now().toIso8601String(),
    'notebooks': notebooks.map((item) => item.toJson()).toList(),
    'folders': folders.map((item) => item.toJson()).toList(),
    'strokes': strokes.map(
      (key, value) =>
          MapEntry(key, value.map((stroke) => stroke.toJson()).toList()),
    ),
    'pinnedNotes': pinnedNotes.map(
      (key, value) =>
          MapEntry(key, value.map((note) => note.toJson()).toList()),
    ),
    'pageImages': pageImages.map(
      (notebookId, pages) => MapEntry(
        notebookId,
        pages.map(
          (page, paths) => MapEntry(page.toString(), List<String>.of(paths)),
        ),
      ),
    ),
    'imagePlacements': imagePlacements.map(
      (key, value) => MapEntry(key, value.toJson()),
    ),
    'blankPages': blankPages.toList(),
    'sourceDocuments': Map<String, String>.of(sourceDocuments),
    'lastPages': Map<String, int>.of(lastPages),
    'weakPoints': weakPoints.map((item) => item.toJson()).toList(),
    'flashcardDecks': decks.map((deck) => deck.toJson()).toList(),
    _standaloneReviewKey: _standaloneReview?.toJson(),
    _studyLogKey: studyLog.map((entry) => entry.toJson()).toList(),
    'textBoxes': textBoxes.map(
      (key, boxes) => MapEntry(key, boxes.map((box) => box.toJson()).toList()),
    ),
    'furigana': furigana.map(
      (key, marks) =>
          MapEntry(key, marks.map((mark) => mark.toJson()).toList()),
    ),
  };

  void schedulePersistence() {
    if (!autoSave || !_storageReady) return;
    // Writing a full notebook after every pen stroke makes the UI stutter as
    // soon as a notebook has meaningful content. Coalesce a burst of edits,
    // while lifecycle persistence below still flushes immediately.
    _persistenceTimer?.cancel();
    _persistenceTimer = Timer(_persistenceDebounce, () {
      _persistenceTimer = null;
      unawaited(_flushScheduledPersistence());
    });
  }

  Future<void> _flushScheduledPersistence() async {
    try {
      await flushPersistence();
    } catch (error, stackTrace) {
      debugPrint('[NoteEryk][Storage] autosave failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> flushPersistence({bool snapshot = false}) async {
    if (!_storageReady) return;
    _persistenceTimer?.cancel();
    _persistenceTimer = null;
    while (_persistenceInFlight != null) {
      final running = _persistenceInFlight!;
      try {
        await running;
      } catch (_) {
        // Retry below with the newest in-memory snapshot. The earlier caller
        // already reports its own failure.
      }
    }
    final operation = _persistLibrary();
    _persistenceInFlight = operation;
    try {
      await operation;
    } finally {
      if (identical(_persistenceInFlight, operation)) {
        _persistenceInFlight = null;
      }
    }
    if (snapshot) await exportBackupSnapshot();
  }

  Future<void> _persistLibrary() async {
    final snapshot = _librarySnapshot();
    // JSON encoding a long handwriting history is CPU-bound. Run that work
    // outside the UI isolate so Pencil input and scrolling remain responsive.
    final encoded = await _encodeInBackground(snapshot);
    final directory = await getApplicationSupportDirectory();
    final target = File('${directory.path}/notebook_library_v2.json');
    final temporary = File('${target.path}.tmp');
    final previous = File('${target.path}.previous');
    await temporary.writeAsString(encoded, flush: true);
    if (await temporary.length() == 0) {
      throw const FileSystemException(
        'Temporary library file verification failed',
      );
    }
    try {
      // The file plus its previous atomic version is the durable source of
      // truth. Mirroring a large library into UserDefaults doubles iPad I/O
      // and can block the app, so retain the mirror only for small notebooks.
      if (encoded.length <= _preferencesMirrorLimit) {
        final prefs = await SharedPreferences.getInstance();
        final mirrored = await prefs.setString(_libraryStorageName, encoded);
        if (!mirrored) {
          debugPrint('[NoteEryk][Storage] preferences mirror was not accepted');
        }
      }
    } catch (error) {
      debugPrint('[NoteEryk][Storage] preferences mirror failed: $error');
    }
    try {
      if (await previous.exists()) await previous.delete();
      if (await target.exists()) await target.rename(previous.path);
      await temporary.rename(target.path);
      if (await previous.exists()) await previous.delete();
    } catch (error) {
      // Never leave the app without a readable file if replacement is
      // interrupted by an update or process termination.
      if (!await target.exists() && await previous.exists()) {
        try {
          await previous.rename(target.path);
        } catch (_) {}
      }
      rethrow;
    } finally {
      if (await temporary.exists()) {
        try {
          await temporary.delete();
        } catch (_) {}
      }
    }
  }

  Future<File> exportBackupSnapshot() async {
    final running = _backupInFlight;
    if (running != null) return running;
    lastBackupError = null;
    final operation = _exportBackupSnapshot();
    _backupInFlight = operation;
    try {
      return await operation;
    } catch (error) {
      lastBackupError = _readableBackupError(error);
      rethrow;
    } finally {
      if (identical(_backupInFlight, operation)) _backupInFlight = null;
    }
  }

  Future<File> _exportBackupSnapshot() async {
    _ensureLegacyImagePlacements();
    await _validateCurrentPageFilesForBackup();
    final documents = await getApplicationDocumentsDirectory();
    final backups = Directory('${documents.path}/$_backupDirectoryName');
    await backups.create(recursive: true);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '-');
    final target = File('${backups.path}/NoteEryk-$stamp.noteeryk');
    final temporaryTarget = File('${target.path}.tmp');
    final snapshot = _librarySnapshot();
    final attachments = <String, String>{};
    final attachmentFiles = <({String source, String archiveName})>[];
    var attachmentIndex = 0;
    final optionalMissingPaths = <String>{};
    for (final sourcePath in _attachmentPaths().toSet()) {
      final source = File(sourcePath);
      if (!await _isUsableBackupFile(source)) {
        optionalMissingPaths.add(sourcePath);
        continue;
      }
      final filename = source.uri.pathSegments.last;
      final targetName = '${attachmentIndex++}_$filename';
      final archiveName = 'Files/$targetName';
      attachments[sourcePath] = archiveName;
      attachmentFiles.add((source: sourcePath, archiveName: archiveName));
    }
    _removeMissingOptionalPaths(snapshot, optionalMissingPaths);
    snapshot['attachments'] = attachments;
    final manifest = File('${backups.path}/.NoteEryk-$stamp.manifest.tmp');
    ZipFileEncoder? encoder;
    var completed = false;
    try {
      await manifest.writeAsString(
        jsonEncode({
          ...snapshot,
          'format': 'note-eryk-backup',
          'backupVersion': 1,
          'createdAt': DateTime.now().toIso8601String(),
        }),
        flush: true,
      );
      if (await temporaryTarget.exists()) await temporaryTarget.delete();
      encoder = ZipFileEncoder()..create(temporaryTarget.path);
      await encoder.addFile(manifest, 'manifest.json');
      for (final entry in attachmentFiles) {
        await encoder.addFile(File(entry.source), entry.archiveName);
      }
      await encoder.close();
      encoder = null;
      await _validateCreatedBackup(temporaryTarget, attachmentFiles);
      await temporaryTarget.rename(target.path);
      completed = true;
    } finally {
      if (encoder != null) {
        try {
          await encoder.close();
        } catch (_) {}
      }
      if (await manifest.exists()) {
        try {
          await manifest.delete();
        } catch (_) {}
      }
      if (!completed && await temporaryTarget.exists()) {
        try {
          await temporaryTarget.delete();
        } catch (_) {}
      }
    }
    try {
      final snapshots =
          backups
              .listSync()
              .whereType<File>()
              .where((file) => file.path.endsWith('.noteeryk'))
              .toList()
            ..sort(
              (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
            );
      for (final old in snapshots.skip(_maxRetainedBackups)) {
        try {
          await old.delete();
        } catch (error) {
          debugPrint('[NoteEryk][Storage] old backup cleanup failed: $error');
        }
      }
    } catch (error) {
      // The new backup is already verified and safely renamed. Failure to
      // prune an older copy must not turn a successful backup into a failure.
      debugPrint('[NoteEryk][Storage] backup list cleanup failed: $error');
    }
    return target;
  }

  Future<bool> _isUsableBackupFile(File file) async =>
      await file.exists() && await file.length() > 0;

  /// Removes only app-managed files that are no longer referenced by the
  /// current library, plus old generated backups. PDF page rasters are first
  /// detached when their original PDF is available; the editor renders those
  /// pages on demand without lowering source quality.
  Future<({int files, int bytes})> cleanupUnusedStorage() async {
    if (!_storageReady) return (files: 0, bytes: 0);
    final migratedPdf = await _migratePdfBackgroundsToOnDemand();
    final refreshedBackups = migratedPdf
        ? await _refreshBackupsAfterPdfMigration()
        : (files: 0, bytes: 0);
    final referenced = _attachmentPaths()
        .where((path) => path.trim().isNotEmpty)
        .map((path) => File(path).absolute.path)
        .toSet();
    var removedFiles = refreshedBackups.files;
    var removedBytes = refreshedBackups.bytes;

    Future<void> cleanDirectory(Directory directory) async {
      if (!await directory.exists()) return;
      await for (final entity in directory.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File || referenced.contains(entity.absolute.path)) {
          continue;
        }
        try {
          final length = await entity.length();
          await entity.delete();
          removedFiles++;
          removedBytes += length;
        } catch (error) {
          debugPrint(
            '[NoteEryk][Storage] orphan cleanup skipped ${entity.path}: $error',
          );
        }
      }
    }

    final documents = await getApplicationDocumentsDirectory();
    final support = await getApplicationSupportDirectory();
    await cleanDirectory(
      Directory('${documents.path}${Platform.pathSeparator}imports'),
    );
    await cleanDirectory(
      Directory('${support.path}${Platform.pathSeparator}imports'),
    );
    await cleanDirectory(
      Directory('${support.path}${Platform.pathSeparator}pdf_backgrounds'),
    );

    final backups = Directory(
      '${documents.path}${Platform.pathSeparator}$_backupDirectoryName',
    );
    if (await backups.exists()) {
      final snapshots =
          backups
              .listSync()
              .whereType<File>()
              .where((file) => file.path.endsWith('.noteeryk'))
              .toList()
            ..sort(
              (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
            );
      for (final old in snapshots.skip(_maxRetainedBackups)) {
        try {
          final length = await old.length();
          await old.delete();
          removedFiles++;
          removedBytes += length;
        } catch (error) {
          debugPrint('[NoteEryk][Storage] old backup cleanup skipped: $error');
        }
      }
    }
    return (files: removedFiles, bytes: removedBytes);
  }

  Future<({int files, int bytes})> _refreshBackupsAfterPdfMigration() async {
    try {
      // Create one fresh backup from the PDF-native library first. Only after
      // it succeeds are the old raster-heavy backups removed.
      final fresh = await exportBackupSnapshot();
      final backups = Directory(
        '${(await getApplicationDocumentsDirectory()).path}${Platform.pathSeparator}$_backupDirectoryName',
      );
      var files = 0;
      var bytes = 0;
      for (final candidate in backups.listSync().whereType<File>().where(
        (file) => file.path.endsWith('.noteeryk'),
      )) {
        if (candidate.path == fresh.path) continue;
        final length = await candidate.length();
        await candidate.delete();
        files++;
        bytes += length;
      }
      return (files: files, bytes: bytes);
    } catch (error) {
      debugPrint(
        '[NoteEryk][Storage] PDF-native backup refresh skipped: $error',
      );
      return (files: 0, bytes: 0);
    }
  }

  bool _isGeneratedPdfBackgroundPath(String path) {
    final normalized = path.replaceAll('\\', '/').toLowerCase();
    return normalized.contains('/imports/pdf_') ||
        normalized.contains('/pdf_backgrounds/');
  }

  Future<bool> _migratePdfBackgroundsToOnDemand() async {
    final originalPageImages = pageImages.map(
      (notebookId, pages) => MapEntry(
        notebookId,
        pages.map((page, paths) => MapEntry(page, List<String>.of(paths))),
      ),
    );
    final originalPlacements = Map<String, PageImagePlacement>.of(
      imagePlacements,
    );
    final removablePaths = <String>{};
    for (final notebook in notebooks.where((item) => item.isPdf)) {
      final sourcePath = sourceDocuments[notebook.id];
      if (sourcePath == null ||
          !sourcePath.toLowerCase().endsWith('.pdf') ||
          !await File(sourcePath).exists()) {
        continue;
      }
      final pages = pageImages[notebook.id];
      if (pages != null) {
        for (final paths in pages.values) {
          removablePaths.addAll(paths.where(_isGeneratedPdfBackgroundPath));
        }
      }
      for (final placement in imagePlacements.values) {
        if (placement.id.startsWith('${notebook.id}:') &&
            placement.isBackground &&
            _isGeneratedPdfBackgroundPath(placement.path)) {
          removablePaths.add(placement.path);
        }
      }
    }
    if (removablePaths.isEmpty) return false;

    // Never detach a path that is also used by a movable image layer.
    final floatingPaths = imagePlacements.values
        .where((placement) => !placement.isBackground)
        .map((placement) => placement.path)
        .toSet();
    removablePaths.removeWhere(floatingPaths.contains);
    if (removablePaths.isEmpty) return false;

    for (final pages in pageImages.values) {
      for (final paths in pages.values) {
        paths.removeWhere(removablePaths.contains);
      }
    }
    imagePlacements.removeWhere(
      (_, placement) => removablePaths.contains(placement.path),
    );
    notifyListeners();
    try {
      await flushPersistence();
      return true;
    } catch (error) {
      pageImages
        ..clear()
        ..addAll(originalPageImages);
      imagePlacements
        ..clear()
        ..addAll(originalPlacements);
      notifyListeners();
      debugPrint('[NoteEryk][Storage] PDF migration rolled back: $error');
      return false;
    }
  }

  Future<void> _validateCurrentPageFilesForBackup() async {
    final missing = <String>[];
    final requiredPaths = <String>{
      for (final pages in pageImages.values)
        for (final paths in pages.values) ...paths,
      for (final placement in imagePlacements.values) placement.path,
    };
    for (final path in requiredPaths) {
      if (path.isEmpty || !await _isUsableBackupFile(File(path))) {
        missing.add(path);
      }
    }
    if (missing.isNotEmpty) {
      throw StateError(
        'Thiếu ${missing.length} tệp ảnh/trang. Backup đã dừng để tránh tạo bản sao lưu có trang trắng.',
      );
    }

    for (final notebook in notebooks.where((item) => item.isPdf)) {
      final sourcePath = sourceDocuments[notebook.id];
      final hasSource =
          sourcePath != null && await _isUsableBackupFile(File(sourcePath));
      for (var page = 1; page <= notebook.pages; page++) {
        if (blankPages.contains('${notebook.id}:$page')) continue;
        final prefix = '${notebook.id}:$page:';
        final hasBackground = imagePlacements.values.any(
          (placement) =>
              placement.id.startsWith(prefix) &&
              placement.isBackground &&
              File(placement.path).existsSync(),
        );
        if (!hasBackground && !hasSource) {
          throw StateError(
            'Vở "${notebook.title}" thiếu dữ liệu trang $page. Backup đã dừng để không lưu một bản bị trắng trang.',
          );
        }
      }
    }
  }

  void _removeMissingOptionalPaths(
    Map<String, Object?> snapshot,
    Set<String> missingPaths,
  ) {
    final documents = snapshot['sourceDocuments'] as Map<String, String>;
    documents.removeWhere((_, path) => missingPaths.contains(path));
    final points = snapshot['weakPoints'] as List;
    for (final item in points) {
      final point = item as Map<String, dynamic>;
      if (missingPaths.contains(point['sourceImagePath'])) {
        point['sourceImagePath'] = null;
      }
    }
  }

  Future<void> _validateCreatedBackup(
    File backup,
    List<({String source, String archiveName})> attachments,
  ) async {
    if (!await _isUsableBackupFile(backup)) {
      throw StateError('Tệp backup tạo ra bị rỗng.');
    }
    final input = InputFileStream(backup.path);
    try {
      final archive = ZipDecoder().decodeStream(input);
      final manifest = archive.findFile('manifest.json');
      if (manifest == null || manifest.size == 0) {
        throw StateError('Backup thiếu danh mục dữ liệu.');
      }
      final manifestData = jsonDecode(
        utf8.decode(manifest.readBytes() ?? const []),
      );
      if (manifestData is! Map<String, dynamic> ||
          manifestData['format'] != 'note-eryk-backup' ||
          manifestData['backupVersion'] != 1 ||
          (manifestData['attachments'] as Map?)?.length != attachments.length) {
        throw StateError('Danh mục dữ liệu trong backup không hợp lệ.');
      }
      for (final attachment in attachments) {
        final archived = archive.findFile(attachment.archiveName);
        final sourceLength = await File(attachment.source).length();
        final sourceCrc = await _fileCrc32(File(attachment.source));
        if (archived == null ||
            archived.size != sourceLength ||
            archived.crc32 != sourceCrc) {
          throw StateError(
            'Backup thiếu hoặc cắt dở tệp ${attachment.archiveName}.',
          );
        }
      }
    } finally {
      await input.close();
    }
  }

  Future<int> _fileCrc32(File file) async {
    var crc = 0;
    await for (final chunk in file.openRead()) {
      crc = getCrc32(chunk, crc);
    }
    return crc;
  }

  Iterable<String> _attachmentPaths() sync* {
    for (final pages in pageImages.values) {
      for (final paths in pages.values) {
        yield* paths;
      }
    }
    // A placement can survive a legacy migration even when its pageImages
    // index was incomplete. Package it independently so no visible layer is
    // silently omitted from the backup.
    for (final placement in imagePlacements.values) {
      yield placement.path;
    }
    yield* sourceDocuments.values;
    for (final point in weakPoints) {
      final path = point.sourceImagePath;
      if (path != null && path.isNotEmpty) yield path;
    }
  }

  Future<bool> importBackupFile(String path) async {
    lastBackupError = null;
    Directory? restoreDirectory;
    InputFileStream? archiveInput;
    try {
      final input = File(path);
      final isArchive = path.toLowerCase().endsWith('.noteeryk');
      Archive? archive;
      Map<String, dynamic> data;
      if (isArchive) {
        archiveInput = InputFileStream(input.path);
        archive = ZipDecoder().decodeStream(archiveInput);
        final manifest = archive.findFile('manifest.json');
        if (manifest == null || manifest.size == 0) {
          throw const FormatException('Backup thiếu danh mục dữ liệu.');
        }
        data =
            jsonDecode(utf8.decode(manifest.readBytes() ?? const []))
                as Map<String, dynamic>;
      } else {
        data = jsonDecode(await input.readAsString()) as Map<String, dynamic>;
      }
      final backupVersion = data['backupVersion'];
      final libraryVersion = data['version'];
      final supportedLegacyEnvelope =
          backupVersion == null && (libraryVersion == 1 || libraryVersion == 2);
      if (data['format'] != 'note-eryk-backup' ||
          (backupVersion != 1 && !supportedLegacyEnvelope)) {
        throw const FormatException(
          'Định dạng hoặc phiên bản backup không hợp lệ.',
        );
      }
      final library = Map<String, dynamic>.from(data)
        ..remove('format')
        ..remove('backupVersion')
        ..remove('createdAt')
        ..remove('attachments');
      _normalizeAndValidateImportedLibrary(library);
      final attachments = Map<String, dynamic>.from(
        data['attachments'] as Map? ?? const {},
      );
      final requiredPaths = _requiredImportedPagePaths(library);
      final packagedPaths = attachments.keys
          .map((key) => key.toString())
          .toSet();
      final unpackaged = requiredPaths.difference(packagedPaths);
      if (unpackaged.isNotEmpty) {
        throw FormatException(
          'Backup thiếu ${unpackaged.length} ảnh/trang được ghi trong danh mục.',
        );
      }
      _removeUnrestoredOptionalImportedPaths(library, packagedPaths);
      _validateImportedPdfPages(library, packagedPaths);
      if (attachments.isNotEmpty) {
        final support = await getApplicationSupportDirectory();
        final imports = Directory(
          '${support.path}${Platform.pathSeparator}imports',
        );
        restoreDirectory = Directory(
          '${imports.path}${Platform.pathSeparator}restored_${DateTime.now().microsecondsSinceEpoch}',
        );
        await restoreDirectory.create(recursive: true);
        final restoredPaths = <String, String>{};
        var attachmentIndex = 0;
        for (final entry in attachments.entries) {
          if (entry.value is! String) {
            throw const FormatException('Danh mục tệp trong backup bị lỗi.');
          }
          final relative = entry.value as String;
          if (!_isSafeBackupArchivePath(relative)) {
            throw const FormatException(
              'Backup chứa đường dẫn tệp không an toàn.',
            );
          }
          final filename = relative.split('/').last;
          final destination = File(
            '${restoreDirectory.path}${Platform.pathSeparator}${attachmentIndex++}_$filename',
          );
          int expectedLength;
          int? expectedCrc;
          if (archive != null) {
            final archived = archive.findFile(relative);
            if (archived == null || archived.size == 0) {
              throw FormatException('Backup thiếu tệp $relative.');
            }
            expectedLength = archived.size;
            expectedCrc = archived.crc32;
            final output = OutputFileStream(destination.path);
            try {
              archived.writeContent(output);
            } finally {
              await output.close();
            }
          } else {
            final source = File('${input.parent.path}/$relative');
            if (!await _isUsableBackupFile(source)) {
              throw FormatException('Backup thiếu tệp $relative.');
            }
            expectedLength = await source.length();
            await source.copy(destination.path);
          }
          if (!await destination.exists() ||
              await destination.length() != expectedLength) {
            throw FormatException('Tệp $relative bị cắt dở khi khôi phục.');
          }
          if (expectedCrc != null &&
              await _fileCrc32(destination) != expectedCrc) {
            throw FormatException('Tệp $relative bị hỏng trong backup.');
          }
          restoredPaths[entry.key] = destination.path;
        }
        if (restoredPaths.length != attachments.length) {
          throw const FormatException(
            'Backup chưa khôi phục đủ các tệp đính kèm.',
          );
        }
        _replaceBackupPaths(library, restoredPaths);
      }

      // Persist and create a portable rescue copy of the current library
      // before replacing anything. A bad restore can therefore be rolled back
      // without relying on the selected import file.
      await flushPersistence();
      await exportBackupSnapshot();
      final currentSnapshot = _librarySnapshot();
      try {
        _applyLibrarySnapshot(library);
        _ensureLegacyImagePlacements();
        await flushPersistence();
      } catch (_) {
        _applyLibrarySnapshot(currentSnapshot);
        try {
          await flushPersistence();
        } catch (_) {}
        rethrow;
      }
      restoreDirectory = null;
      notifyListeners();
      return true;
    } catch (error) {
      lastBackupError = _readableBackupError(error);
      debugPrint('[NoteEryk][Storage] backup import failed: $error');
      return false;
    } finally {
      await archiveInput?.close();
      final failedRestore = restoreDirectory;
      if (failedRestore != null && await failedRestore.exists()) {
        final parent = failedRestore.parent.absolute.path;
        final expectedParent = Directory(
          '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}imports',
        ).absolute.path;
        if (parent == expectedParent &&
            failedRestore.uri.pathSegments
                .where((segment) => segment.isNotEmpty)
                .last
                .startsWith('restored_')) {
          try {
            await failedRestore.delete(recursive: true);
          } catch (_) {}
        }
      }
    }
  }

  String _readableBackupError(Object error) {
    if (error is FormatException) return error.message.toString();
    if (error is StateError) return error.message.toString();
    return 'Không thể hoàn tất backup. Dữ liệu hiện tại vẫn được giữ nguyên.';
  }

  void _normalizeAndValidateImportedLibrary(Map<String, dynamic> library) {
    if (library['notebooks'] is! List ||
        library['strokes'] is! Map ||
        library['pageImages'] is! Map) {
      throw const FormatException('Backup thiếu dữ liệu thư viện bắt buộc.');
    }
    library.putIfAbsent('folders', () => <dynamic>[]);
    library.putIfAbsent('pinnedNotes', () => <String, dynamic>{});
    library.putIfAbsent('imagePlacements', () => <String, dynamic>{});
    library.putIfAbsent('blankPages', () => <dynamic>[]);
    library.putIfAbsent('sourceDocuments', () => <String, dynamic>{});
    library.putIfAbsent('lastPages', () => <String, dynamic>{});
    library.putIfAbsent('weakPoints', () => <dynamic>[]);
    library.putIfAbsent('flashcardDecks', () => <dynamic>[]);
    library.putIfAbsent('textBoxes', () => <String, dynamic>{});
    library.putIfAbsent('furigana', () => <String, dynamic>{});
  }

  Set<String> _requiredImportedPagePaths(Map<String, dynamic> library) {
    final result = <String>{};
    final images = library['pageImages'] as Map;
    for (final pages in images.values) {
      if (pages is! Map) {
        throw const FormatException('Danh mục ảnh trang trong backup bị lỗi.');
      }
      for (final paths in pages.values) {
        if (paths is! List || paths.any((path) => path is! String)) {
          throw const FormatException(
            'Danh mục ảnh trang trong backup bị lỗi.',
          );
        }
        result.addAll(paths.cast<String>());
      }
    }
    final placements = library['imagePlacements'] as Map;
    for (final value in placements.values) {
      if (value is! Map || value['path'] is! String) {
        throw const FormatException('Vị trí ảnh trong backup bị lỗi.');
      }
      result.add(value['path'] as String);
    }
    result.removeWhere((path) => path.isEmpty);
    return result;
  }

  bool _isSafeBackupArchivePath(String relative) {
    final segments = relative.split('/');
    return relative.startsWith('Files/') &&
        !relative.contains('\\') &&
        segments.length == 2 &&
        segments.every((segment) => segment.isNotEmpty && segment != '..');
  }

  void _removeUnrestoredOptionalImportedPaths(
    Map<String, dynamic> library,
    Set<String> restoredOriginalPaths,
  ) {
    final documents = library['sourceDocuments'] as Map;
    documents.removeWhere(
      (_, path) => path is! String || !restoredOriginalPaths.contains(path),
    );
    final points = library['weakPoints'] as List;
    for (final item in points) {
      if (item is! Map<String, dynamic>) continue;
      final path = item['sourceImagePath'];
      if (path is String && !restoredOriginalPaths.contains(path)) {
        item['sourceImagePath'] = null;
      }
    }
  }

  void _validateImportedPdfPages(
    Map<String, dynamic> library,
    Set<String> packagedPaths,
  ) {
    final importedNotebooks = (library['notebooks'] as List).map(
      (item) => NotebookData.fromJson(item as Map<String, dynamic>),
    );
    final blanks = Set<String>.from(library['blankPages'] as List);
    final documents = library['sourceDocuments'] as Map;
    final placements = library['imagePlacements'] as Map;
    final images = library['pageImages'] as Map;
    for (final notebook in importedNotebooks.where((item) => item.isPdf)) {
      final source = documents[notebook.id];
      final hasSource = source is String && packagedPaths.contains(source);
      final notebookPages = images[notebook.id] as Map?;
      for (var page = 1; page <= notebook.pages; page++) {
        if (blanks.contains('${notebook.id}:$page')) continue;
        final prefix = '${notebook.id}:$page:';
        final hasPlacement = placements.entries.any((entry) {
          final value = entry.value;
          return entry.key.toString().startsWith(prefix) &&
              value is Map &&
              value['isBackground'] == true &&
              packagedPaths.contains(value['path']);
        });
        final legacyPaths = notebookPages?[page.toString()] as List?;
        final hasLegacyPage = legacyPaths?.any(packagedPaths.contains) ?? false;
        if (!hasPlacement && !hasLegacyPage && !hasSource) {
          throw FormatException(
            'Backup thiếu dữ liệu trang $page của vở "${notebook.title}".',
          );
        }
      }
    }
  }

  void _replaceBackupPaths(
    Map<String, dynamic> library,
    Map<String, String> replacements,
  ) {
    final images = library['pageImages'] as Map<String, dynamic>?;
    images?.forEach((_, pages) {
      (pages as Map<String, dynamic>).forEach((_, paths) {
        final list = paths as List;
        for (var index = 0; index < list.length; index++) {
          list[index] = replacements[list[index]] ?? list[index];
        }
      });
    });
    final placements = library['imagePlacements'] as Map<String, dynamic>?;
    placements?.forEach((_, value) {
      final placement = value as Map<String, dynamic>;
      final path = placement['path'];
      if (path is String && replacements.containsKey(path)) {
        placement['path'] = replacements[path];
      }
    });
    final documents = library['sourceDocuments'] as Map<String, dynamic>?;
    documents?.forEach((key, value) {
      if (value is String && replacements.containsKey(value)) {
        documents[key] = replacements[value];
      }
    });
    final points = library['weakPoints'] as List?;
    points?.forEach((item) {
      final point = item as Map<String, dynamic>;
      final path = point['sourceImagePath'];
      if (path is String && replacements.containsKey(path)) {
        point['sourceImagePath'] = replacements[path];
      }
    });
  }

  List<WeakPoint> _seedWeakPoints() => [
    WeakPoint(
      id: 'w1',
      title: 'わけではない / わけがない',
      kind: WeaknessKind.grammar,
      content: 'Phân biệt hai mẫu phủ định dễ nhầm.',
      reminder: 'Hay nhầm nghĩa hai mẫu này.',
      note: 'Ôn lại ví dụ vào cuối tuần.',
      tags: ['N3', 'dễ nhầm'],
      notebookId: 'n3',
      notebookTitle: 'N3 Grammar',
      page: 12,
      ocrText: '〜わけではない = không hẳn là / không có nghĩa là',
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    WeakPoint(
      id: 'w2',
      title: '使役受身',
      kind: WeaknessKind.grammar,
      content: 'Cách chia thể sai khiến bị động.',
      reminder: 'Hay quên cách chia động từ nhóm I.',
      note: '',
      tags: ['N3'],
      notebookId: 'n3',
      notebookTitle: 'N3 Grammar',
      page: 18,
      ocrText: '使役受身',
      createdAt: DateTime.now().subtract(const Duration(days: 3)),
    ),
    WeakPoint(
      id: 'w3',
      title: '認識【にんしき】',
      kind: WeaknessKind.vocabulary,
      content: 'Nhận thức, nhận biết.',
      reminder: 'Hay quên cách đọc にんしき.',
      note: '',
      tags: ['N2'],
      notebookId: 'soumatome',
      notebookTitle: 'Từ vựng Soumatome',
      page: 34,
      ocrText: '認識',
      createdAt: DateTime.now().subtract(const Duration(days: 5)),
    ),
    WeakPoint(
      id: 'w4',
      title: '尊重【そんちょう】',
      kind: WeaknessKind.vocabulary,
      content: 'Tôn trọng, coi trọng.',
      reminder: 'Dễ nhầm với 重視.',
      note: '',
      tags: ['N3'],
      notebookId: 'shinkanzen',
      notebookTitle: 'Shinkanzen PDF',
      page: 12,
      ocrText: '彼の意見を尊重しながら、もう一度検討する必要がある。',
      createdAt: DateTime.now().subtract(const Duration(days: 8)),
    ),
  ];

  void goTo(AppDestination value) {
    debugPrint('[NoteEryk][Navigation] goTo $destination -> $value');
    destination = value;
    openNotebook = null;
    focusSource = false;
    notifyListeners();
  }

  void open(NotebookData notebook, {int? page, bool source = false}) {
    debugPrint(
      '[NoteEryk][Navigation] open notebook=${notebook.id} page=$page source=$source',
    );
    openNotebook = notebook;
    // A newly created notebook has one blank page. Clamp the requested page
    // so it can never open on a non-existent page (the old default of 12
    // made a one-page notebook appear to start at page 12).
    final remembered = lastPages[notebook.id] ?? 1;
    openPage = (page ?? remembered).clamp(1, notebook.pages);
    lastPages[notebook.id] = openPage;
    focusSource = source;
    notifyListeners();
    schedulePersistence();
  }

  void goToPage(int page) {
    if (openNotebook == null) return;
    openPage = page.clamp(1, openNotebook!.pages);
    lastPages[openNotebook!.id] = openPage;
    focusSource = false;
    debugPrint('[NoteEryk][Pages] goToPage $openPage');
    notifyListeners();
    schedulePersistence();
  }

  void closeEditor() {
    debugPrint('[NoteEryk][Navigation] closeEditor');
    openNotebook = null;
    focusSource = false;
    notifyListeners();
  }

  void addNotebook(NotebookData notebook) {
    notebooks.add(notebook);
    notifyListeners();
    schedulePersistence();
  }

  Future<Directory> notebookImportDirectory() async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(
      '${documents.path}${Platform.pathSeparator}imports',
    );
    return directory.create(recursive: true);
  }

  NotebookData addImportedNotebook({
    required String title,
    required String type,
    required List<String> imagePaths,
    required bool imagesOnSeparatePages,
    String? sourceDocument,
    int pdfPages = 0,
  }) {
    final separatePages = pdfPages > 0 || imagesOnSeparatePages;
    final pageCount = pdfPages > 0
        ? pdfPages + imagePaths.length
        : separatePages && imagePaths.isNotEmpty
        ? imagePaths.length
        : 1;
    final notebook = NotebookData(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: title,
      type: type,
      pages: pageCount,
      color: AppColors.primary,
      folderId: selectedFolderId,
      paperStyle: PaperStyle.blank,
    );
    addNotebook(notebook);
    if (sourceDocument != null) {
      attachSourceDocument(notebook.id, sourceDocument);
    }
    if (separatePages) {
      for (final (index, path) in imagePaths.indexed) {
        attachImages(notebook.id, pdfPages + index + 1, [path]);
      }
    } else {
      attachImages(notebook.id, 1, imagePaths);
    }
    return notebook;
  }

  final _creatingWorksheets = <int, Future<NotebookData>>{};

  Future<NotebookData> courseWorksheet(CourseLesson lesson) async {
    final existing = notebooks
        .where(
          (notebook) =>
              !notebook.isTrashed && notebook.title == lesson.studyTitle,
        )
        .firstOrNull;
    if (existing != null) return existing;
    final pending = _creatingWorksheets.putIfAbsent(
      lesson.id,
      () => _createCourseWorksheet(lesson),
    );
    try {
      return await pending;
    } finally {
      if (identical(_creatingWorksheets[lesson.id], pending)) {
        _creatingWorksheets.remove(lesson.id);
      }
    }
  }

  Future<NotebookData> _createCourseWorksheet(CourseLesson lesson) async {
    final pages = await renderLessonWorksheet(lesson);
    if (pages.isEmpty) throw StateError('Bài học không có từ vựng');
    final directory = await notebookImportDirectory();
    final prefix = 'n2_${lesson.id}_${DateTime.now().microsecondsSinceEpoch}';
    final images = <File>[];
    try {
      for (final (index, page) in pages.indexed) {
        final file = File(
          '${directory.path}${Platform.pathSeparator}${prefix}_${index + 1}.png',
        );
        images.add(file);
        await file.writeAsBytes(page, flush: true);
      }
    } catch (_) {
      for (final file in images) {
        await file.delete().catchError((_) => file);
      }
      rethrow;
    }
    final notebook = addImportedNotebook(
      title: lesson.studyTitle,
      type: 'Vở ghi',
      imagePaths: images.map((file) => file.path).toList(),
      imagesOnSeparatePages: true,
    );
    logCourseStudy(
      StudyLogEntry(
        at: DateTime.now(),
        lessonId: lesson.id,
        kind: StudyLogEntry.worksheet,
        count: lesson.words.length,
        correct: 0,
      ),
    );
    return notebook;
  }

  bool get canUndoFolderAction => _folderUndo != null;

  void undoFolderAction() {
    final undo = _folderUndo;
    _folderUndo = null;
    undo?.call();
    if (undo != null) {
      notifyListeners();
      schedulePersistence();
    }
  }

  void _captureFolderUndo() {
    final oldFolders = List<FolderData>.of(folders);
    final oldNotebooks = List<NotebookData>.of(notebooks);
    _folderUndo = () {
      folders
        ..clear()
        ..addAll(oldFolders);
      notebooks
        ..clear()
        ..addAll(oldNotebooks);
    };
  }

  FolderData? folderById(String? id) => id == null
      ? null
      : folders
            .where((folder) => folder.id == id && !folder.isTrashed)
            .firstOrNull;

  List<FolderData> childFolders(String? parentId) {
    final children = folders
        .where((folder) => folder.parentId == parentId && !folder.isTrashed)
        .toList();
    children.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return children;
  }

  Set<String> folderTreeIds(String folderId) {
    final ids = <String>{folderId};
    var changed = true;
    while (changed) {
      changed = false;
      for (final folder in folders) {
        if (folder.parentId != null &&
            ids.contains(folder.parentId) &&
            ids.add(folder.id)) {
          changed = true;
        }
      }
    }
    return ids;
  }

  int folderNoteCount(String? folderId) {
    if (folderId == null) {
      return notebooks.where((note) => !note.isTrashed).length;
    }
    final ids = folderTreeIds(folderId);
    return notebooks
        .where((note) => !note.isTrashed && ids.contains(note.folderId))
        .length;
  }

  List<NotebookData> notesInFolder(String? folderId) {
    final ids = folderId == null ? null : folderTreeIds(folderId);
    return notebooks
        .where(
          (note) =>
              !note.isTrashed && (ids == null || ids.contains(note.folderId)),
        )
        .toList();
  }

  List<NotebookData> favoriteNotes() {
    final pinnedFolders = folders
        .where((folder) => folder.isPinned && !folder.isTrashed)
        .map((folder) => folder.id)
        .toSet();
    return notebooks
        .where(
          (note) =>
              !note.isTrashed &&
              (note.isPinned ||
                  (note.folderId != null &&
                      pinnedFolders.any(
                        (folderId) =>
                            folderTreeIds(folderId).contains(note.folderId),
                      ))),
        )
        .toList();
  }

  void selectFolder(String? folderId) {
    selectedFolderId = folderId;
    librarySection = 'all';
    if (openNotebook != null) openNotebook = null;
    destination = AppDestination.library;
    notifyListeners();
  }

  void selectLibrarySection(String section) {
    librarySection = section;
    selectedFolderId = null;
    if (openNotebook != null) openNotebook = null;
    destination = AppDestination.library;
    notifyListeners();
  }

  void setFolderSearchQuery(String value) {
    folderSearchQuery = value;
    notifyListeners();
  }

  void createFolder(String name, {String? parentId}) {
    final clean = name.trim();
    if (clean.isEmpty || (parentId != null && folderById(parentId) == null)) {
      return;
    }
    _captureFolderUndo();
    folders.add(
      FolderData(id: _nextFolderId(), name: clean, parentId: parentId),
    );
    notifyListeners();
    schedulePersistence();
  }

  String _nextFolderId() {
    final base = 'folder_${DateTime.now().microsecondsSinceEpoch}';
    var candidate = base;
    var suffix = 1;
    while (folders.any((folder) => folder.id == candidate)) {
      candidate = '${base}_${suffix++}';
    }
    return candidate;
  }

  void renameFolder(String id, String name) {
    final clean = name.trim();
    final index = folders.indexWhere((folder) => folder.id == id);
    if (index < 0 || clean.isEmpty) return;
    _captureFolderUndo();
    folders[index] = folders[index].copyWith(name: clean);
    notifyListeners();
    schedulePersistence();
  }

  void updateFolderAppearance(String id, {int? color, int? iconCodePoint}) {
    final index = folders.indexWhere((folder) => folder.id == id);
    if (index < 0) return;
    _captureFolderUndo();
    folders[index] = folders[index].copyWith(
      color: color,
      iconCodePoint: iconCodePoint,
    );
    notifyListeners();
    schedulePersistence();
  }

  void toggleFolderExpanded(String id) {
    final index = folders.indexWhere((folder) => folder.id == id);
    if (index < 0) return;
    folders[index] = folders[index].copyWith(
      isExpanded: !folders[index].isExpanded,
    );
    notifyListeners();
    schedulePersistence();
  }

  void pinFolder(String id) {
    final index = folders.indexWhere((folder) => folder.id == id);
    if (index < 0) return;
    _captureFolderUndo();
    folders[index] = folders[index].copyWith(
      isPinned: !folders[index].isPinned,
    );
    notifyListeners();
    schedulePersistence();
  }

  bool moveFolder(String id, String? parentId) {
    final index = folders.indexWhere((folder) => folder.id == id);
    if (index < 0 || id == parentId) return false;
    if (folders[index].isTrashed || folders[index].parentId == parentId) {
      return false;
    }
    if (parentId != null && folderById(parentId) == null) {
      return false;
    }
    if (parentId != null && folderTreeIds(id).contains(parentId)) return false;
    _captureFolderUndo();
    folders[index] = parentId == null
        ? folders[index].copyWith(clearParent: true)
        : folders[index].copyWith(parentId: parentId);
    notifyListeners();
    schedulePersistence();
    return true;
  }

  bool moveNotebookToFolder(String notebookId, String? folderId) {
    final index = notebooks.indexWhere((note) => note.id == notebookId);
    if (index < 0 || (folderId != null && folderById(folderId) == null)) {
      return false;
    }
    if (notebooks[index].isTrashed || notebooks[index].folderId == folderId) {
      return false;
    }
    _captureFolderUndo();
    notebooks[index] = folderId == null
        ? notebooks[index].copyWith(clearFolder: true)
        : notebooks[index].copyWith(folderId: folderId);
    if (openNotebook?.id == notebookId) openNotebook = notebooks[index];
    notifyListeners();
    schedulePersistence();
    return true;
  }

  bool moveNotebooksToFolder(Iterable<String> notebookIds, String? folderId) {
    final ids = notebookIds.toSet();
    if (ids.isEmpty ||
        (folderId != null && folderById(folderId) == null) ||
        !notebooks.any(
          (note) =>
              ids.contains(note.id) &&
              !note.isTrashed &&
              note.folderId != folderId,
        )) {
      return false;
    }
    _captureFolderUndo();
    for (var index = 0; index < notebooks.length; index++) {
      if (!ids.contains(notebooks[index].id) ||
          notebooks[index].isTrashed ||
          notebooks[index].folderId == folderId) {
        continue;
      }
      notebooks[index] = folderId == null
          ? notebooks[index].copyWith(clearFolder: true)
          : notebooks[index].copyWith(folderId: folderId);
    }
    final openId = openNotebook?.id;
    if (openId != null && ids.contains(openId)) {
      openNotebook = notebooks.where((note) => note.id == openId).firstOrNull;
    }
    notifyListeners();
    schedulePersistence();
    return true;
  }

  bool moveNotebooksToTrash(Iterable<String> notebookIds) {
    final ids = notebookIds.toSet();
    if (ids.isEmpty ||
        !notebooks.any((note) => ids.contains(note.id) && !note.isTrashed)) {
      return false;
    }
    _captureFolderUndo();
    for (var index = 0; index < notebooks.length; index++) {
      if (ids.contains(notebooks[index].id) && !notebooks[index].isTrashed) {
        notebooks[index] = notebooks[index].copyWith(isTrashed: true);
      }
    }
    final openId = openNotebook?.id;
    if (openId != null && ids.contains(openId)) openNotebook = null;
    notifyListeners();
    schedulePersistence();
    return true;
  }

  bool restoreNotebooksFromTrash(Iterable<String> notebookIds) {
    final ids = notebookIds.toSet();
    if (ids.isEmpty ||
        !notebooks.any((note) => ids.contains(note.id) && note.isTrashed)) {
      return false;
    }
    _captureFolderUndo();
    for (var index = 0; index < notebooks.length; index++) {
      if (ids.contains(notebooks[index].id) && notebooks[index].isTrashed) {
        notebooks[index] = notebooks[index].copyWith(isTrashed: false);
      }
    }
    notifyListeners();
    schedulePersistence();
    return true;
  }

  void pinNotebook(String notebookId) {
    final index = notebooks.indexWhere((note) => note.id == notebookId);
    if (index < 0) return;
    _captureFolderUndo();
    notebooks[index] = notebooks[index].copyWith(
      isPinned: !notebooks[index].isPinned,
    );
    if (openNotebook?.id == notebookId) openNotebook = notebooks[index];
    notifyListeners();
    schedulePersistence();
  }

  /// Updates content tags without changing the notebook's single folder
  /// location. Tags are kept as a de-duplicated, trimmed list.
  void setNotebookTags(String notebookId, Iterable<String> values) {
    final index = notebooks.indexWhere((note) => note.id == notebookId);
    if (index < 0) return;
    final tags = <String>{
      for (final value in values)
        if (value.trim().isNotEmpty) value.trim(),
    }.toList();
    _captureFolderUndo();
    notebooks[index] = notebooks[index].copyWith(tags: tags);
    if (openNotebook?.id == notebookId) openNotebook = notebooks[index];
    notifyListeners();
    schedulePersistence();
  }

  void deleteFolder(String id, {required bool moveToTrash}) {
    final folder = folderById(id);
    if (folder == null) return;
    _captureFolderUndo();
    final ids = folderTreeIds(id);
    if (moveToTrash) {
      for (var index = 0; index < notebooks.length; index++) {
        if (ids.contains(notebooks[index].folderId)) {
          notebooks[index] = notebooks[index].copyWith(isTrashed: true);
        }
      }
      for (var index = 0; index < folders.length; index++) {
        if (ids.contains(folders[index].id)) {
          folders[index] = folders[index].copyWith(isTrashed: true);
        }
      }
    } else {
      final parentId = folder.parentId;
      for (var index = 0; index < notebooks.length; index++) {
        if (ids.contains(notebooks[index].folderId)) {
          notebooks[index] = parentId == null
              ? notebooks[index].copyWith(clearFolder: true)
              : notebooks[index].copyWith(folderId: parentId);
        }
      }
      folders.removeWhere((item) => ids.contains(item.id));
    }
    if (selectedFolderId != null && ids.contains(selectedFolderId)) {
      selectedFolderId = folder.parentId;
    }
    final openId = openNotebook?.id;
    if (openId != null) {
      openNotebook = notebooks.where((note) => note.id == openId).firstOrNull;
    }
    notifyListeners();
    schedulePersistence();
  }

  void updateNotebook(NotebookData notebook) {
    final index = notebooks.indexWhere((item) => item.id == notebook.id);
    if (index < 0) return;
    notebooks[index] = notebook;
    if (openNotebook?.id == notebook.id) openNotebook = notebook;
    notifyListeners();
    schedulePersistence();
  }

  void removeNotebook(String notebookId) {
    notebooks.removeWhere((item) => item.id == notebookId);
    strokes.removeWhere(
      (key, _) => key == notebookId || key.startsWith('$notebookId:'),
    );
    textBoxes.removeWhere((key, _) => key.startsWith('$notebookId:'));
    furigana.removeWhere((key, _) => key.startsWith('$notebookId:'));
    pinnedNotes.remove(notebookId);
    pageImages.remove(notebookId);
    imagePlacements.removeWhere(
      (_, value) => value.id.startsWith('$notebookId:'),
    );
    sourceDocuments.remove(notebookId);
    debugPrint('[NoteEryk][Library] removeNotebook $notebookId');
    notifyListeners();
    schedulePersistence();
  }

  void addPage(String notebookId, {bool blank = false}) {
    final index = notebooks.indexWhere((item) => item.id == notebookId);
    if (index < 0) return;
    final updated = notebooks[index].copyWith(
      pages: notebooks[index].pages + 1,
    );
    notebooks[index] = updated;
    if (openNotebook?.id == notebookId) {
      openNotebook = updated;
      openPage = updated.pages;
    }
    if (blank) blankPages.add('$notebookId:${updated.pages}');
    debugPrint(
      '[NoteEryk][Pages] addPage notebook=$notebookId page=${updated.pages} blank=$blank',
    );
    notifyListeners();
    schedulePersistence();
  }

  List<String> imagesForPage(String notebookId, int page) =>
      pageImages[notebookId]?[page] ?? const [];

  /// Renders only the visible PDF page. The PDF remains the source of truth;
  /// rendered bytes are an in-memory LRU cache and never become attachments.
  Future<Uint8List?> renderPdfPage(
    String notebookId,
    int pageNumber, {
    double width = 1800,
  }) async {
    final sourcePath = sourceDocuments[notebookId];
    if (sourcePath == null ||
        !sourcePath.toLowerCase().endsWith('.pdf') ||
        pageNumber < 1) {
      return null;
    }
    final key = '$sourcePath|$pageNumber|${width.round()}';
    final cached = _pdfPageCache[key];
    if (cached != null) {
      _touchPdfPageCache(key);
      return cached;
    }
    final running = _pdfPageInFlight[key];
    if (running != null) return running;

    final operation = _renderPdfPage(
      sourcePath: sourcePath,
      pageNumber: pageNumber,
      width: width,
    );
    _pdfPageInFlight[key] = operation;
    try {
      final rendered = await operation;
      if (rendered != null) {
        _pdfPageCache[key] = rendered;
        _touchPdfPageCache(key);
        while (_pdfPageCacheOrder.length > 4) {
          final oldest = _pdfPageCacheOrder.removeAt(0);
          _pdfPageCache.remove(oldest);
        }
      }
      return rendered;
    } finally {
      _pdfPageInFlight.remove(key);
    }
  }

  void _touchPdfPageCache(String key) {
    _pdfPageCacheOrder.remove(key);
    _pdfPageCacheOrder.add(key);
  }

  Future<Uint8List?> _renderPdfPage({
    required String sourcePath,
    required int pageNumber,
    required double width,
  }) async {
    pdfx.PdfDocument? document = _pdfDocuments[sourcePath];
    if (document == null) {
      document = await pdfx.PdfDocument.openFile(sourcePath);
      _pdfDocuments[sourcePath] = document;
    }
    if (pageNumber > document.pagesCount) return null;
    final page = await document.getPage(pageNumber);
    try {
      final rendered = await page.render(
        width: width,
        height: width * page.height / page.width,
        format: pdfx.PdfPageImageFormat.jpeg,
        quality: 100,
        backgroundColor: '#FFFFFF',
      );
      return rendered == null ? null : Uint8List.fromList(rendered.bytes);
    } finally {
      await page.close();
    }
  }

  void attachImages(
    String notebookId,
    int page,
    List<String> paths, {
    bool asPageBackground = true,
  }) {
    if (paths.isEmpty) return;
    final pagePaths = pageImages
        .putIfAbsent(notebookId, () => {})
        .putIfAbsent(page, () => []);
    for (var index = 0; index < paths.length; index++) {
      final path = paths[index];
      if (!pagePaths.contains(path)) pagePaths.add(path);
      final id =
          '$notebookId:$page:${DateTime.now().microsecondsSinceEpoch}:${_imagePlacementSequence++}:$index';
      final rect = asPageBackground
          ? paths.length == 1
                ? const Rect.fromLTWH(0, 0, 1, 1)
                : Rect.fromLTWH(
                    .02,
                    index / paths.length + .01,
                    .96,
                    1 / paths.length - .02,
                  )
          : Rect.fromLTWH(
              (.14 + index * .04).clamp(.02, .5),
              (.16 + index * .04).clamp(.02, .5),
              .68,
              .46,
            );
      imagePlacements[id] = PageImagePlacement(
        id: id,
        path: path,
        rect: rect,
        isBackground: asPageBackground,
      );
    }
    notifyListeners();
    schedulePersistence();
  }

  List<PageImagePlacement> imagePlacementsForPage(String notebookId, int page) {
    final paths = imagesForPage(notebookId, page);
    return imagePlacements.values
        .where((item) => item.id.startsWith('$notebookId:$page:'))
        .where((item) => paths.contains(item.path))
        .toList();
  }

  void updateImagePlacement(PageImagePlacement placement) {
    if (!imagePlacements.containsKey(placement.id)) return;
    imagePlacements[placement.id] = placement;
    notifyListeners();
    schedulePersistence();
  }

  void replacePageImage(
    String notebookId,
    int page,
    PageImagePlacement placement,
    String newPath,
  ) {
    final paths = pageImages[notebookId]?[page];
    if (paths == null || !imagePlacements.containsKey(placement.id)) return;
    final pathIndex = paths.indexOf(placement.path);
    if (pathIndex >= 0) paths[pathIndex] = newPath;
    imagePlacements[placement.id] = placement.copyWith(path: newPath);
    notifyListeners();
    schedulePersistence();
  }

  void removePageImage(String notebookId, int page, String placementId) {
    final placement = imagePlacements.remove(placementId);
    if (placement == null) return;
    pageImages[notebookId]?[page]?.remove(placement.path);
    notifyListeners();
    schedulePersistence();
  }

  void attachSourceDocument(String notebookId, String path) {
    sourceDocuments[notebookId] = path;
    notifyListeners();
    schedulePersistence();
  }

  String _strokeKey(String notebookId, int page) => '$notebookId:$page';

  /// Đọc khoan dung: một hộp hỏng không làm mất các hộp còn lại.
  Map<String, List<FuriganaMark>>? _parseFurigana(Map? raw) {
    if (raw == null) return null;
    final parsed = <String, List<FuriganaMark>>{};
    for (final entry in raw.entries) {
      final marks = <FuriganaMark>[];
      for (final item in entry.value as List? ?? const []) {
        try {
          marks.add(
            FuriganaMark.fromJson(Map<String, dynamic>.from(item as Map)),
          );
        } catch (error) {
          debugPrint('[NoteEryk][Storage] skipped malformed furigana: $error');
        }
      }
      if (marks.isNotEmpty) parsed[entry.key.toString()] = marks;
    }
    return parsed;
  }

  Map<String, List<PageTextBox>>? _parseTextBoxes(Map? raw) {
    if (raw == null) return null;
    final parsed = <String, List<PageTextBox>>{};
    for (final entry in raw.entries) {
      final boxes = <PageTextBox>[];
      for (final item in entry.value as List? ?? const []) {
        try {
          boxes.add(
            PageTextBox.fromJson(Map<String, dynamic>.from(item as Map)),
          );
        } catch (error) {
          debugPrint('[NoteEryk][Storage] skipped malformed text box: $error');
        }
      }
      if (boxes.isNotEmpty) parsed[entry.key.toString()] = boxes;
    }
    return parsed;
  }

  /// A new list on every change, so the page knows when to repaint.
  List<FuriganaMark> furiganaFor(String notebookId, int page) =>
      furigana[_strokeKey(notebookId, page)] ?? const [];

  void addFurigana(String notebookId, int page, List<FuriganaMark> marks) {
    final key = _strokeKey(notebookId, page);
    furigana[key] = [...?furigana[key], ...marks];
    notifyListeners();
    schedulePersistence();
  }

  List<FuriganaMark> furiganaIn(String notebookId, int page, Rect region) => [
    for (final mark in furiganaFor(notebookId, page))
      if (furiganaInRegion(mark, region)) mark,
  ];

  /// Replaces marks with the same id (moved, resized or retyped).
  void updateFurigana(String notebookId, int page, List<FuriganaMark> marks) {
    final byId = {for (final mark in marks) mark.id: mark};
    final key = _strokeKey(notebookId, page);
    furigana[key] = [
      for (final mark in furiganaFor(notebookId, page)) byId[mark.id] ?? mark,
    ];
    notifyListeners();
    schedulePersistence();
  }

  /// Removes the marks and returns them, so the deletion can be undone.
  List<FuriganaMark> removeFurigana(
    String notebookId,
    int page,
    Set<String> ids,
  ) {
    final key = _strokeKey(notebookId, page);
    final current = furiganaFor(notebookId, page);
    final removed = [
      for (final mark in current)
        if (ids.contains(mark.id)) mark,
    ];
    final kept = [
      for (final mark in current)
        if (!ids.contains(mark.id)) mark,
    ];
    if (kept.isEmpty) {
      furigana.remove(key);
    } else {
      furigana[key] = kept;
    }
    notifyListeners();
    schedulePersistence();
    return removed;
  }

  void removeFuriganaIn(String notebookId, int page, Rect region) =>
      removeFurigana(notebookId, page, {
        for (final mark in furiganaIn(notebookId, page, region)) mark.id,
      });

  List<PageTextBox> textBoxesFor(String notebookId, int page) =>
      List.unmodifiable(textBoxes[_strokeKey(notebookId, page)] ?? const []);

  bool hasTextBoxes(String notebookId) => textBoxes.entries.any(
    (entry) => entry.key.startsWith('$notebookId:') && entry.value.isNotEmpty,
  );

  /// Thêm hộp mới hoặc cập nhật hộp cùng id.
  void saveTextBox(String notebookId, int page, PageTextBox box) {
    final boxes = textBoxes.putIfAbsent(_strokeKey(notebookId, page), () => []);
    final index = boxes.indexWhere((item) => item.id == box.id);
    if (index >= 0) {
      boxes[index] = box;
    } else {
      boxes.add(box);
    }
    notifyListeners();
    schedulePersistence();
  }

  void removeTextBox(String notebookId, int page, String id) {
    final key = _strokeKey(notebookId, page);
    textBoxes[key]?.removeWhere((item) => item.id == id);
    if (textBoxes[key]?.isEmpty == true) textBoxes.remove(key);
    notifyListeners();
    schedulePersistence();
  }

  List<InkStroke> strokesFor(String notebookId, [int? page]) {
    final resolvedPage =
        page ?? (openNotebook?.id == notebookId ? openPage : 1);
    return strokes.putIfAbsent(_strokeKey(notebookId, resolvedPage), () => []);
  }

  void saveStrokes(String notebookId, List<InkStroke> value, [int? page]) {
    final resolvedPage =
        page ?? (openNotebook?.id == notebookId ? openPage : 1);
    strokes[_strokeKey(notebookId, resolvedPage)] = List.of(value);
    // The editor already repaints itself after creating or erasing a stroke.
    // Avoid rebuilding the entire application and writing the same strokes
    // separately on every pointer event; persistence is batched below.
    if (autoSave) schedulePersistence();
  }

  void pinNote(String notebookId, PinnedNote note) {
    pinnedNotes.putIfAbsent(notebookId, () => []).add(note);
    notifyListeners();
    schedulePersistence();
  }

  List<WeakPoint> _parseWeakPoints(List raw) {
    final parsed = <WeakPoint>[];
    for (final item in raw) {
      try {
        parsed.add(WeakPoint.fromJson(Map<String, dynamic>.from(item as Map)));
      } catch (error) {
        debugPrint('[NoteEryk][Storage] skipped malformed weak point: $error');
      }
    }
    return parsed;
  }

  void addWeakPoint(WeakPoint weakPoint) {
    weakPoints.insert(0, weakPoint);
    notifyListeners();
    _persistWeakPoints();
    schedulePersistence();
  }

  WeakPoint? findDuplicateWeakPoint(WeaknessKind kind, String title) {
    final key = weakPointDedupeKey(kind, title);
    return weakPoints.where((point) => point.dedupeKey == key).firstOrNull;
  }

  /// Gặp lại một điểm yếu đã lưu: đưa về ôn ngay thay vì tạo bản trùng, và
  /// bổ sung câu gốc mới làm ví dụ.
  void reencounterWeakPoint(WeakPoint existing, {String sourceSentence = ''}) {
    final sentence = sourceSentence.trim();
    if (sentence.isNotEmpty &&
        sentence != existing.sourceSentence &&
        !existing.examples.contains(sentence)) {
      existing.examples = [...existing.examples, sentence];
    }
    if (!existing.isNewCard) existing.lapses++;
    existing.dueAt = DateTime.now();
    weakPoints
      ..remove(existing)
      ..insert(0, existing);
    notifyListeners();
    _persistWeakPoints();
    schedulePersistence();
  }

  Future<void> reviewWeakPoint(
    WeakPoint point,
    ReviewRating rating, {
    DeckSession? session,
    FlashcardDeck? deck,
  }) async {
    if (session != null &&
        deck != null &&
        !deck.record(session, [if (rating == ReviewRating.again) point.id])) {
      return;
    }
    if (session != null && deck == null) {
      final previous = _standaloneReview;
      if (previous != null &&
          previous.startedAt == session.startedAt &&
          previous.total >= session.total) {
        return;
      }
      _standaloneReview = session;
    }
    reviewScheduler.apply(point, rating, now: session?.at);
    notifyListeners();
    await persistStudyProgress(
      weakPointsChanged: true,
      decksChanged: deck != null && session != null,
    );
  }

  void resetWeakPointSchedule(Iterable<String> ids) {
    final selected = ids.toSet();
    for (final point in weakPoints.where(
      (item) => selected.contains(item.id),
    )) {
      point
        ..dueAt = DateTime.now()
        ..intervalDays = 0
        ..reps = 0;
    }
    notifyListeners();
    _persistWeakPoints();
    schedulePersistence();
  }

  List<WeakPoint> get dueWeakPoints => reviewScheduler.dueQueue(weakPoints);

  /// Số loạt chuẩn hóa chạy song song: đủ nhanh mà ít bị giới hạn lượt (429).
  static const _reformatConcurrency = 3;

  int get unnormalizedWeakPointCount =>
      weakPoints.where((point) => !point.isNormalized).length;

  /// Chuẩn hóa điểm yếu theo lô. Mặc định chỉ xử lý mục chưa đạt
  /// [weakPointFormatVersion]; [includeNormalized] làm lại cả mục đã chuẩn.
  Future<({int updated, int failed, int skipped})> reformatAllWeakPoints({
    bool includeNormalized = false,
    void Function(int completed, int total)? onProgress,
  }) async {
    if (!aiConnected) {
      throw StateError('Hãy thiết lập API key trong Cài đặt AI');
    }
    final points = weakPoints
        .where((point) => includeNormalized || !point.isNormalized)
        .toList(growable: false);
    final skipped = weakPoints.length - points.length;
    final batches = [
      for (var start = 0; start < points.length; start += weakPointBatchSize)
        points.sublist(
          start,
          (start + weakPointBatchSize).clamp(0, points.length),
        ),
    ];
    var updated = 0;
    var failed = 0;
    var nextBatch = 0;

    Future<void> worker() async {
      while (nextBatch < batches.length) {
        final batch = batches[nextBatch++];
        Map<String, WeakPointDraft> drafts;
        try {
          drafts = await aiService.reformatWeakPoints(
            apiKey: apiKey,
            modelId: modelIdFor(AiTask.createWeakPoint),
            points: batch,
            jlpt: jlpt,
            language: explanationLanguage,
          );
        } catch (error) {
          debugPrint('[NoteEryk][WeakPoint] reformat batch failed: $error');
          drafts = const {};
        }
        for (final point in batch) {
          final draft = drafts[point.id];
          if (draft == null) {
            failed++;
            continue;
          }
          point
            ..title = draft.title
            ..kind = draft.kind
            ..content = draft.content
            ..reading = draft.reading
            ..hanViet = draft.hanViet
            ..conjugation = draft.conjugation
            ..examples = draft.examples
            ..sourceSentence = draft.sourceSentence
            ..correctAnswer = draft.correctAnswer
            ..mistake = draft.mistake
            ..reminder = draft.reminder
            ..warning = draft.warning
            ..formatVersion = weakPointFormatVersion;
          updated++;
        }
        if (drafts.isNotEmpty) {
          await _persistWeakPoints();
          schedulePersistence();
        }
        onProgress?.call(updated + failed, points.length);
      }
    }

    await Future.wait([
      for (var index = 0; index < _reformatConcurrency; index++) worker(),
    ]);
    if (updated > 0) {
      notifyListeners();
    }
    return (updated: updated, failed: failed, skipped: skipped);
  }

  /// Xóa nhiều điểm yếu; ảnh nguồn chỉ bị xóa sau [undoWindow] để Hoàn tác
  /// khôi phục được trọn vẹn.
  List<({int index, WeakPoint point})> deleteWeakPoints(
    Iterable<String> ids, {
    Duration undoWindow = const Duration(seconds: 8),
  }) {
    final selected = ids.toSet();
    final removed = <({int index, WeakPoint point})>[];
    for (var index = 0; index < weakPoints.length; index++) {
      final point = weakPoints[index];
      if (selected.contains(point.id)) {
        removed.add((index: index, point: point));
      }
    }
    if (removed.isEmpty) return removed;
    weakPoints.removeWhere((point) => selected.contains(point.id));
    for (final entry in removed) {
      final path = entry.point.sourceImagePath;
      if (path == null || path.isEmpty) continue;
      _pendingCropDeletes[path]?.cancel();
      _pendingCropDeletes[path] = Timer(undoWindow, () {
        _pendingCropDeletes.remove(path);
        final stillUsed = weakPoints.any(
          (point) => point.sourceImagePath == path,
        );
        if (!stillUsed) {
          File(path).delete().catchError((_) => File(path));
        }
      });
    }
    notifyListeners();
    _persistWeakPoints();
    schedulePersistence();
    return removed;
  }

  void restoreWeakPoints(List<({int index, WeakPoint point})> removed) {
    for (final entry
        in removed.toList()..sort((a, b) => a.index.compareTo(b.index))) {
      if (weakPoints.any((point) => point.id == entry.point.id)) continue;
      weakPoints.insert(entry.index.clamp(0, weakPoints.length), entry.point);
      final path = entry.point.sourceImagePath;
      if (path != null) _pendingCropDeletes.remove(path)?.cancel();
    }
    notifyListeners();
    _persistWeakPoints();
    schedulePersistence();
  }

  /// Ghi TSV cho Anki vào thư mục Documents (hiện trong app Tệp trên iPad).
  Future<File> exportWeakPointsToAnki(Iterable<WeakPoint> points) async {
    final directory = await getApplicationDocumentsDirectory();
    final exportDirectory = Directory(
      '${directory.path}${Platform.pathSeparator}Exports',
    );
    await exportDirectory.create(recursive: true);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[:.]'), '-')
        .substring(0, 19);
    final file = File(
      '${exportDirectory.path}${Platform.pathSeparator}NoteEryk_Anki_$stamp.txt',
    );
    await file.writeAsString(exportAnkiTsv(points), flush: true);
    return file;
  }

  Future<void> setReasoningEffort(AiReasoningEffort value) async {
    final key = _reasoningEffortKey;
    reasoningEffort = value;
    aiService.reasoningEffort = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value.name);
  }

  String get _reasoningEffortKey => aiProvider == AiProvider.vercel
      ? _providerKey('aiReasoningEffort')
      : 'aiReasoningEffort';

  void _loadReasoningEffort(SharedPreferences prefs) {
    final saved = prefs.getString(_reasoningEffortKey);
    reasoningEffort = AiReasoningEffort.values.firstWhere(
      (effort) => effort.name == saved,
      orElse: () => aiProvider == AiProvider.vercel
          ? AiReasoningEffort.low
          : AiReasoningEffort.high,
    );
    aiService.reasoningEffort = reasoningEffort;
  }

  void updateWeakPoint(WeakPoint weakPoint) {
    final index = weakPoints.indexWhere((item) => item.id == weakPoint.id);
    if (index >= 0) weakPoints[index] = weakPoint;
    notifyListeners();
    _persistWeakPoints();
    schedulePersistence();
  }

  List<({int index, WeakPoint point})> deleteWeakPoint(String id) =>
      deleteWeakPoints([id]);

  List<FlashcardDeck> _parseDecks(String? raw) {
    if (raw == null) return [];
    try {
      return _parseDeckList(jsonDecode(raw) as List);
    } catch (error) {
      debugPrint('[NoteEryk][Storage] unreadable flashcard decks: $error');
      return [];
    }
  }

  List<FlashcardDeck> _parseDeckList(List raw) {
    final parsed = <FlashcardDeck>[];
    for (final item in raw) {
      try {
        parsed.add(
          FlashcardDeck.fromJson(Map<String, dynamic>.from(item as Map)),
        );
      } catch (error) {
        debugPrint('[NoteEryk][Storage] skipped malformed deck: $error');
      }
    }
    return parsed;
  }

  Future<void> _persistDecks() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'flashcardDecks',
      jsonEncode(decks.map((deck) => deck.toJson()).toList()),
    );
  }

  void _decksChanged() {
    notifyListeners();
    unawaited(_persistDecks());
    schedulePersistence();
  }

  /// Thẻ của [deck] theo đúng thứ tự trong bộ; thẻ đã bị xóa được bỏ qua.
  List<WeakPoint> pointsForDeck(FlashcardDeck deck) {
    final byId = {for (final point in weakPoints) point.id: point};
    return [
      for (final id in deck.pointIds)
        if (byId[id] != null) byId[id]!,
    ];
  }

  /// Id các điểm yếu đã nằm trong ít nhất một bộ.
  Set<String> get pointIdsInDecks => {
    for (final deck in decks) ...deck.pointIds,
  };

  FlashcardDeck createDeck(String name, Iterable<WeakPoint> points) {
    final deck = FlashcardDeck(
      id: 'deck_${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'Bộ ${decks.length + 1}' : name.trim(),
      pointIds: points.map((point) => point.id).toList(),
      createdAt: DateTime.now(),
    );
    decks.add(deck);
    _decksChanged();
    return deck;
  }

  FlashcardDeck? courseLessonDeck(CourseLesson lesson) =>
      decks.where((deck) => deck.name == lesson.studyTitle).firstOrNull;

  FlashcardDeck openCourseLessonDeck(CourseLesson lesson) {
    final existing = courseLessonDeck(lesson);
    if (existing != null) return existing;

    final now = DateTime.now();
    final points = <String, WeakPoint>{};
    for (final (index, word) in lesson.words.indexed) {
      var point = findDuplicateWeakPoint(WeaknessKind.vocabulary, word.word);
      if (point == null) {
        point = WeakPoint(
          id: '${now.microsecondsSinceEpoch}_$index',
          title: word.word,
          kind: WeaknessKind.vocabulary,
          content: word.meaning,
          reading: word.reading,
          hanViet: word.hanViet,
          examples: [
            if (word.exampleJa.isNotEmpty)
              '${word.exampleJa} — ${word.exampleVi}',
          ],
          tags: ['N2', lesson.studyTag],
          notebookId: '',
          notebookTitle: 'Khoá N2',
          page: 0,
          ocrText: '',
          reminder: '',
          note: '',
          createdAt: now,
        );
        addWeakPoint(point);
      }
      points[point.id] = point;
    }
    return createDeck(lesson.studyTitle, points.values);
  }

  /// Có thể dựng lời nhắc khi dữ liệu đã nạp xong (sau [initialize]).
  bool get storageReady => _storageReady;

  /// Nhật ký đầy đủ cho lời nhắc: các mục đã ghi cùng các lượt học bộ "N2 · …".
  List<StudyLogEntry> courseStudyLog(CourseData course) => [
    ...studyLog,
    ...courseDeckLog(course, decks),
  ];

  void logCourseStudy(StudyLogEntry entry) {
    studyLog.add(entry);
    if (studyLog.length > _studyLogLimit) {
      studyLog.removeRange(0, studyLog.length - _studyLogLimit);
    }
    notifyListeners();
    unawaited(_persistStudyLog());
    schedulePersistence();
  }

  Future<void> _persistStudyLog() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _studyLogKey,
      jsonEncode(studyLog.map((entry) => entry.toJson()).toList()),
    );
  }

  List<StudyLogEntry> _parseStudyLog(String? raw) {
    if (raw == null) return [];
    try {
      return _parseStudyLogList(jsonDecode(raw) as List);
    } catch (error) {
      debugPrint('[NoteEryk][Storage] unreadable study log: $error');
      return [];
    }
  }

  List<StudyLogEntry> _parseStudyLogList(List raw) {
    final parsed = <StudyLogEntry>[];
    for (final item in raw) {
      try {
        parsed.add(
          StudyLogEntry.fromJson(Map<String, dynamic>.from(item as Map)),
        );
      } catch (error) {
        debugPrint('[NoteEryk][Storage] skipped malformed study log: $error');
      }
    }
    return parsed;
  }

  void addCourseGrammarWeakPoint(CourseGrammar grammar, int lessonNumber) {
    if (findDuplicateWeakPoint(WeaknessKind.grammar, grammar.pattern) != null) {
      return;
    }
    final now = DateTime.now();
    addWeakPoint(
      WeakPoint(
        id: now.microsecondsSinceEpoch.toString(),
        title: grammar.pattern,
        kind: WeaknessKind.grammar,
        content: grammar.meaning,
        examples: [
          if (grammar.exampleJa.isNotEmpty)
            '${grammar.exampleJa} — ${grammar.exampleVi}',
        ],
        tags: ['N2', 'N2 · Bài $lessonNumber', 'Ngữ pháp'],
        notebookId: '',
        notebookTitle: 'Khoá N2',
        page: 0,
        ocrText: '',
        reminder: '',
        note: '',
        createdAt: now,
      ),
    );
  }

  /// Tự chia [points] thành các bộ tối đa [maxSize] thẻ, đặt tên
  /// "[prefix] n" nối tiếp số bộ đang có cùng tiền tố.
  List<FlashcardDeck> createSplitDecks(
    List<WeakPoint> points, {
    required int maxSize,
    bool shuffle = true,
    String prefix = 'Bộ',
  }) {
    final groups = splitIntoDecks(points, maxSize, shuffle: shuffle);
    final label = prefix.trim().isEmpty ? 'Bộ' : prefix.trim();
    final existing = decks.where((deck) => deck.name.startsWith(label)).length;
    final createdAt = DateTime.now();
    final created = [
      for (final (index, group) in groups.indexed)
        FlashcardDeck(
          id: 'deck_${createdAt.microsecondsSinceEpoch}_$index',
          name: '$label ${existing + index + 1}',
          pointIds: group.map((point) => point.id).toList(),
          createdAt: createdAt,
        ),
    ];
    decks.addAll(created);
    _decksChanged();
    return created;
  }

  void renameDeck(FlashcardDeck deck, String name) {
    if (name.trim().isEmpty) return;
    deck.name = name.trim();
    _decksChanged();
  }

  void setDeckPoints(FlashcardDeck deck, Iterable<String> ids) {
    deck.pointIds = ids.toList();
    _decksChanged();
  }

  /// Xóa bộ (không xóa điểm yếu). Trả về vị trí cũ để Hoàn tác.
  int deleteDeck(FlashcardDeck deck) {
    final index = decks.indexOf(deck);
    if (index < 0) return -1;
    decks.removeAt(index);
    _decksChanged();
    return index;
  }

  void restoreDeck(FlashcardDeck deck, int index) {
    if (decks.contains(deck)) return;
    decks.insert(index.clamp(0, decks.length), deck);
    _decksChanged();
  }

  Future<void> recordDeckSession(
    FlashcardDeck deck,
    DeckSession session, {
    Iterable<String> wrongIds = const [],
  }) async {
    if (!deck.record(session, wrongIds)) return;
    notifyListeners();
    await persistStudyProgress();
  }

  Future<void> persistStudyProgress({
    bool weakPointsChanged = false,
    bool decksChanged = true,
  }) async {
    // The library snapshot is authoritative when reopening the app. Commit
    // each answer here instead of waiting for the notebook autosave timer.
    await Future.wait([
      flushPersistence(),
      if (weakPointsChanged) _persistWeakPoints(),
      if (decksChanged) _persistDecks(),
      if (weakPointsChanged && !decksChanged) _persistStandaloneReview(),
    ]);
  }

  Future<void> _persistStandaloneReview() async {
    final prefs = await SharedPreferences.getInstance();
    final review = _standaloneReview;
    if (review == null) {
      await prefs.remove(_standaloneReviewKey);
    } else {
      await prefs.setString(_standaloneReviewKey, jsonEncode(review.toJson()));
    }
  }

  void _loadPenSettings(SharedPreferences prefs) {
    Color? color(String key) {
      final value = prefs.getInt(key);
      return value == null ? null : Color(value | 0xff000000);
    }

    penColor = color('penColor') ?? penColor;
    penOpacity = (prefs.getDouble('penOpacity') ?? penOpacity).clamp(.1, 1);
    penWidth = (prefs.getDouble('penWidth') ?? penWidth).clamp(1, 12);
    penStyle = PenStyle.values.firstWhere(
      (style) => style.name == prefs.getString('penStyle'),
      orElse: () => penStyle,
    );
    highlightColor = color('highlightColor') ?? highlightColor;
    highlightOpacity = (prefs.getDouble('highlightOpacity') ?? highlightOpacity)
        .clamp(.2, .9);
    highlightWidth = (prefs.getDouble('highlightWidth') ?? highlightWidth)
        .clamp(10, 40);
    textFontSize = (prefs.getDouble('textFontSize') ?? textFontSize).clamp(
      12,
      48,
    );
    textColor = color('textColor') ?? textColor;
    recentColors = (prefs.getStringList('recentColors') ?? const [])
        .map(int.tryParse)
        .whereType<int>()
        .map((value) => Color(value | 0xff000000))
        .take(_maxRecentColors)
        .toList();
  }

  /// Đưa [color] lên đầu danh sách màu gần đây (bỏ màu mẫu sẵn có).
  void rememberColor(Color color, {Iterable<Color> presets = const []}) {
    final value = color.toARGB32() | 0xff000000;
    if (presets.any((preset) => preset.toARGB32() == value)) return;
    recentColors
      ..removeWhere((item) => item.toARGB32() == value)
      ..insert(0, Color(value));
    if (recentColors.length > _maxRecentColors) {
      recentColors.removeRange(_maxRecentColors, recentColors.length);
    }
  }

  Future<void> savePenSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('penColor', penColor.toARGB32());
    await prefs.setDouble('penOpacity', penOpacity);
    await prefs.setDouble('penWidth', penWidth);
    await prefs.setString('penStyle', penStyle.name);
    await prefs.setInt('highlightColor', highlightColor.toARGB32());
    await prefs.setDouble('highlightOpacity', highlightOpacity);
    await prefs.setDouble('highlightWidth', highlightWidth);
    await prefs.setDouble('textFontSize', textFontSize);
    await prefs.setInt('textColor', textColor.toARGB32());
    await prefs.setStringList(
      'recentColors',
      recentColors.map((color) => '${color.toARGB32()}').toList(),
    );
  }

  Future<void> setQuizFields(Set<QuizField> ask, QuizField? answer) async {
    quizAskFields = Set.of(ask);
    quizAnswerField = answer;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'quizAskFields',
      ask.map((field) => field.name).toList(),
    );
    if (answer == null) {
      await prefs.remove('quizAnswerField');
    } else {
      await prefs.setString('quizAnswerField', answer.name);
    }
  }

  /// Tạo bản nháp điểm yếu theo lô bằng model của chức năng Điểm yếu.
  Future<WeakPointDraftRun> draftWeakPoints(
    List<WeakPointDraftRequest> requests, {
    bool typedInput = false,
    WeaknessKind? forcedKind,
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
  }) => runWeakPointDraftRequests(
    requests,
    (request) => aiService.completeWeakPointDrafts(
      apiKey: apiKey,
      modelId: modelIdFor(AiTask.createWeakPoint),
      text: request.text,
      jlpt: jlpt,
      language: explanationLanguage,
      learnerContext: request.learnerContext,
      focusTerms: request.terms,
      typedInput: typedInput,
      forcedKind: forcedKind,
    ),
    onProgress: onProgress,
    isCancelled: isCancelled,
  );

  /// Furigana, Hán Việt và nghĩa cho điểm yếu nhập tay, chỉ dùng từ điển
  /// ngoại tuyến. Null khi từ điển không biết gì về [title].
  Future<DictionaryFill?> dictionaryFillFor(String title) async {
    final value = title.trim();
    if (value.isEmpty) return null;
    DictionaryEntry? entry;
    var kanji = const <KanjiEntry>[];
    try {
      entry = await dictionary.lookupBasic(value);
      kanji = await dictionary.kanjiIn(value);
    } catch (_) {
      return null;
    }
    if (entry != null) {
      return DictionaryFill(
        reading: entry.reading,
        hanViet: entry.hanViet.isNotEmpty
            ? entry.hanViet
            : composeHanViet(value, kanji),
        meaning: entry.meaning,
        // A pattern written with 〜 is grammar even if the bare form is a word.
        suggestedKind: RegExp(r'^[〜~～]').hasMatch(value)
            ? null
            : WeaknessKind.vocabulary,
      );
    }
    if (kanji.length == 1 && value.runes.length == 1) {
      final single = kanji.first;
      return DictionaryFill(
        reading: [
          single.onReading,
          single.kunReading,
        ].where((part) => part.isNotEmpty).join(' / '),
        hanViet: single.hanViet,
        meaning: single.meaning,
        suggestedKind: WeaknessKind.kanji,
      );
    }
    final composed = composeHanViet(value, kanji);
    return composed.isEmpty ? null : DictionaryFill(hanViet: composed);
  }

  /// Cách đọc/Hán Việt do AI viết được đối chiếu với từ điển ngoại tuyến:
  /// Hán Việt lấy theo từ điển, cách đọc khác thì ghi chú để người học xem.
  Future<List<WeakPointDraft>> verifyDraftsWithDictionary(
    List<WeakPointDraft> drafts,
  ) async {
    final verified = <WeakPointDraft>[];
    for (final draft in drafts) {
      if (draft.kind != WeaknessKind.vocabulary &&
          draft.kind != WeaknessKind.kanji) {
        verified.add(draft);
        continue;
      }
      DictionaryEntry? entry;
      var kanji = const <KanjiEntry>[];
      try {
        entry = await dictionary.lookupBasic(draft.title);
        kanji = await dictionary.kanjiIn(draft.title);
      } catch (_) {}
      // Hán Việt ghép từ bảng kanji: dùng khi từ điển không có từ này hoặc
      // chưa ghi Hán Việt cho nó.
      final composed = composeHanViet(draft.title, kanji);
      if (entry == null) {
        if (composed.isEmpty) {
          verified.add(draft);
        } else if (draft.hanViet.isEmpty) {
          verified.add(draft.copyWith(hanViet: composed));
        } else if (draft.hanViet.toUpperCase() != composed) {
          verified.add(
            draft.copyWith(
              warning: [
                if (draft.warning.isNotEmpty) draft.warning,
                'Hán Việt theo từng chữ kanji: $composed',
              ].join('\n'),
            ),
          );
        } else {
          verified.add(draft);
        }
        continue;
      }
      final notes = <String>[if (draft.warning.isNotEmpty) draft.warning];
      var reading = draft.reading;
      if (reading.isEmpty) {
        reading = entry.reading;
      } else if (!readingsMatch(reading, entry.reading)) {
        notes.add('Từ điển ghi cách đọc: ${entry.reading}');
      }
      var hanViet = draft.hanViet;
      if (entry.hanViet.isEmpty && hanViet.isEmpty) hanViet = composed;
      if (entry.hanViet.isNotEmpty) {
        if (hanViet.isNotEmpty &&
            hanViet.toUpperCase() != entry.hanViet.toUpperCase()) {
          notes.add('Hán Việt đã sửa theo từ điển (AI ghi: $hanViet)');
        }
        hanViet = entry.hanViet;
      }
      verified.add(
        draft.copyWith(
          reading: reading,
          hanViet: hanViet,
          warning: notes.join('\n'),
        ),
      );
    }
    return verified;
  }

  Future<void> setFlashcardShuffle(bool value) async {
    flashcardShuffle = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('flashcardShuffle', value);
  }

  Future<void> _persistWeakPoints() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'weakPoints',
      jsonEncode(weakPoints.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> saveGeneralSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('autoSave', autoSave);
    await prefs.setInt('courseDailyWordGoal', courseDailyWordGoal);
    await prefs.setBool('courseRecapReminder', courseRecapReminder);
    await prefs.setBool('showSnackbars', showSnackbars);
    await prefs.setBool('pressureEnabled', pressureEnabled);
    await prefs.setBool('drawWithFinger', drawWithFinger);
    await prefs.setBool('palmRejection', palmRejection);
    await prefs.setBool('doubleTapEraser', doubleTapEraser);
    await prefs.setBool(
      'autoReturnToPenAfterAssistiveTool',
      autoReturnToPenAfterAssistiveTool,
    );
    await prefs.setBool('returnToPenAfterEraser', returnToPenAfterEraser);
    await prefs.setDouble('paperLineOpacity', paperLineOpacity);
    await prefs.setInt('paperLineColor', paperLineColor.toARGB32());
    await prefs.setStringList(
      'editorToolbarTools',
      toolbarTools.map((tool) => tool.name).toList(),
    );
    await prefs.setStringList(
      'introducedToolbarTools',
      _introducedToolbarTools.map((tool) => tool.name).toList(),
    );
    await prefs.setString(
      'studentName',
      studentName.trim().isEmpty ? 'Eryk' : studentName.trim(),
    );
    await prefs.setString('jlpt', jlpt);
    notifyListeners();
  }

  Set<FlashcardField> _loadFlashcardFields(
    SharedPreferences prefs,
    String key,
    Set<FlashcardField> fallback,
  ) {
    final saved = prefs.getStringList(key);
    if (saved == null) return Set.of(fallback);
    final parsed = FlashcardField.values
        .where((field) => saved.contains(field.name))
        .toSet();
    return parsed.isEmpty ? Set.of(fallback) : parsed;
  }

  void setFlashcardFields({
    required bool front,
    required Set<FlashcardField> fields,
  }) {
    if (fields.isEmpty) return;
    if (front) {
      flashcardFrontFields = Set.of(fields);
    } else {
      flashcardBackFields = Set.of(fields);
    }
    notifyListeners();
    unawaited(saveFlashcardSettings());
  }

  Future<void> saveFlashcardSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'flashcardFrontFields',
      flashcardFrontFields.map((field) => field.name).toList(),
    );
    await prefs.setStringList(
      'flashcardBackFields',
      flashcardBackFields.map((field) => field.name).toList(),
    );
  }

  void setToolbarTools(Set<EditorTool> tools) {
    final selected = Set<EditorTool>.of(tools)..add(EditorTool.pen);
    toolbarTools = defaultToolbarTools
        .where(selected.contains)
        .toList(growable: false);
    notifyListeners();
    unawaited(saveGeneralSettings());
  }

  bool shouldReturnToPenAfter(EditorTool tool) =>
      autoReturnToPenAfterAssistiveTool &&
      const {
        EditorTool.dictionary,
        EditorTool.aiDictionary,
        EditorTool.translate,
        EditorTool.explain,
        EditorTool.quickCheck,
        EditorTool.weakness,
      }.contains(tool);

  Future<void> saveAiSettings({required String key}) async {
    if (key.isNotEmpty && key != _apiKey) {
      await _secureStorage.write(key: _currentKeyStorageName, value: key);
      _apiKey = key;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('jlpt', jlpt);
    await prefs.setString('explanationLanguage', explanationLanguage);
    await prefs.setString('translationStyle', translationStyle.name);
    await prefs.setBool('showOcrInAiResults', showOcrInAiResults);
    await prefs.setBool('weaknessHighlightMode', weaknessHighlightMode);
    await prefs.setString('aiProvider', aiProvider.name);
    await prefs.setString(_providerKey('selectedModelId'), selectedModelId);
    await prefs.setString(_providerKey('selectedModelName'), selectedModelName);
    await prefs.setBool('useAiVision', useAiVision);
    await prefs.setString(
      _providerKey(_modelIdsStorageName),
      jsonEncode(modelIds.map((slot, value) => MapEntry(slot.name, value))),
    );
    await prefs.setString(
      _providerKey(_modelNamesStorageName),
      jsonEncode(modelNames.map((slot, value) => MapEntry(slot.name, value))),
    );
    await prefs.setString(
      _providerKey(_savedModelsStorageName),
      jsonEncode(savedModels.map((model) => model.toJson()).toList()),
    );
    aiConnected = _apiKey.isNotEmpty && _hasTextAiModel;
    notifyListeners();
  }

  /// Đổi mọi chỗ còn dùng model mặc định cũ sang [defaultAiModelId]; model
  /// người học tự chọn được giữ nguyên. Trả về true nếu có thay đổi.
  bool _replaceLegacyDefaultModel() {
    var changed = false;
    if (_legacyDefaultModelIds.contains(selectedModelId)) {
      selectedModelId = defaultAiModelId;
      selectedModelName = defaultAiModelName;
      changed = true;
    }
    for (final slot in AiModelSlot.values) {
      if (_legacyDefaultModelIds.contains(modelIds[slot])) {
        final model = defaultModelFor(slot);
        modelIds[slot] = model.id;
        modelNames[slot] = model.name;
        changed = true;
      }
    }
    return changed;
  }

  /// Khóa lưu trữ theo nhà cung cấp. OpenRouter giữ tên cũ để cấu hình đã
  /// có không bị mất.
  String _providerKey(String base) =>
      aiProvider == AiProvider.openRouter ? base : '${base}_${aiProvider.name}';

  String get _currentKeyStorageName => switch (aiProvider) {
    AiProvider.openRouter => _keyStorageName,
    AiProvider.gemini => _geminiKeyStorageName,
    AiProvider.vercel => _vercelKeyStorageName,
  };

  ({String id, String name}) _providerDefault(AiModelSlot slot) =>
      switch (aiProvider) {
        AiProvider.gemini => (
          id: defaultGeminiModelId,
          name: defaultGeminiModelName,
        ),
        AiProvider.vercel => (
          id: vercelFastModel.id,
          name: vercelFastModel.name,
        ),
        AiProvider.openRouter => defaultModelFor(slot),
      };

  void _loadSelectedModel(SharedPreferences prefs) {
    final fallback = _providerDefault(AiModelSlot.translate);
    final storedId = prefs.getString(_providerKey('selectedModelId'));
    final storedName = prefs.getString(_providerKey('selectedModelName'));
    selectedModelId = storedId?.trim().isNotEmpty == true
        ? storedId!
        : fallback.id;
    selectedModelName = storedName?.trim().isNotEmpty == true
        ? storedName!
        : fallback.name;
  }

  Future<String> _readApiKey() async {
    try {
      return await _secureStorage.read(key: _currentKeyStorageName) ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Đổi nhà cung cấp AI: lưu cấu hình bên cũ rồi nạp key và model của bên mới.
  Future<void> setAiProvider(AiProvider provider) async {
    if (provider == aiProvider) return;
    await saveAiSettings(key: '');
    aiProvider = provider;
    aiService.provider = provider;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('aiProvider', provider.name);
    _loadReasoningEffort(prefs);
    _loadSelectedModel(prefs);
    _loadModelAssignments(prefs);
    _apiKey = await _readApiKey();
    availableModels = [];
    aiConnected = _apiKey.isNotEmpty && _hasTextAiModel;
    notifyListeners();
  }

  void _loadModelAssignments(SharedPreferences prefs) {
    modelIds.clear();
    modelNames.clear();
    final ids = _decodeStringMap(
      prefs.getString(_providerKey(_modelIdsStorageName)),
    );
    final names = _decodeStringMap(
      prefs.getString(_providerKey(_modelNamesStorageName)),
    );
    for (final slot in AiModelSlot.values) {
      final id = ids[slot.name] ?? '';
      if (id.isNotEmpty) modelIds[slot] = id;
      final name = names[slot.name] ?? '';
      if (name.isNotEmpty) modelNames[slot] = name;
    }
    // New installs, and older installs that only stored one model, fill
    // every feature from the selected model. While that is still the app
    // default, each feature gets its own default (Haiku for AI lookup); a
    // model the learner chose is used everywhere.
    final usesAppDefault =
        selectedModelId == _providerDefault(AiModelSlot.translate).id;
    for (final slot in AiModelSlot.values) {
      final model = usesAppDefault
          ? _providerDefault(slot)
          : (id: selectedModelId, name: selectedModelName);
      if (!modelIds.containsKey(slot)) {
        modelIds[slot] = model.id;
        modelNames[slot] = model.name;
      }
      modelNames.putIfAbsent(slot, () => model.name);
    }
    savedModels = [];
    final rawSaved = prefs.getString(_providerKey(_savedModelsStorageName));
    if (rawSaved != null) {
      try {
        savedModels = (jsonDecode(rawSaved) as List)
            .map(
              (item) => OpenRouterModel.fromJson(item as Map<String, dynamic>),
            )
            .where((model) => model.id.isNotEmpty)
            .toList();
      } catch (_) {
        savedModels = [];
      }
    }
  }

  Map<String, String> _decodeStringMap(String? raw) {
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((key, value) => MapEntry(key, value.toString()));
    } catch (_) {
      return {};
    }
  }

  AiModelSlot slotForTask(AiTask task) => switch (task) {
    AiTask.translate => AiModelSlot.translate,
    AiTask.explain => AiModelSlot.explain,
    AiTask.solve => AiModelSlot.solve,
    AiTask.createWeakPoint => AiModelSlot.weakness,
    AiTask.dictionary => AiModelSlot.dictionary,
  };

  bool get _hasTextAiModel =>
      [
        AiModelSlot.translate,
        AiModelSlot.explain,
        AiModelSlot.solve,
        AiModelSlot.weakness,
        AiModelSlot.dictionary,
      ].any((slot) => (modelIds[slot] ?? '').isNotEmpty) ||
      selectedModelId.isNotEmpty;

  String modelIdFor(AiTask task) =>
      modelIds[slotForTask(task)] ?? selectedModelId;

  String modelNameFor(AiModelSlot slot) =>
      modelNames[slot] ??
      (slot == AiModelSlot.translate ? selectedModelName : '');

  void setModelFor(AiModelSlot slot, OpenRouterModel model) {
    modelIds[slot] = model.id;
    modelNames[slot] = model.name;
    if (slot == AiModelSlot.translate) {
      selectedModelId = model.id;
      selectedModelName = model.name;
    }
    if (!savedModels.any((item) => item.id == model.id)) {
      savedModels = [model, ...savedModels].take(40).toList();
    }
  }

  void setModelForSlots(Iterable<AiModelSlot> slots, OpenRouterModel model) {
    for (final slot in slots) {
      setModelFor(slot, model);
    }
    notifyListeners();
  }

  Future<void> rememberManualModel(
    String id, {
    String? name,
    bool vision = false,
  }) async {
    final normalized = id.trim();
    if (normalized.isEmpty) return;
    final model = OpenRouterModel(
      id: normalized,
      name: name?.trim().isNotEmpty == true ? name!.trim() : normalized,
      contextLength: 0,
      vision: vision,
      free: normalized.endsWith(':free'),
    );
    if (!savedModels.any((item) => item.id == normalized)) {
      savedModels = [model, ...savedModels].take(40).toList();
    }
    await saveAiSettings(key: '');
  }

  Future<void> deleteApiKey() async {
    await _secureStorage.delete(key: _currentKeyStorageName);
    _apiKey = '';
    aiConnected = false;
    selectedModelId = '';
    selectedModelName = '';
    modelIds.clear();
    modelNames.clear();
    if (aiProvider == AiProvider.gemini) {
      // Gemini has a known default; keep it so a new key works immediately.
      final model = _providerDefault(AiModelSlot.translate);
      selectedModelId = model.id;
      selectedModelName = model.name;
      for (final slot in AiModelSlot.values) {
        modelIds[slot] = model.id;
        modelNames[slot] = model.name;
      }
    }
    availableModels = [];
    await saveAiSettings(key: '');
  }

  void setPaperLineOpacity(double value) {
    paperLineOpacity = value.clamp(.03, .6);
    notifyListeners();
    saveGeneralSettings();
  }

  /// Màu và độ đậm đường kẻ mặc định cho vở mới.
  void setPaperLine(Color color, double opacity) {
    paperLineColor = color.withValues(alpha: 1);
    paperLineOpacity = opacity.clamp(.03, .6);
    notifyListeners();
    saveGeneralSettings();
  }

  void setShowSnackbars(bool value) {
    showSnackbars = value;
    configureAppSnackbars(value);
    notifyListeners();
    saveGeneralSettings();
  }

  void setCourseRecapReminder(bool value) {
    courseRecapReminder = value;
    notifyListeners();
    saveGeneralSettings();
  }
}

// Work sent to a background isolate lives in top-level functions: a closure
// written inside a method also carries that method's other captured values
// (the State, the widget tree), which cannot be sent to an isolate.
Future<String> _encodeInBackground(Object? snapshot) =>
    Isolate.run(() => jsonEncode(snapshot));
