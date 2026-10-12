import 'dart:ui' as ui;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'core/vision/vision_kit.dart';
import 'core/kit/collider_kit.dart';
import 'core/api/collider_api.dart';
import 'core/audio/music_player.dart';
import 'features/music/floating_music.dart';
import 'models/model_def.dart';
import 'models/theme_def.dart';
import 'models/ticker_item.dart';

import 'features/ticker/widgets/message_zoom_overlay.dart';
import 'features/ticker/widgets/local_history_pane.dart';
import 'features/prompt/floating_prompt.dart';
import 'features/nav/permanent_nav_bar.dart';
import 'features/nav/side_nav_rail.dart';
import 'features/nav/contextual_side_nav.dart';
import 'features/apps/apps_popup_pane.dart';
import 'features/wallpaper/widgets/windowless_theme_scroller.dart';
import 'features/drawers/history_drawer.dart';
import 'features/drawers/music_collection_drawer.dart';
import 'features/drawers/settings_drawer.dart';
import 'features/drawers/model_ladder_drawer.dart';
import 'features/consensus/consensus_webview.dart';
import 'features/smartgen/screens/smartgen_screen.dart';
import 'features/market/screens/market_screen.dart';
import 'features/files/screens/files_screen.dart';
import 'features/mediagen/figma_media_stage.dart';
import 'core/ambient/ambient.dart';
import 'features/browser/browser_urls.dart';
import 'features/browser/models/browser_tab.dart';
import 'features/browser/screens/in_app_browser_sheet.dart';
import 'features/theme/premium_theme_market_view.dart';
import 'features/theme/theme_living_media.dart';
import 'core/media/theme_catalog.dart';
import 'core/media/theme_media_bundle.dart';
import 'core/api/media_gen.dart';
import 'models/media_specs.dart';
import 'features/mediagen/gen_settings.dart';
import 'features/mediagen/gen_options_sheet.dart';
import 'features/mediagen/media_ticker.dart';
<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
import 'core/figma/figma_stage.dart';
import 'features/ticker/widgets/ticker_sheet.dart';
import 'features/mediagen/figma_media_stage.dart';
import 'core/figma/rail_specs.dart';
=======
>>>>>>> C:\Users\D\Documents\mavis\.mergework\t
import 'features/account/account_sheet.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Theme catalog: bundled fallback + cached copy now, live themes.json in background.
  await ThemeCatalog.instance.init();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const ColliderApp());
}

class ColliderApp extends StatelessWidget {
  const ColliderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Collider',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF07080B),
        textTheme: GoogleFonts.instrumentSansTextTheme(ThemeData.dark().textTheme),
      ),
      // Remote theme posters resolve through the same bundle as local assets.
      builder: (context, child) => DefaultAssetBundle(
        bundle: ThemeMediaAssetBundle.instance,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const ColliderHomeScreen(),
    );
  }
}

class ColliderHomeScreen extends StatefulWidget {
  const ColliderHomeScreen({super.key});

  @override
  State<ColliderHomeScreen> createState() => _ColliderHomeScreenState();
}

class _ColliderHomeScreenState extends State<ColliderHomeScreen> {
  // Wallpaper state: Uninterrupted, star of the product
  WallpaperTheme _currentTheme = WallpaperCatalog.defaultTheme;
  WallpaperTheme _savedThemeBeforePreview = WallpaperCatalog.defaultTheme;

  // Selected models, per category, as the source keeps them (state.tsx
  // selectedModelIds: Record<Category, string[]>), max 9 each.
  final Map<ModelCategory, List<String>> _selByCat = {
    for (final c in ModelCategory.values) c: _defaultSelected(c),
  };
  List<String> get _selectedModelIds => _selByCat[_activeCategory]!;

  /// state.tsx defaultSelected: the first three usable on the starting tier
  /// (or the whole category when none is), reachable ones first.
  static List<String> _defaultSelected(ModelCategory c) {
    final all = ModelRoster.forCategory(c);
    final usable = all.where((m) => ModelRoster.canUse(ModelTier.free, m)).toList();
    final pool = usable.isNotEmpty ? usable : all;
    final ids = pool.map((m) => m.id).toList();
    final ordered = [
      ...ids.where((id) => MediaGen.instance.hasCredentials(id)),
      ...ids.where((id) => !MediaGen.instance.hasCredentials(id)),
    ];
    return ordered.take(3).toList();
  }

  // Media generation (D35 revoked): per-category settings, references and
  // the latest run's results (map rows 13 and 17).
  final Map<ModelCategory, GenSettings> _genSettings = {
    for (final c in [ModelCategory.image, ModelCategory.video, ModelCategory.audio]) c: GenSettings.defaultsFor(c),
  };
  final Map<ModelCategory, List<String>> _genRefs = {};
  final Map<ModelCategory, List<MediaGeneration>> _mediaGens = {};
  bool _genOptionsOpen = false;
  /// Put back into the composer when a send cannot run (D59).
  final ValueNotifier<String?> _restoreText = ValueNotifier<String?>(null);
  /// Bumped by the options sheet's Generate: the composer sends its text.
  final ValueNotifier<int> _generateTick = ValueNotifier<int>(0);

  void _notice(String text) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(milliseconds: 1600),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(60, 0, 60, 168), // above the composer and the bar
      backgroundColor: VColors.glassDark,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(VRadius.full)),
      content: Text(text, textAlign: TextAlign.center, style: VType.callout()),
    ));
  }

  /// A send that cannot run on this link: one quiet line, the prompt goes
  /// back into the composer, nothing else changes (D59).

  void _cannotRun(String prompt) {
    _restoreText.value = prompt;
    _notice("Can't run on this link");
  }

  // Active Model Category
  ModelCategory _activeCategory = ModelCategory.general;

  // Active temporary pane / drawer: 'themes', 'settings', 'consensus', 'apps', 'history', 'market', 'smartgen', 'files', 'model_ladder'
  String? _activeDrawer;

  // Local Model History modal state
  ModelDef? _localHistoryModel;

  // Zoomed message overlay state
  TickerMessage? _zoomedMessage;
  ModelDef? _zoomedModelDef;

  // Expanded accordion model IDs
  final Set<String> _expandedModelIds = {};

  // Swipe/tap-summoned global broadcast composer
  bool _isComposerSummoned = false;

  // Mobile slide-out contextual side nav state
  bool _isMobileSideNavOpen = false;

  // Current floating user prompt (floats un-framed on wallpaper)
  String _currentPrompt = '';

  // Consensus state: ratio of agreeing models (e.g. "7/7")
  String _consensusRatio = 'Consensus';
  String _consensusSummary = '';
  bool _isConsensusGenerating = false;

  // Live session state (Collider server)
  AskMode _mode = AskMode.chat;
  bool _incognito = false;
  bool _autosave = true;
  bool _busy = false;
  DateTime? _promptTime;
  final Map<String, JobState> _jobsById = {};
  String? _currentJobId;

  // Ticker items
  late List<TickerItem> _tickerItems;

  /// R03: nine models in one view.
  static const int _maxTickerRows = 9;

  /// True once the R01 first-launch seed has filled [_tickerItems]. Distinguishes
  /// "seeded with idle rows" from "genuinely empty" so a restored job can win.
  bool _tickerSeeded = false;

  // Global History Sessions
  late List<ConversationHistorySession> _globalHistorySessions;

  // Local Model History Sessions map
  late Map<String, List<ConversationHistorySession>> _localHistorySessions;

  // Browser Tabs (only 1 active at a time)
  late List<BrowserTab> _browserTabs;

  // Contextual work surface state
  String _smartGenView = 'cards';
  String _smartGenBoardType = 'kanban';
<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
  String _marketCategory = 'discover';
=======
  String _marketCategory = 'prompts';
  String _marketSearchQuery = '';
>>>>>>> C:\Users\D\Documents\mavis\.mergework\t
  String _themeSection = 'gallery';
  String _filesCategory = 'all';
  String _chatSection = 'global';
  /// Rail 'Add Files' push: FilesScreen listens and opens the file picker.
  final ValueNotifier<int> _filesUploadTick = ValueNotifier<int>(0);

  /// The rail ornament shows on the resting canvas and durable work surfaces only.
  bool get _railVisible {
    if (_localHistoryModel != null || _zoomedMessage != null || _isComposerSummoned || _browserOpen || _genOptionsOpen) return false;
    // An open answer takes the phone's full width (row 15); closing it brings the rail back.
    if (_activeDrawer == null && MediaQuery.of(context).size.width < 768 && _openPill(_tickerItems) != null) return false;
    // Home (chat) and themes only: the Smart Gen, Market and Files rails
    // selected nothing (no surface read their keys), so they are gone (D31).
    const surfaces = {null, 'themes'};
    return surfaces.contains(_activeDrawer);
  }

  ActiveWorkSurface get _currentActiveSurface {
    if (_activeDrawer == 'smartgen') return ActiveWorkSurface.smartgen;
    if (_activeDrawer == 'market') return ActiveWorkSurface.market;
    if (_activeDrawer == 'themes' || _activeDrawer == 'premium' || _activeDrawer == 'music') return ActiveWorkSurface.themes;
    if (_activeDrawer == 'files') return ActiveWorkSurface.files;
    return ActiveWorkSurface.chat;
  }

  void _onCatalogChanged() {
    if (!mounted) return;
    final cat = ThemeCatalog.instance;
    setState(() {
      _currentTheme = cat.bySlug(_currentTheme.id) ?? _currentTheme;
      _savedThemeBeforePreview = cat.bySlug(_savedThemeBeforePreview.id) ?? _savedThemeBeforePreview;
    });
  }

  @override
  void dispose() {
    ThemeCatalog.instance.removeListener(_onCatalogChanged);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    ThemeCatalog.instance.addListener(_onCatalogChanged);
    if (Uri.base.queryParameters['drawer'] == 'premium') {
      _activeDrawer = 'premium';
      // Seed Plane 0 to a live premium loop before CoverFlow preview callback
      _currentTheme = WallpaperCatalog.premiumThemes.isNotEmpty
          ? WallpaperCatalog.premiumThemes.first
          : WallpaperCatalog.defaultTheme;
      _savedThemeBeforePreview = _currentTheme;
    } else if (Uri.base.queryParameters['drawer'] != null) {
      _activeDrawer = Uri.base.queryParameters['drawer'];
    }
    if (Uri.base.queryParameters['composer'] == '1') _isComposerSummoned = true;
    final cq = Uri.base.queryParameters['cat'];
    if (cq != null) _activeCategory = ModelCategory.values.firstWhere((c) => c.name == cq, orElse: () => ModelCategory.general);
    if (Uri.base.queryParameters['genopts'] == '1' && _activeCategory.isMedia) _genOptionsOpen = true;
    if (Uri.base.queryParameters['rail'] == '1') _isMobileSideNavOpen = true;
    // Panel deep link (?nav=search|local|global|consensus|models|categories):
    // opens the contextual panel on that section for the active surface.
    final nv = Uri.base.queryParameters['nav'];
    if (nv != null) {
      _isMobileSideNavOpen = true;
      switch (_currentActiveSurface) {
        case ActiveWorkSurface.chat:
          if (const {'search', 'local', 'global', 'consensus', 'models'}.contains(nv)) _chatSection = nv;
        case ActiveWorkSurface.themes:
          if (const {'search', 'gallery', 'premium', 'music'}.contains(nv)) _themeSection = nv;
        // Files' panel is the Categories panel by definition — no section
        // state to set; _isMobileSideNavOpen already opens it.
        default:
          break;
      }
    }
    if (Uri.base.queryParameters['media'] == '1' && _activeCategory.isMedia) _seedMediaDemo();
    _initializeTickerItems();
    _initializeHistorySessions();
    _initializeBrowserTabs();
    _boot().whenComplete(() {
      if (!_booted.isCompleted) _booted.complete();
      if (mounted) setState(() => _apiChecked = true);
    });
    final qp = Uri.base.queryParameters;
    if (qp['zoom'] == '1' && _tickerItems.isNotEmpty) {
      _zoomedMessage = _tickerItems.first.conversation.last;
      _zoomedModelDef = _tickerItems.first.modelDef;
    }
    if (qp['local'] == '1' && _tickerItems.isNotEmpty) {
      _localHistoryModel = _tickerItems.first.modelDef;
    }
    if (qp['expand'] == '1') {
      if (_tickerItems.isNotEmpty) _expandedModelIds.add(_tickerItems.first.modelDef.id);
    }
    if (qp['browser'] == '1') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openBrowserForTab('user_default'));
    }
    // Surface deep links used by the launcher and the verification tour:
    // market view (?mkt=search|discover|mine) and files category (?fcat=).
    if (qp['mkt'] != null) {
      final m = qp['mkt']!;
      if (const {'search', 'discover', 'mine'}.contains(m)) _marketCategory = m;
    }
    if (qp['fcat'] != null) {
      final f = qp['fcat']!;
      if (const {'all', 'files', 'composer', 'model', 'music', 'search'}.contains(f)) _filesCategory = f;
    }
  }

  void _initializeTickerItems() {
    _tickerItems = [];
  }

  /// One model per provider, so rows carry distinct colour and no two repeat.
  List<String> _defaultModelIds() {
    final seen = <String>{};
    return <String>[
      for (final m in ModelRoster.allModels.where((m) => !m.isMedia))
        if (seen.add(m.provider)) m.id,
    ];
  }

  /// R01: the first launch is the ticker.
  ///
  /// The ticker plane is gated on the rows being non-empty, and the rows only
  /// ever filled from a finished job or a send - so on a first run the surface
  /// the PRD names as the entry point did not exist at the entry point.
  void _seedTickerFromDefaults(List<String> modelIds) {
    if (_tickerItems.isNotEmpty) return;
    _tickerItems = [
      for (final id in modelIds)
        if (ModelRoster.byId(id) case final m?)
          TickerItem(modelDef: m, relativeTime: '', summary: '', conversation: const []),
    ];
    _tickerSeeded = true;
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes}m ago';
    if (d.inDays < 1) return '${d.inHours}h ago';
    if (d.inDays == 1) return 'Yesterday';
    return '${d.inDays}d ago';
  }

  final Completer<void> _booted = Completer<void>();
  /// The server probe has answered (or failed): [ColliderApi.online] is known.
  bool _apiChecked = false;

  Future<void> _boot() async {
    final ok = await ColliderApi.instance.loadRoster();
    if (!mounted) return;

    // R01 seed, before either branch below can return: with no backend the
    // roster is the bundled fallback, but the models exist either way and the
    // ticker is the entry point whether or not a server answered.
    setState(() {
      final ids = _defaultModelIds().take(_maxTickerRows).toList();
      _selByCat[ModelCategory.general] = ids;
      _seedTickerFromDefaults(ids);
    });

    if (!ok) {
      // No backend: the untouched start tab moves to a page that can be
      // framed (browser_urls.dart, v8.3 D41).
      if (_browserTabs.isNotEmpty && _browserTabs.first.id == 'user_default' && _browserTabs.first.url.contains('duckduckgo.com')) {
        setState(() => _browserTabs[0] = _browserTabs.first.copyWith(url: browserStartUrl()));
      }
      return;
    }
    await _reloadHistory(restoreLatest: true);
    // Deep links used by the launcher and the screenshot tour: ?ask=...&mode=research
    final qp = Uri.base.queryParameters;
    if (qp['mode'] != null) {
      _mode = AskMode.values.firstWhere((m) => m.wire == qp['mode'], orElse: () => AskMode.chat);
    }
    if (qp['ask'] != null && qp['ask']!.trim().isNotEmpty) _onSendPrompt(qp['ask']!);
    if (_tickerItems.isNotEmpty) {
      setState(() {
        if (qp['expand'] == '1') _expandedModelIds.add(_tickerItems.first.modelDef.id);
        if (qp['local'] == '1') _localHistoryModel = _tickerItems.first.modelDef;
        if (qp['zoom'] == '1') {
          _zoomedMessage = _tickerItems.first.conversation.last;
          _zoomedModelDef = _tickerItems.first.modelDef;
        }
      });
    }
  }

  Future<void> _reloadHistory({bool restoreLatest = false}) async {
    final hist = await ColliderApi.instance.history();
    if (!mounted) return;
    setState(() {
      for (final j in hist) {
        _jobsById[j.id] = j;
      }
      _globalHistorySessions = [for (final j in hist) _sessionFromJob(j)];
      final local = <String, List<ConversationHistorySession>>{};
      for (final j in hist) {
        j.results.forEach((mid, r) {
          if (r.status != 'done') return;
          (local[mid] ??= []).add(ConversationHistorySession(
            id: '${j.id}_$mid',
            title: j.prompt,
            targetModelId: mid,
            relativeTime: _ago(j.created),
            timestamp: j.created,
            summary: r.essence,
            messages: [
              TickerMessage(id: '${j.id}_u', sender: 'user', text: j.prompt, timestamp: j.created),
              TickerMessage(id: '${j.id}_$mid', sender: 'model', text: r.text, timestamp: j.created),
            ],
          ));
        });
      }
      _localHistorySessions = local;
      if (restoreLatest && hist.isNotEmpty && !_tickerSeeded) _applyJob(hist.first, restored: true);
    });
  }

  ConversationHistorySession _sessionFromJob(JobState j) {
    final firstEssence = j.results.values.map((r) => r.essence).firstWhere((e) => e.isNotEmpty, orElse: () => '');
    return ConversationHistorySession(
      id: j.id,
      title: j.prompt,
      relativeTime: _ago(j.created),
      timestamp: j.created,
      summary: j.consensus.summary.isNotEmpty ? j.consensus.summary : firstEssence,
      modelIds: j.results.keys.toList(),
      messages: [
        TickerMessage(id: '${j.id}_u', sender: 'user', text: j.prompt, timestamp: j.created),
        if (j.consensus.summary.isNotEmpty) TickerMessage(id: '${j.id}_c', sender: 'model', text: j.consensus.summary, timestamp: j.created),
      ],
    );
  }

  /// Maps a server job onto the ticker: one colour-coded card per model, consensus pinned on top.
  void _applyJob(JobState j, {bool restored = false}) {
    _jobsById[j.id] = j;
    _currentJobId = j.id;
    _currentPrompt = j.prompt;
    _promptTime = j.created;
    final items = <TickerItem>[];
    j.results.forEach((mid, r) {
      final def = ModelRoster.byId(mid);
      if (def == null) return;
      // A model that failed simply has no card (row 15): no error text.
      if (r.status == 'error') return;
      final prev = _tickerItems.where((t) => t.modelDef.id == mid).toList();
      final waiting = r.status == 'pending';
      items.add(TickerItem(
        modelDef: def,
        relativeTime: restored ? _ago(j.created) : 'just now',
        summary: r.essence.isNotEmpty ? r.essence : r.text.split('\n').first,
        isStreaming: waiting,
        conversation: prev.isNotEmpty && prev.first.isIsolated
            ? prev.first.conversation
            : [
                TickerMessage(id: '${j.id}_u', sender: 'user', text: j.prompt, timestamp: j.created),
                if (r.text.isNotEmpty) TickerMessage(id: '${j.id}_$mid', sender: 'model', text: r.text, timestamp: j.created),
              ],
      ));
    });
    _tickerItems = items;
    if (j.sources.isNotEmpty) {
      _browserTabs = [
        _browserTabs.first,
        for (var i = 0; i < j.sources.length; i++)
          BrowserTab(
            id: 'src_$i',
            title: '${j.sources[i]['title'] ?? ''}',
            url: '${j.sources[i]['url'] ?? ''}',
            isModelAssigned: true,
            modelName: 'Source ${i + 1}',
          ),
      ];
    }
    if (restored) {
      _selByCat[ModelCategory.general] = j.results.keys.where((k) => ModelRoster.byId(k) != null).toList();
    }
    final c = j.consensus;
    _isConsensusGenerating = !j.done;
    _consensusRatio = c.status == 'done' && c.score.isNotEmpty ? c.score : 'Consensus';
    _consensusSummary = c.summary;
  }

  void _initializeHistorySessions() {
    _globalHistorySessions = [];
    _localHistorySessions = {};
  }

  void _initializeBrowserTabs() {
    // One user tab; research sources are added as tabs when a question uses the web.
    // The home page is the search engine (browser_urls.dart): Google on the
    // native build (PRD D6 — DuckDuckGo home lost, X2), the frameable engine
    // on the web preview.
    _browserTabs = [
      BrowserTab(id: 'user_default', title: 'Search', url: browserStartUrl(), isUserControlling: true),
    ];
  }

  void _closeAllPanes() {
    _activeDrawer = null;
    _localHistoryModel = null;
    _zoomedMessage = null;
    _zoomedModelDef = null;
    _isMobileSideNavOpen = false;
  }

  void _requestSwitchSurface(String? targetDrawer) {
    // No "Unsaved Changes" prompt (removed 2026-09-27): switching surfaces just proceeds.
    // Drafts and inputs are kept in memory as before.
    _proceedSwitchSurface(targetDrawer);
  }

  void _proceedSwitchSurface(String? targetDrawer) {
    setState(() {
      _closeAllPanes();
      _activeDrawer = targetDrawer;
      _isComposerSummoned = (targetDrawer == null);
      if (targetDrawer == 'themes') {
        _savedThemeBeforePreview = _currentTheme;
      }
    });
  }

  void _openDrawer(String drawer) {
    _requestSwitchSurface(drawer);
  }

  void _openHomeComposer() {
    setState(() {
      _closeAllPanes();
      _expandedModelIds.clear();
      _isComposerSummoned = true;
    });
  }

  void _toggleComposer() {
    setState(() {
      _closeAllPanes();
      _expandedModelIds.clear();
      _isComposerSummoned = !_isComposerSummoned;
    });
  }


  // One answer open at a time (row 15): tapping a card opens it in the
  // middle; tapping it again, or the pane's close button, closes it.
  void _onTogglePill(String id) {
    setState(() {
      if (_expandedModelIds.contains(id)) {
        _expandedModelIds.clear();
      } else {
        _expandedModelIds
          ..clear()
          ..add(id);
      }
    });
  }

  TickerItem? _openPill(List<TickerItem> pills) {
    for (final p in pills) {
      if (_expandedModelIds.contains(p.modelDef.id)) return p;
    }
    return null;
  }

<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
=======
  ModelPill _pill(TickerItem item, {required double elevation, bool pane = false, bool narrow = false}) => ModelPill(
        narrow: narrow,
        key: ValueKey('${pane ? 'pane' : 'card'}-${item.modelDef.id}'),
        item: item,
        pane: pane,
        elevation: elevation,
        isExpanded: _expandedModelIds.contains(item.modelDef.id),
        onToggleExpand: () => _onTogglePill(item.modelDef.id),
        onSendInlineReply: (reply) => _onSendInlineReply(item.modelDef.id, reply),
        onOpenBrowser: () => _openBrowserForTab(_browserTabs.length > 1 ? _browserTabs[1].id : 'user_default'),
        onTapMessage: (msg) => setState(() {
          _zoomedMessage = msg;
          _zoomedModelDef = item.modelDef;
        }),
        onOpenLocalHistory: () => setState(() => _localHistoryModel = item.modelDef),
      );

  // Main ticker (v8.3.1): every model of a category is listed; deselected
  // models are greyed out. 4.5 rows show, then the list scrolls with a
  // visible scrollbar. Swiping left/right pages to the next category, with
  // dot indicators below that follow the swipe.
  static const List<ModelCategory> _tickerOrder = [
    ModelCategory.general, ModelCategory.coding, ModelCategory.image, ModelCategory.video, ModelCategory.audio,
  ];
  static const double _rowH = 62;
  late final PageController _catPager = PageController(initialPage: _tickerOrder.indexOf(_activeCategory).clamp(0, 4));
  final Map<ModelCategory, ScrollController> _tickerScroll = {for (final c in ModelCategory.values) c: ScrollController()};

  void _toggleSelect(ModelCategory c, String id) {
    setState(() {
      final sel = _selByCat[c]!;
      if (sel.contains(id)) {
        if (sel.length > 1) sel.remove(id);
      } else if (sel.length < 9) {
        sel.add(id);
      }
    });
  }

  List<TickerItem> _tickerRows(ModelCategory c) => [
        for (final m in ModelRoster.forCategory(c))
          _tickerItems.firstWhere(
            (t) => t.modelDef.id == m.id,
            orElse: () => TickerItem(modelDef: m, relativeTime: '', summary: '', conversation: const []),
          ),
      ];

  Widget _tickerRow(ModelCategory c, TickerItem item, double elevation, bool narrow) {
    final selected = _selByCat[c]!.contains(item.modelDef.id);
    final hasAnswer = item.conversation.isNotEmpty || item.isStreaming;
    final pill = _pill(item, elevation: elevation, narrow: narrow);
    final card = hasAnswer
        ? pill
        : ModelPill(
            narrow: narrow,
            key: ValueKey('card-${item.modelDef.id}'),
            item: item,
            elevation: elevation,
            isExpanded: false,
            onToggleExpand: () => _toggleSelect(c, item.modelDef.id),
            onSendInlineReply: (_) {},
          );
    return GestureDetector(
      key: ValueKey('row-${c.name}-${item.modelDef.id}'),
      onLongPress: () => _toggleSelect(c, item.modelDef.id),
      child: AnimatedOpacity(
        duration: VMotion.base,
        opacity: selected ? 1.0 : 0.42,
        child: selected
            ? AmbientGlow(color: item.modelDef.providerColor, radius: 18, phase: (item.modelDef.id.hashCode % 100) / 100, child: card)
            : ColorFiltered(
                colorFilter: const ColorFilter.matrix(<double>[
                  0.2126, 0.7152, 0.0722, 0, 0,
                  0.2126, 0.7152, 0.0722, 0, 0,
                  0.2126, 0.7152, 0.0722, 0, 0,
                  0, 0, 0, 1, 0,
                ]),
                child: card,
              ),
      ),
    );
  }

  Widget _tickerPage(ModelCategory c, bool isMobile) {
    final rows = _tickerRows(c);
    final open = c != _activeCategory
        ? null
        : _expandedModelIds.contains(_kConsensusId)
            ? _consensusItem()
            : _openPill(rows);
    final sc = _tickerScroll[c]!;
    Widget column() => Scrollbar(
          controller: sc,
          thumbVisibility: true,
          child: EdgeFade(
            fadeHeight: 16,
            child: ListView.separated(
              controller: sc,
              padding: const EdgeInsets.only(right: 8),
              physics: const BouncingScrollPhysics(),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (_, i) => _tickerRow(c, rows[i], rows.length <= 1 ? 1.0 : 1.0 - i / (rows.length - 1), open != null),
            ),
          ),
        );
    if (open == null) return column();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: isMobile ? 124 : 200, child: column()),
        const SizedBox(width: 6),
        Expanded(child: _pill(open, elevation: 1, pane: true)),
      ],
    );
  }

  static const String _kConsensusId = '__consensus';
  String _consensusFull = '';
  bool _settingsOpen = false;
  static const ModelDef _consensusDef = ModelDef(id: _kConsensusId, label: 'Consensus', provider: 'Collider', desc: 'Agreement across the answering models.', tier: ModelTier.free, categories: [ModelCategory.general], weight: 0, providerColor: Color(0xFFEDEDED));

  TickerItem _consensusItem() => TickerItem(
        modelDef: _consensusDef,
        relativeTime: _promptTime == null ? '' : _clock(_promptTime!),
        summary: _consensusSummary,
        isStreaming: _isConsensusGenerating,
        conversation: [
          if (_currentPrompt.isNotEmpty) TickerMessage(id: 'cu', sender: 'user', text: _currentPrompt, timestamp: _promptTime ?? DateTime.now()),
          if (!_isConsensusGenerating) TickerMessage(id: 'cm', sender: 'model', text: '$_consensusRatio\n\n${_consensusFull.isNotEmpty ? _consensusFull : _consensusSummary}', timestamp: DateTime.now()),
        ],
      );

  /// Direct mode consensus: a real call to the keyless judge, over the real answers.
  /// Error texts our system put in bubbles (never sent back to a model).
  final Set<String> _errTexts = {};
  bool _isErr(String t) => t.startsWith('Error: ') || _errTexts.contains(t);

  Future<void> _directConsensus(String prompt) async {
    final answers = [
      for (final t in _tickerItems)
        if (t.conversation.isNotEmpty && t.conversation.last.sender == 'model' && !_isErr(t.conversation.last.text))
          (t.modelDef.label, t.conversation.last.text),
    ];
    final total = _tickerItems.length;
    if (answers.isEmpty) {
      setState(() {
        _isConsensusGenerating = false;
        _consensusRatio = '0/$total Consensus';
        _consensusSummary = 'No model answered.';
        _consensusFull = 'No model answered, so there is nothing to compare.';
      });
      return;
    }
    try {
      // Consensus agent: one-line summary per ticker, then the agreement.
      final judge = await MediaGen.instance.consensus([
        {'role': 'system', 'content': 'You are the Collider consensus agent. You compare answers from several models. Reply exactly in this format, nothing else:\n${[for (var i = 0; i < answers.length; i++) 'S${i + 1}: <one short line summarising answer ${i + 1}>'].join('\n')}\nAGREE: <number of answers that agree with the majority>\nLINE: <the agreed answer in one short line, built from the summaries>\nDETAIL: <the agreed answer in full, noting any disagreement>'},
        {'role': 'user', 'content': 'Question: $prompt\n\n${[for (var i = 0; i < answers.length; i++) '### Answer ${i + 1} (${answers[i].$1})\n${answers[i].$2}'].join('\n\n')}'},
      ]);
      final agree = RegExp(r'AGREE:\s*(\d+)').firstMatch(judge)?.group(1) ?? '${answers.length}';
      final line = RegExp(r'LINE:\s*(.+)').firstMatch(judge)?.group(1)?.trim() ?? judge.split('\n').first;
      final detail = RegExp(r'DETAIL:\s*([\s\S]+)').firstMatch(judge)?.group(1)?.trim() ?? judge;
      final sums = <String, String>{
        for (var i = 0; i < answers.length; i++)
          if (RegExp('S${i + 1}:\\s*(.+)').firstMatch(judge) case final m?) answers[i].$1: m.group(1)!.trim(),
      };
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < _tickerItems.length; i++) {
          final s1 = sums[_tickerItems[i].modelDef.label];
          if (s1 != null) _tickerItems[i] = _tickerItems[i].copyWith(summary: s1);
        }
        _isConsensusGenerating = false;
        _consensusRatio = '$agree/$total Consensus';
        _consensusSummary = line;
        _consensusFull = detail;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = friendlyErrorMessage(e).replaceFirst('This model', 'The consensus agent');
      setState(() {
        _isConsensusGenerating = false;
        _consensusRatio = '${answers.length}/$total answered';
        _consensusSummary = msg;
        _consensusFull = msg;
      });
    }
  }

  bool get _mediaStageOn => _activeCategory.isMedia && (_mediaGens[_activeCategory]?.isNotEmpty ?? false);

  Widget _buildMediaStage() => MediaStageContent(
        key: ValueKey('media-${_activeCategory.name}'),
        items: _mediaGens[_activeCategory]!,
        onRemix: (p) => _restoreText.value = p,
        onNotice: _notice,
        onOptions: () => setState(() => _genOptionsOpen = true),
      );

  Widget _buildTicker(bool isMobile) {
    final idx = _tickerOrder.indexOf(_activeCategory);
    if (_catPager.hasClients && _catPager.page != null && (_catPager.page!.round() != idx) && !_catPager.position.isScrollingNotifier.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_catPager.hasClients) _catPager.animateToPage(idx, duration: VMotion.base, curve: Curves.easeOutCubic);
      });
    }
    final h = _expandedModelIds.isNotEmpty
        ? (MediaQuery.of(context).size.height * (_isComposerSummoned ? 0.62 : 0.52) - 140).clamp(220.0, 520.0)
        : _rowH * 4.5 + 6 * 4;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: h,
          child: PageView.builder(
            controller: _catPager,
            scrollBehavior: const MaterialScrollBehavior().copyWith(dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad, PointerDeviceKind.stylus}),
            itemCount: _tickerOrder.length,
            onPageChanged: (i) => setState(() {
              _activeCategory = _tickerOrder[i];
              _expandedModelIds.clear();
            }),
            itemBuilder: (_, i) => _tickerPage(_tickerOrder[i], isMobile),
          ),
        ),
        const SizedBox(height: 6),
        AnimatedBuilder(
          animation: _catPager,
          builder: (_, __) {
            final page = _catPager.hasClients && _catPager.page != null ? _catPager.page! : idx.toDouble();
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 0; i < _tickerOrder.length; i++)
                  GestureDetector(
                    onTap: () => _catPager.animateToPage(i, duration: VMotion.base, curve: Curves.easeOutCubic),
                    child: Builder(builder: (_) {
                      final t = (1 - (page - i).abs()).clamp(0.0, 1.0);
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: 7 + 9 * t,
                        height: 7,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.35 + 0.6 * t),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

>>>>>>> C:\Users\D\Documents\mavis\.mergework\t
  Future<void> _onSendInlineReply(String modelId, String text) async {
    final idx = _tickerItems.indexWhere((it) => it.modelDef.id == modelId);
    if (idx == -1 || text.trim().isEmpty) return;
    final now = DateTime.now();
    final before = _tickerItems[idx];
    setState(() {
      final cur = _tickerItems[idx];
      _tickerItems[idx] = cur.copyWith(
        isIsolated: true,
        isStreaming: true,
        conversation: [...cur.conversation, TickerMessage(id: 'u$now', sender: 'user', text: text, timestamp: now)],
      );
    });
    final conv = _tickerItems[idx].conversation;
    if (!ColliderApi.instance.online) {
      final msgs = [for (final m in conv) {'role': m.sender == 'user' ? 'user' : 'assistant', 'content': m.text}];
      try {
        _answer(modelId, await MediaGen.instance.chat(modelId, msgs), false);
      } catch (e) {
        _answer(modelId, e is MediaGenError ? e.reason : friendlyErrorMessage(e), true);
      }
      return;
    }
    try {
      final r = await ColliderApi.instance.reply(
        model: modelId,
        mode: _mode,
        messages: [for (final m in conv) {'role': m.sender == 'user' ? 'user' : 'assistant', 'content': m.text}],
      );
      if (!mounted) return;
      setState(() {
        final i = _tickerItems.indexWhere((it) => it.modelDef.id == modelId);
        if (i == -1) return;
        final cur = _tickerItems[i];
        _tickerItems[i] = cur.copyWith(
          isStreaming: false,
          relativeTime: 'just now',
          summary: r.essence,
          conversation: [...cur.conversation, TickerMessage(id: 'm${DateTime.now()}', sender: 'model', text: r.text, timestamp: DateTime.now())],
        );
      });
    } catch (_) {
      // No backend (e.g. static hosting, /api 404) or no answer: quietly put
      // the card back as it was (v8.3, D41). No error text, no spinner.
      if (!mounted) return;
      setState(() {
        final i = _tickerItems.indexWhere((it) => it.modelDef.id == modelId);
        if (i != -1) _tickerItems[i] = before;
      });
    }
  }

  /// Seed placeholder generations for the media surface (?media=1).
  ///
  /// The stage only renders once a category has something in it, and a real
  /// generation needs credentials, so there was no way to look at the row 13
  /// layout at all. These are pending, so the media window shows its spinner -
  /// enough to check that the window, the action bar, the pager and the runs
  /// pane hold their boxes and clear the composer. Delete once media can be
  /// generated without credentials.
  void _seedMediaDemo() {
    final models = ModelRoster.allModels.where((m) => m.isMedia).take(5).toList();
    if (models.isEmpty) return;
    final now = DateTime(2026, 1, 1, 9, 41);
    _mediaGens[_activeCategory] = [
      for (var k = 0; k < models.length; k++)
        MediaGeneration(
          model: models[k],
          kind: _activeCategory == ModelCategory.video
              ? 'video'
              : (_activeCategory == ModelCategory.audio ? 'audio' : 'image'),
          prompt: k.isEven
              ? 'A quiet harbour at dusk, long exposure on the water, low horizon'
              : 'Overhead shot of wet asphalt after rain, neon reflecting, no people',
          basis: 'demo',
          at: now.add(Duration(minutes: k * 3)),
          pending: true,
        ),
    ];
  }

  /// Media send (source sendChat media routes): one generation per selected
  /// model with the category's settings. Runs that cannot happen fail
  /// quietly (D59); the board keeps the previous results.
  Future<void> _onSendMedia(String prompt) async {
    final cat = _activeCategory;
    final models = [for (final id in _selByCat[cat]!) if (ModelRoster.byId(id) != null) ModelRoster.byId(id)!];
    if (models.isEmpty) return;
    final settings = _genSettings[cat]!..fitTo(cat, models);
    final flags = settings.flags(cat);
    final runnable = models.where((m) => MediaGen.instance.hasCredentials(m.id)).toList();
    if (runnable.isEmpty) {
      _cannotRun(prompt);
      return;
    }
    final kind = switch (cat) { ModelCategory.video => 'video', ModelCategory.audio => 'audio', _ => 'image' };
    final now = DateTime.now();
    final prev = _mediaGens[cat];
    setState(() {
      _busy = true;
      _isComposerSummoned = false;
      _mediaGens[cat] = [
        for (final m in runnable) MediaGeneration(model: m, kind: kind, prompt: prompt, basis: costOf(m, flags, prompt).basis, at: now, pending: true),
      ];
    });
    final refs = _genRefs[cat] ?? const [];
    await Future.wait([
      for (final m in runnable)
        MediaGen.instance.generate(m.id, prompt, flags, imageDataUris: refs).then((r) {
          if (!mounted) return;
          setState(() {
            final l = _mediaGens[cat]!;
            final i = l.indexWhere((g) => g.model.id == m.id && g.pending);
            if (i != -1) l[i] = l[i].done(r.url);
          });
        }).catchError((_) {
          if (!mounted) return;
          setState(() => _mediaGens[cat]!.removeWhere((g) => g.model.id == m.id && g.pending));
        }),
    ]);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (_mediaGens[cat]!.isEmpty) {
        if (prev == null) {
          _mediaGens.remove(cat);
        } else {
          _mediaGens[cat] = prev;
        }
      }
    });
    if (!_mediaGens.containsKey(cat) || identical(_mediaGens[cat], prev)) _cannotRun(prompt);
  }

  /// No Collider server, but this build has a provider key: the source's own
  /// direct OpenRouter path (chat.ts callOpenRouter).
  void _answer(String id, String text, bool error) {
    if (!mounted) return;
    if (error) _errTexts.add(text);
    setState(() {
      final i = _tickerItems.indexWhere((t) => t.modelDef.id == id);
      if (i == -1) return;
      final cur = _tickerItems[i];
      final now = DateTime.now();
      _tickerItems[i] = cur.copyWith(isStreaming: false, relativeTime: _clock(now), summary: text.split('\n').first,
          conversation: [...cur.conversation, TickerMessage(id: 'm$id${now.microsecondsSinceEpoch}', sender: 'model', text: text, timestamp: now)]);
    });
  }

  static String _clock(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _onSendDirect(String prompt, List<String> models) async {
    final now = DateTime.now();
    List<TickerMessage> hist(String id) => [
          for (final t in _tickerItems)
            if (t.modelDef.id == id) ...t.conversation,
        ];
    final before = {for (final id in models) id: hist(id)};
    setState(() {
      _busy = true;
      _isComposerSummoned = false;
      _closeAllPanes();
      _expandedModelIds.clear();
      _currentPrompt = prompt;
      _promptTime = now;
      _isConsensusGenerating = true;
      _consensusRatio = 'Consensus';
      _consensusSummary = '';
      _consensusFull = '';
      _tickerItems = [
        for (final id in models)
          TickerItem(modelDef: ModelRoster.byId(id)!, relativeTime: '', summary: '', isStreaming: true, conversation: [...before[id]!, TickerMessage(id: 'u$id${now.microsecondsSinceEpoch}', sender: 'user', text: prompt, timestamp: now)]),
      ];
    });
    await Future.wait([
      for (final id in models)
        MediaGen.instance.chat(id, [
          {'role': 'system', 'content': 'You are Collider, a concise, helpful assistant.'},
          for (final m in before[id]!) if (!_isErr(m.text)) {'role': m.sender == 'user' ? 'user' : 'assistant', 'content': m.text},
          {'role': 'user', 'content': prompt},
        ]).then((text) => _answer(id, text, false), onError: (e) => _answer(id, e is MediaGenError ? e.reason : friendlyErrorMessage(e), true)),
    ]);
    if (!mounted) return;
    setState(() => _busy = false);
    await _directConsensus(prompt);
  }

  Future<void> _onSendPrompt(String prompt, [List<String> files = const []]) async {
    if (_activeCategory.isMedia) return _onSendMedia(prompt);
    final models = _selectedModelIds.where((id) {
      final d = ModelRoster.byId(id);
      return d != null && !d.isMedia;
    }).toList();
    if (models.isEmpty) return;
    if (!ColliderApi.instance.online) {
      // v8.3.1: every selected model is asked directly; one that cannot
      // answer shows its real error in its bubble.
      return _onSendDirect(prompt, models);
    }
    final now = DateTime.now();
    // Restored as-is if there is no backend to answer (D41).
    final prevItems = _tickerItems;
    final prevPrompt = _currentPrompt;
    final prevTime = _promptTime;
    final prevRatio = _consensusRatio;
    final prevSummary = _consensusSummary;
    setState(() {
      _busy = true;
      _isComposerSummoned = false;
      _closeAllPanes();
      _expandedModelIds.clear();
      _currentPrompt = prompt;
      _promptTime = now;
      _isConsensusGenerating = true;
      _consensusRatio = 'Consensus';
      _consensusSummary = '';
      _tickerItems = [
        for (final id in models)
          TickerItem(
            modelDef: ModelRoster.byId(id)!,
            relativeTime: '',
            summary: '',
            isStreaming: true,
            conversation: [TickerMessage(id: 'u$id', sender: 'user', text: prompt, timestamp: now)],
          ),
      ];
    });
    try {
      final id = await ColliderApi.instance.ask(prompt: prompt, models: models, mode: _mode, autosave: _autosave, incognito: _incognito);
      await for (final j in ColliderApi.instance.watch(id)) {
        if (!mounted) return;
        setState(() => _applyJob(j));
      }
      await _reloadHistory();
    } catch (_) {
      // No backend (static hosting: /api answers 404) or the server dropped:
      // fail quietly (v8.3, D41). The screen goes back to how it was, with
      // no error text and no spinner left running.
      if (!mounted) return;
      setState(() {
        _isConsensusGenerating = false;
        _tickerItems = prevItems;
        _currentPrompt = prevPrompt;
        _promptTime = prevTime;
        _consensusRatio = prevRatio;
        _consensusSummary = prevSummary;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Load conversation and immediately send user there in expanded view
  void _loadAndExpandSession(ConversationHistorySession session) {
    final jobId = session.id.split('_').first;
    if (_jobsById.containsKey(jobId)) {
      setState(() {
        _closeAllPanes();
        _tickerItems = [];
        _applyJob(_jobsById[jobId]!, restored: true);
        _expandedModelIds.clear();
        if (session.targetModelId != null) _expandedModelIds.add(session.targetModelId!);
      });
      return;
    }
    setState(() {
      _activeDrawer = null;
      _localHistoryModel = null;
      _zoomedMessage = null;
      _isMobileSideNavOpen = false;

      final targetId = session.targetModelId ?? (session.modelIds.isNotEmpty ? session.modelIds.first : _selectedModelIds.first);
      
      // Ensure target model is in selected list so it appears in the active rows
      if (!_selectedModelIds.contains(targetId)) {
        _selectedModelIds.insert(0, targetId);
      }

      // Ensure active category matches target model's category
      final targetDef = ModelRoster.byId(targetId);
      if (targetDef != null && !targetDef.categories.contains(_activeCategory) && targetDef.categories.isNotEmpty) {
        _activeCategory = targetDef.categories.first;
      }

      final idx = _tickerItems.indexWhere((it) => it.modelDef.id == targetId);
      if (idx != -1) {
        _tickerItems[idx] = _tickerItems[idx].copyWith(
          conversation: session.messages,
          summary: session.summary,
          relativeTime: session.relativeTime,
        );
      }

      _expandedModelIds.clear();
      _expandedModelIds.add(targetId);
    });
  }

  bool _browserOpen = false;

  Future<void> _openBrowserForTab(String tabId) async {
    // The start page depends on whether the server answered (browser_urls.dart).
    await _booted.future.timeout(const Duration(seconds: 4), onTimeout: () {});
    if (!mounted) return;
    setState(() {
      _activeDrawer = null;
      _browserOpen = true;
    });
    showDialog(
      context: context,
      // Row 10 (v8.3): a tap outside must not close the browser; only its
      // close control (or Escape) does.
      barrierDismissible: false,
      barrierColor: VOverlay.scrim,
      builder: (ctx) {
        return InAppBrowserSheet(
          initialTabId: tabId,
          tabs: _browserTabs,
          onTabUpdated: (updated) {
            setState(() {
              final idx = _browserTabs.indexWhere((t) => t.id == updated.id);
              if (idx != -1) _browserTabs[idx] = updated;
            });
          },
          onNewUserTab: (newTab) {
            setState(() {
              _browserTabs.add(newTab);
            });
          },
        );
      },
    ).then((_) {
      if (mounted) setState(() => _browserOpen = false);
    });
  }

  Widget _buildSideNav({required bool isMobile}) {
    // REQ-21 visual language: a slim detached rail of circular glass buttons sits at
    // the screen edge; the contextual panel content opens beside it when summoned.
    final surface = _currentActiveSurface;
    final String? railKey = switch (surface) {
      ActiveWorkSurface.chat => _isMobileSideNavOpen ? _chatSection : null,
      ActiveWorkSurface.smartgen => _smartGenView,
<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
      ActiveWorkSurface.market => _marketCategory,
      ActiveWorkSurface.themes =>
        _isMobileSideNavOpen && _themeSection == 'search' ? 'search' : (_activeDrawer == 'premium' ? 'premium' : (_activeDrawer == 'music' ? 'music' : 'gallery')),
=======
      ActiveWorkSurface.market => _isMobileSideNavOpen ? 'search' : _marketCategory,
      ActiveWorkSurface.themes => _activeDrawer == 'premium' ? 'premium' : (_activeDrawer == 'music' ? 'music' : 'gallery'),
>>>>>>> C:\Users\D\Documents\mavis\.mergework\t
      ActiveWorkSurface.browser => null,
      ActiveWorkSurface.files => _isMobileSideNavOpen ? 'categories' : _filesCategory,
    };

    void togglePanel(void Function() apply, bool same) {
      setState(() {
        apply();
        _isMobileSideNavOpen = same ? !_isMobileSideNavOpen : true;
      });
<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
  }


  void _onRailSelect(String key) {
    final surface = _currentActiveSurface;

    switch (surface) {
      case ActiveWorkSurface.chat:
        // 'search' is item 1 (user contract): the panel opens on the search
        // section, which spans local + global history.
        if (key == 'new') {
          setState(() => _isMobileSideNavOpen = false);
          _openHomeComposer();
        } else {
          _togglePanel(() => _chatSection = key, key == _chatSection);
        }
      case ActiveWorkSurface.smartgen:
        setState(() {
          if (key == 'search') {
            _isMobileSideNavOpen = true; // panel: card search
          } else {
            _isMobileSideNavOpen = false;
            if (key != 'new') _smartGenView = key;
          }
        });
      case ActiveWorkSurface.market:
        if (key == 'gallery') {
          _requestSwitchSurface('themes');
        } else {
          setState(() {
            _isMobileSideNavOpen = false;
            _marketCategory = key; // 'search' | 'discover' | 'mine' — real views
          });
        }
      case ActiveWorkSurface.themes:
        if (key == 'search') {
          _togglePanel(() => _themeSection = 'search', _themeSection == 'search');
        } else {
          setState(() {
            _isMobileSideNavOpen = false;
            _themeSection = key;
            _activeDrawer = key == 'gallery' ? 'themes' : key;
          });
        }
      case ActiveWorkSurface.browser:
        break; // the browser carries its own rail inside the sheet
      case ActiveWorkSurface.files:
        setState(() {
          if (key == 'categories') {
            _isMobileSideNavOpen = !_isMobileSideNavOpen; // panel: source filters
          } else if (key == 'upload') {
            _isMobileSideNavOpen = false;
            _filesUploadTick.value++; // FilesScreen listens and runs the picker
          } else {
            _isMobileSideNavOpen = false;
            _filesCategory = key; // 'search' | 'music' — real FilesScreen modes
          }
        });
    }
  }

  Widget _buildRailLayer(TickerLayout layout) {
    final surface = _currentActiveSurface;
    final entries = sideRailEntries(surface);
    if (entries.isEmpty) return const SizedBox.shrink();
    // Drawn natively at portrait size. It used to be an FRail positioned inside
    // a FigmaStage scaled from the 2610x1468 landscape scene, which collapsed it
    // to a ~22pt sliver with iconSize = tab * 0.55 - a third of the dock's
    // controls beside them, which is why it read as a toy. The rail is a nav,
    // not a scaled screenshot, so it is sized against the dock like one.
    //
    // It also sits in the field ABOVE the lower group, not centred in the
    // screen. Centred, its bottom edge lands under the composer as soon as the
    // screen is shorter than 932 - at 393x852 the rail ran to 553pt against a
    // composer top of 471pt and covered the Consensus row. The rail is nav for
    // the content field; the ticker, composer and dock own the bottom.
    final viewport = MediaQuery.of(context).size;
    const top = TickerSheet.gutter;
    final floor = layout.composer.height > 0 && !layout.composer.isEmpty
        ? layout.composer.top
        : (layout.summaries.height > 0 ? layout.summaries.top : viewport.height - TickerSheet.dockInset);
    final band = math.max(0.0, floor - TickerSheet.gutter - top);
    // Capsule chrome: VOrnament pads 5 a side, items are 6 apart.
    const chrome = 10.0, pitch = 6.0;
    final n = entries.length;
    final fit = (band - chrome - (n - 1) * pitch) / n;
    final size = fit < Kit.controlCircle ? math.max(28.0, fit) : Kit.controlCircle;
    return Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: TickerSheet.gutter, top: top),
        child: SizedBox(
          // The rail is centred in THIS box, which is the field above the lower
          // group - not in the screen. Centring it in the screen put its bottom
          // edge under the composer: invisible at 430 because the collapsed
          // ticker is narrow and centred, but with the thread open the group
          // spans the full width and the rail sat on the Consensus row at 393.
          height: band,
          child: Align(
            alignment: Alignment.centerLeft,
            child: VOrnamentRail(
              key: ValueKey(surface),
              size: size,
              items: [for (final e in entries) VRailItem(e.icon, e.label)],
              active: entries.indexWhere((e) => e.key == _railKey()),
              onSelect: (i) => _onRailSelect(entries[i].key),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMediaStage(double composerTop) => MediaStageContent(
        key: ValueKey('media-${_activeCategory.name}'),
        field: MediaStageLayout.forField(MediaQuery.of(context).size, floorTop: composerTop).field,
        items: _mediaGens[_activeCategory]!,
        onRemix: (p) => _restoreText.value = p,
        onNotice: _notice,
        onOptions: () => setState(() => _genOptionsOpen = true),
      );

  Widget _buildSideNav({required bool isMobile}) {
=======
    }

>>>>>>> C:\Users\D\Documents\mavis\.mergework\t
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
        if (_isMobileSideNavOpen) ...[
=======
        SideNavRail(
          surface: surface,
          activeKey: railKey,
          compact: isMobile,
          onSelect: (key) {
            switch (surface) {
              case ActiveWorkSurface.chat:
                if (key == 'new') {
                  setState(() => _isMobileSideNavOpen = false);
                  _openHomeComposer();
                } else {
                  togglePanel(() => _chatSection = key, key == _chatSection);
                }
              case ActiveWorkSurface.smartgen:
                setState(() {
                  _isMobileSideNavOpen = false;
                  if (key != 'new') _smartGenView = key;
                });
              case ActiveWorkSurface.market:
                if (key == 'search') {
                  togglePanel(() {}, true);
                } else {
                  setState(() {
                    _isMobileSideNavOpen = false;
                    _marketCategory = key;
                  });
                }
              case ActiveWorkSurface.themes:
                setState(() {
                  _isMobileSideNavOpen = false;
                  _themeSection = key;
                  _activeDrawer = key == 'gallery' ? 'themes' : key;
                });
              case ActiveWorkSurface.browser:
                break;
              case ActiveWorkSurface.files:
                setState(() {
                  _isMobileSideNavOpen = false;
                  _filesCategory = key;
                });
            }
          },
        ),
        if (_isMobileSideNavOpen && surface == ActiveWorkSurface.chat) ...[
>>>>>>> C:\Users\D\Documents\mavis\.mergework\t
          const SizedBox(width: 10),
          ContextualSideNav(
            activeSurface: _currentActiveSurface,
            activeCategory: _activeCategory,
            selectedModelIds: _selectedModelIds,
            localHistory: _localHistorySessions,
            globalHistory: _globalHistorySessions,
            consensusRatio: _consensusRatio,
            consensusSummary: _consensusSummary,
            expandedModelId: _expandedModelIds.isNotEmpty ? _expandedModelIds.first : null,
            chatSection: _chatSection,
            onClose: () => setState(() => _isMobileSideNavOpen = false),
      onSelectCategory: (cat) => setState(() => _activeCategory = cat),
      onToggleModel: (modelId) {
        setState(() {
          if (_selectedModelIds.contains(modelId)) {
            if (_selectedModelIds.length > 1) {
              _selectedModelIds.remove(modelId);
            }
          } else {
            if (_selectedModelIds.length < 9) {
              _selectedModelIds.add(modelId);
            }
          }
        });
      },
      onSelectSession: (sess) => _loadAndExpandSession(sess),
      onOpenConsensus: () => _requestSwitchSurface('consensus'),
      onNewConversation: _openHomeComposer,
      activeSmartGenView: _smartGenView,
      activeSmartGenBoardType: _smartGenBoardType,
      onSelectSmartGenView: (v) => setState(() => _smartGenView = v),
      onSelectSmartGenBoardType: (b) => setState(() => _smartGenBoardType = b),
      activeMarketCategory: _marketCategory,
      onSelectMarketCategory: (c) => setState(() => _marketCategory = c),
      activeThemeSection: _themeSection,
      onPreviewTheme: (t) {
        // A theme search result previews in the gallery: the live preview
        // swaps the wallpaper behind the gallery window.
        setState(() {
          _currentTheme = t;
          _themeSection = 'gallery';
          _activeDrawer = 'themes';
          _isMobileSideNavOpen = false;
        });
      },
      onSelectThemeSection: (s) {
        setState(() {
          _themeSection = s;
          if (s == 'gallery') {
            _activeDrawer = 'themes';
          } else if (s == 'premium') {
            _activeDrawer = 'premium';
          } else if (s == 'music') {
            _activeDrawer = 'music';
          }
        });
      },
      browserTabs: _browserTabs,
      activeBrowserTabId: 'user_default',
      onCloseBrowserTab: (id) => setState(() => _browserTabs.removeWhere((t) => t.id == id)),
      onClearBrowserCache: () {},
      activeFilesCategory: _filesCategory,
      onSelectFilesCategory: (c) => setState(() => _filesCategory = c),
      onRequestSwitchSurface: (surface) {
        final target = switch (surface) {
          ActiveWorkSurface.chat => null,
          ActiveWorkSurface.smartgen => 'smartgen',
          ActiveWorkSurface.market => 'market',
          ActiveWorkSurface.themes => 'themes',
          ActiveWorkSurface.browser => null,
          ActiveWorkSurface.files => 'files',
        };
        _requestSwitchSurface(target);
      },
      onPaneInteraction: () {},
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Max 9 active model rows filtered by active category with fallback
    var categoryPills = _tickerItems
        .where((it) => it.modelDef.categories.contains(_activeCategory) && _selectedModelIds.contains(it.modelDef.id))
        .take(9)
        .toList();

    if (categoryPills.isEmpty) {
      categoryPills = _tickerItems
          .where((it) => it.modelDef.categories.contains(_activeCategory))
          .take(9)
          .toList();
    }

    final activePills = categoryPills;
    final isMobile = MediaQuery.of(context).size.width < 768;

    // The ticker is the bottom window: it sits on the dock, and the composer
    // sits on the ticker rather than through it. One height, two consumers.
    const double dockTop = 74;
    final tickerVisible = !_browserOpen &&
        !(isMobile && _isMobileSideNavOpen) &&
        !const {
          'premium',
          'themes',
          'apps',
          'smartgen',
          'market',
          'files',
          'consensus',
          'music',
        }.contains(_activeDrawer) &&
        !_activeCategory.isMedia &&
        activePills.isNotEmpty;
    final tickerOpen = tickerVisible && _openPill(activePills) != null;
    // One layout resolves the window and the composer together. Neither picks
    // its own box, which is what let the composer become a screen-wide pill.
    final tickerLayout = TickerSheet.layoutFor(
      MediaQuery.of(context).size,
      expanded: tickerOpen,
      tickerVisible: tickerVisible,
      dockTop: dockTop,
    );
    final tickerH = tickerVisible ? tickerLayout.summaries.height : 0.0;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ================= PLANE 0: BACKGROUND WALLPAPER & AMBIENT PARTICLES =================
          // Not built under the Premium Theme Market: the market paints its own
          // opaque #000 -> #111 root and its own ambient loop over the whole
          // viewport, so Plane 0 and the stardust were invisible there while
          // still decoding a full-bleed still on every swipe and forcing a
          // Flutter frame every vsync (stardust ticker) during idle playback.
          if (_activeDrawer != 'premium') ...[
          Positioned.fill(
            child: ThemeLivingBackdrop(
              key: ValueKey('live-${_currentTheme.id}-${_currentTheme.videoPath ?? _currentTheme.assetPath}-${_activeDrawer == 'premium' ? 'ambient' : 'live'}'),
              theme: _currentTheme,
              // Asset-swap: live loop + Builder BackgroundVideo filter when Premium Market
              // (supersedes prior H6 sharp-tint / preferVideo:false)
              // The premium market renders its own ambient loop of the focused theme;
              // Plane 0 stays on the poster there so only one stream is open.
              // The Theme Gallery paints its own room and preview (row 6).
              preferVideo: _activeDrawer != 'premium' && _activeDrawer != 'themes',
              builderAmbient: _activeDrawer == 'premium',
            ),
          ),

          // Ambient stardust overlay removed: D8/R36 both say no particles, and a
          // drifting field is a screensaver, not visionOS.
          ],

          // Base ambient dim. Overlays and work surfaces bring their own VScrim
          // (kit overlay 0.35 + medium blur) so the wallpaper stays visible;
          // the theme gallery keeps a light tint.
          if (_activeDrawer == 'themes')
            Positioned.fill(child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24), child: const SizedBox.expand())),
          Positioned.fill(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              color: Colors.black.withOpacity(
                _activeDrawer == 'themes' ? 0.10 : 0.0,
              ),
            ),
          ),
          // ================= PLANE 1: RESTING WORKSPACE =================
<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
          // The ticker: bottom window, max 40% height, summaries in the left
          // 50%. Drawn at portrait size rather than scaling the 2610x1468
          // wechat scene, which collapsed to a ~150pt sliver at 430pt wide.
          if (tickerVisible)
            Positioned(
              left: 0,
              right: 0,
              bottom: dockTop + TickerSheet.gutter,
              height: tickerH,
              // The window is narrower than the screen, so it is centred on
              // the canvas rather than pinned to the gutter.
              child: Center(child: TickerSheet(
                items: activePills,
                openId: _openPill(activePills)?.modelDef.id,
                onOpen: _onTogglePill,
                onReply: (t) {
                  final o = _openPill(activePills);
                  if (o != null) _onSendInlineReply(o.modelDef.id, t);
                },
                onTapMessage: (msg) => setState(() {
                  _zoomedMessage = msg;
                  _zoomedModelDef = _openPill(activePills)?.modelDef;
                }),
                consensusTitle: _consensusRatio.contains('Consensus') ? _consensusRatio : '$_consensusRatio Consensus',
                consensusLine: _isConsensusGenerating ? 'Comparing responses' : _consensusSummary,
                onConsensus: () => setState(() => _activeDrawer = 'consensus'),
                onClose: _openPill(activePills) == null ? null : () => _onTogglePill(_openPill(activePills)!.modelDef.id),
              )),
            ),
          // Map row 13: the media ticker (wechat IMAGE 2013:71) at its own size.
          if (!_browserOpen && !(isMobile && _isMobileSideNavOpen) && !const {'premium', 'themes', 'apps', 'smartgen', 'market', 'files', 'consensus', 'music'}.contains(_activeDrawer) && _activeCategory.isMedia && (_mediaGens[_activeCategory]?.isNotEmpty ?? false))
            Positioned.fill(child: _buildMediaStage(tickerLayout.composer.top)),

          // Map row 8: the composer is a bar on the window it types into. Collapsed it
          // rides on the summaries window; expanded it rides on the thread. It is
          // never wider than that window and never wider than the screen - the
          // previous full-width pill was the single largest thing wrong with the
          // composition.
          if (!_browserOpen && !(isMobile && _isMobileSideNavOpen) && !const {'premium', 'themes', 'apps', 'smartgen', 'market', 'files', 'consensus', 'music'}.contains(_activeDrawer))
            Positioned(
              left: tickerLayout.composer.left,
              bottom: MediaQuery.of(context).size.height - tickerLayout.composer.bottom,
              width: tickerLayout.composer.width,
              height: tickerLayout.composer.height,
              child:
              FloatingPrompt(
                summoned: _isComposerSummoned,
                busy: _busy,
                onSubmitPrompt: (text, files) => _onSendPrompt(text, files),
                onSummon: () => setState(() {
                  _closeAllPanes();
                  _isComposerSummoned = true;
                }),
                onTuck: () => setState(() => _isComposerSummoned = false),
                mode: _mode,
                onMode: (m) => setState(() => _mode = m),
                private: _incognito,
                onPrivate: (v) => setState(() => _incognito = v),
                offline: _apiChecked && !ColliderApi.instance.online,
                category: _activeCategory,
                onCategory: (c) => setState(() => _activeCategory = c),
                onOpenOptions: () => setState(() => _genOptionsOpen = true),
                restoreText: _restoreText,
                generateTick: _generateTick,
=======
          // Hidden during Premium Theme Market (Body) so ticker chrome doesn't bleed through
          if (!_browserOpen && !(isMobile && _isMobileSideNavOpen) && !const {'premium', 'themes', 'apps', 'smartgen', 'market', 'files', 'consensus'}.contains(_activeDrawer))
          Positioned.fill(
            bottom: 74,
            child: SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ================= PLANE 1: THE SPATIAL WINDOW CANVAS =================
                    // Compact, content-hugging half-width layout with generous negative space
                    Center(
                      child: Container(
                        // Master Spec §4.2: height strictly <= 40% of screen height at all times,
                        // width strictly equal to the nav bar width, never more than 50% of screen.
                        constraints: BoxConstraints(
                          // Never more than 50% of viewport width (user layout contract),
                          // and never wider than the nav capsule it sits above.
                          // With the side rail showing, the window sits beside it (12 px either side), never under it.
                          maxWidth: isMobile && _mediaShowing
                              ? MediaQuery.of(context).size.width - (_railVisible ? 81 : 24)
                              : isMobile
                              ? (_railVisible
                                  ? (MediaQuery.of(context).size.width - 81).clamp(220.0, _expandedModelIds.isNotEmpty ? 560.0 : 330.0)
                                  : (MediaQuery.of(context).size.width - (_isComposerSummoned || _expandedModelIds.isNotEmpty ? 24 : 120)).clamp(220.0, _expandedModelIds.isNotEmpty ? 560.0 : 330.0))
                              : (_expandedModelIds.isNotEmpty ? 760.0 : 480.0),
                          // Map row 13: a generation gets the room to show the media and its panel.
                          maxHeight: MediaQuery.of(context).size.height * (_mediaShowing ? 0.80 : _isComposerSummoned ? 0.62 : 0.52),
                        ),
                        margin: isMobile && _railVisible
                            ? const EdgeInsets.only(left: 69, right: 12)
                            : EdgeInsets.symmetric(horizontal: isMobile ? 12 : 24),
                        child: EdgeLightDrift(radius: VRadius.card, child: VGlass(
                          radius: VRadius.card,
                          material: VMaterial.resting,
                          padding: const EdgeInsets.fromLTRB(VSpace.xs, VSpace.xs, VSpace.xs, 6),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                            // Pinned consensus row: score and the winning essence, verbatim.
                            if (!_activeCategory.isMedia && _tickerItems.isNotEmpty) ...[
                              AmbientGlow(color: Colors.white, radius: 20, min: 0.06, max: 0.20, period: const Duration(milliseconds: 5200), child: ConsensusRow(
                                agreementRatio: _consensusRatio,
                                summary: _consensusSummary,
                                isGenerating: _isConsensusGenerating,
                                onTap: () => _onTogglePill(_kConsensusId)),
                              ),
                              const SizedBox(height: 8),
                            ],

                            // Model Ticker (map row 15, WeChat 0-639, D51): the
                            // collapsed cards are a left column; the opened answer
                            // fills the middle and closes with its own button.
                            if (!_mediaStageOn) Flexible(child: _buildTicker(isMobile)),

                            const SizedBox(height: 8),

                            // Pinned prompt: condensed above the dock, opens in place as the composer.
                            FloatingPrompt(
                              summoned: _isComposerSummoned,
                              busy: _busy,
                              onSubmitPrompt: (text, files) => _onSendPrompt(text, files),
                              onSummon: () => setState(() {
                                _closeAllPanes();
                                _isComposerSummoned = true;
                              }),
                              onTuck: () => setState(() => _isComposerSummoned = false),
                              mode: _mode,
                              onMode: (m) => setState(() => _mode = m),
                              private: _incognito,
                              onPrivate: (v) => setState(() => _incognito = v),
                              offline: _apiChecked && !ColliderApi.instance.online,
                              category: _activeCategory,
                              onCategory: (c) => setState(() => _activeCategory = c),
                              onOpenOptions: () => setState(() => _genOptionsOpen = true),
                              restoreText: _restoreText,
                              generateTick: _generateTick,
                            ),
                          ],
                        )),
                      ),
                    ),
                  ),
                ],
>>>>>>> C:\Users\D\Documents\mavis\.mergework\t
              ),
            ),
          ),
        ),




          // v8.3.1: row 13 media gen window ported from v8.4 (Figma 2013:71).
          if (!_browserOpen && !(isMobile && _isMobileSideNavOpen) && !const {'premium', 'themes', 'apps', 'smartgen', 'market', 'files', 'consensus', 'music'}.contains(_activeDrawer) && _mediaStageOn)
            Positioned.fill(bottom: 210, child: _buildMediaStage()),

          // ================= PLANE 2: APPS POPUP PANE =================
          // Middle neutral area, no visible canvas, blurred background, clickaway + close icon
          if (_activeDrawer == 'apps')
            Positioned.fill(
              child: AppsPopupPane(
                onClose: () => setState(() => _activeDrawer = null),
                onOpenSmartGen: () => _requestSwitchSurface('smartgen'),
                onOpenDiscoverMarket: () => _requestSwitchSurface('market'),
                onOpenThemeGallery: () => _requestSwitchSurface('themes'),
                onOpenPremiumMarketplace: () => _requestSwitchSurface('premium'),
                onOpenFiles: () => _requestSwitchSurface('files'),
                onOpenMusicPlayer: () => _requestSwitchSurface('music'),
                onOpenBrowser: () => _openBrowserForTab('user_default'),
<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
                onOpenAccount: () => setState(() => _activeDrawer = 'account'),
=======
                onOpenSettings: () => setState(() { _activeDrawer = null; _settingsOpen = true; }),
>>>>>>> C:\Users\D\Documents\mavis\.mergework\t
              ),
            ),

          // ================= PLANE 3: LOCAL MODEL HISTORY PANE =================
          // Centered popup pane, searches body & title, relative timestamps
          if (_localHistoryModel != null)
            Positioned.fill(
              child: LocalHistoryPane(
                modelDef: _localHistoryModel!,
                // Real history only (D30): no invented fallback session.
                sessions: _localHistorySessions[_localHistoryModel!.id] ?? const [],
                onSelectSession: (sess) => _loadAndExpandSession(sess),
                onClose: () => setState(() => _localHistoryModel = null),
              ),
            ),

          // ================= PLANE 4: MESSAGE ZOOM OVERLAY =================
          // Dimmed/blurred backdrop, no visible window, faded edges, bottom actions
          if (_zoomedMessage != null && _zoomedModelDef != null)
            Positioned.fill(
              child: MessageZoomOverlay(
                message: _zoomedMessage!,
                modelName: _zoomedModelDef!.label,
                providerColor: _zoomedModelDef!.providerColor,
                onClose: () => setState(() => _zoomedMessage = null),
                onBranchIsolated: () {
                  _onSendInlineReply(_zoomedModelDef!.id, "Branched branch from zoomed message.");
                },
              ),
            ),

          // ================= PLANE 5: DRAWERS & DURABLE WORK SURFACES =================
          if (_activeDrawer == 'history')
            Positioned.fill(
              child: HistoryDrawer(
                sessions: _globalHistorySessions,
                onSelectSession: (sess) => _loadAndExpandSession(sess),
                onClose: () => setState(() => _activeDrawer = null),
              ),
            ),

          if (_activeDrawer == 'model_ladder')
            Positioned.fill(
              child: ModelLadderDrawer(
                activeCategory: _activeCategory,
                selectedModelIds: _selectedModelIds,
                onSelectCategory: (cat) {
                  setState(() {
                    _activeCategory = cat;
                  });
                },
                onToggleModel: (modelId) {
                  setState(() {
                    if (_selectedModelIds.contains(modelId)) {
                      if (_selectedModelIds.length > 1) {
                        _selectedModelIds.remove(modelId);
                      }
                    } else {
                      if (_selectedModelIds.length < 9) {
                        _selectedModelIds.add(modelId);
                      }
                    }
                  });
                },
                onClose: () => setState(() => _activeDrawer = null),
              ),
            ),

          if (_activeDrawer == 'themes')
            Positioned.fill(
              child: WindowlessThemeScroller(
                currentTheme: _currentTheme,
                // v8.3.1: browsing never changes the app background (only Set does).
                onLivePreview: (_) {},
                onConfirmTheme: (theme) => setState(() {
                  _currentTheme = theme;
                  _savedThemeBeforePreview = theme;
                  _activeDrawer = null;
                }),
                onCancel: () => setState(() {
                  _currentTheme = _savedThemeBeforePreview;
                  _activeDrawer = null;
                }),
                onUpgradeTier: () => setState(() => _activeDrawer = 'premium'),
              ),
            ),

          if (_activeDrawer == 'premium')
            Positioned.fill(
              // Swipe down returns to the free Theme Gallery.
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onVerticalDragEnd: (d) {
                  if ((d.primaryVelocity ?? 0) > 300) setState(() => _activeDrawer = 'themes');
                },
                child: PremiumThemeMarketView(
                currentTheme: _currentTheme,
                onApplyTheme: (theme) => setState(() {
                  _currentTheme = theme;
                  _savedThemeBeforePreview = theme;
                  _activeDrawer = null;
                }),
                onPreviewTheme: (theme) {
                  // Only the focused theme streams video; warm neighbour posters.
                  ThemeMediaPrefetch.precacheNeighbors(context, WallpaperCatalog.premiumThemes, theme);
                  setState(() {
                    _currentTheme = theme;
                  });
                },
                onClose: () => setState(() => _activeDrawer = null),
              ),
              ),
            ),

          // No songs in the catalog: no Music drawer (v8.3, D46).
          if (_activeDrawer == 'music' && MusicPlayer.library.isNotEmpty)
            Positioned.fill(
              child: MusicCollectionDrawer(
                onClose: () => setState(() => _activeDrawer = null),
              ),
            ),

<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
          if (_activeDrawer == 'settings')
            Positioned.fill(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Full-screen covers separate planes: blur + dim, tap to close.
                  VScrim(onTap: () => setState(() => _activeDrawer = null)),
                  SettingsDrawer(
                    onClose: () => setState(() => _activeDrawer = null),
                    incognito: _incognito,
                    autosave: _autosave,
                    onIncognito: (v) => setState(() => _incognito = v),
                    onAutosave: (v) => setState(() => _autosave = v),
                    onAccount: () => setState(() => _activeDrawer = 'account'),
                  ),
                ],
              ),
            ),
=======
>>>>>>> C:\Users\D\Documents\mavis\.mergework\t

          if (_activeDrawer == 'account')
            Positioned.fill(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  VScrim(onTap: () => setState(() => _activeDrawer = null)),
                  AccountSheet(tier: ModelTier.free, onClose: () => setState(() => _activeDrawer = null)),
                ],
              ),
            ),

          // Durable work surfaces sit over one shared scrim (kit overlay + medium blur).
          if (_activeDrawer == 'smartgen' || _activeDrawer == 'market' || _activeDrawer == 'files')
            const Positioned.fill(child: VScrim()),

          if (_activeDrawer == 'smartgen')
            Positioned(
              left: isMobile ? 0 : 360,
              right: 0,
              top: 0,
              bottom: 78,
              child: SmartGenScreen(
                onClose: () => _requestSwitchSurface(null),
              ),
            ),

          if (_activeDrawer == 'market')
            Positioned(
              left: isMobile ? 0 : 360,
              right: 0,
              top: 0,
              bottom: 78,
              child: MarketScreen(
                onClose: () => _requestSwitchSurface(null),
                onUsePrompt: (p) => _onSendPrompt(p),
                onNotice: _notice,
              ),
            ),

          // v8.2 round 3 (D31): the Tiers screen (invented prices, dead
          // upgrade buttons) and the Skills screen (toggles wired to nothing)
          // were reachable only by deep link; both are deleted.

          if (_activeDrawer == 'files')
            Positioned(
              left: isMobile ? 0 : 360,
              right: 0,
              top: 0,
              bottom: 78,
              child: FilesScreen(
<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
                category: _filesCategory,
                uploadTick: _filesUploadTick,
=======
>>>>>>> C:\Users\D\Documents\mavis\.mergework\t
                onClose: () => _requestSwitchSurface(null),
              ),
            ),

          if (_activeDrawer == 'consensus')
            Positioned.fill(
              // The app shell bar stays on every screen (requirement 7).
              bottom: isMobile ? 78 : 0,
              child: ConsensusWebView(
                job: _currentJobId == null ? null : _jobsById[_currentJobId],
                onClose: () => setState(() => _activeDrawer = null),
              ),
            ),

          // Map row 17: generation options for the active media category.
          if (_genOptionsOpen && _activeCategory.isMedia && _activeDrawer == null)
            Positioned.fill(
              bottom: 74,
              child: GenOptionsSheet(
                category: _activeCategory,
                models: [for (final id in _selectedModelIds) if (ModelRoster.byId(id) != null) ModelRoster.byId(id)!],
                settings: _genSettings[_activeCategory]!,
                references: _genRefs[_activeCategory] ?? const [],
                onReferences: (r) => setState(() => _genRefs[_activeCategory] = r),
                previewUrl: _mediaGens[_activeCategory]?.where((g) => g.url != null).firstOrNull?.url,
                posterFallback: _currentTheme.stillPath ?? _currentTheme.assetPath,
                onChanged: () => setState(() {}),
                onGenerate: () => setState(() {
                  _genOptionsOpen = false;
                  _isComposerSummoned = true;
                  _generateTick.value++;
                }),
                onClose: () => setState(() => _genOptionsOpen = false),
              ),
            ),

          // ================= PLANE 3: CONTEXTUAL SIDE NAV =================
<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
          if (_isMobileSideNavOpen && _railVisible)
            Positioned.fill(
              child: VScrim(onTap: () => setState(() => _isMobileSideNavOpen = false)),
            ),
          // The tab bar ornament: the screen's own Figma tab bar (v8.4).
          if (_railVisible) Positioned.fill(child: _buildRailLayer(tickerLayout)),
          // The contextual panel follows the surface: chat history / search,
          // Smart Gen card search, theme search, Files categories.
          if (_railVisible && _isMobileSideNavOpen)
=======
          if (isMobile) ...[
            // Mobile backdrop when side nav is open
            if (_isMobileSideNavOpen && _railVisible)
              Positioned.fill(
                child: VScrim(onTap: () => setState(() => _isMobileSideNavOpen = false)),
              ),

            // REQ-21: the rail ornament is present on the resting canvas and every
            // durable work surface; focused overlays own the stage while open.
            if (_railVisible)
              Positioned(
                left: 10,
                bottom: 84,
                child: _buildSideNav(isMobile: true),
              ),
          ] else ...[
            if (_railVisible)
>>>>>>> C:\Users\D\Documents\mavis\.mergework\t
            Positioned(
              left: 12,
              bottom: 84,
              child: _buildSideNav(isMobile: false),
            ),
          ],

          // ================= MUSIC WIDGET: the one instance =================
          // v8.3 (DEVIATIONS.md D38): shown only while switched on in Settings;
          // own layer + own drag state; pinned wherever the user puts it
          // inside the safe area above the bar; position persisted.
          Positioned.fill(
              // Keyed: the conditional layers before it come and go, and the
              // widget's expanded / drag state must survive that.
              key: const ValueKey('floating-music'),
              child: FloatingMusic(
                overMarket: _activeDrawer == 'premium',
                // Full-screen focused surfaces own the screen (D26).
                hidden: const {'music', 'consensus'}.contains(_activeDrawer) ||
                    _zoomedMessage != null ||
                    _localHistoryModel != null,
                onOpenCollection: () => _openDrawer('music'),
              ),
            ),

          // ================= PLANE 4: PERMANENT BOTTOM DOCK =================
          // Shown on every screen, the Premium Theme Market included (the market
          // reserves its height; see PremiumThemeMarketView.bottomBarReserve).
          // Hidden on phone widths while consensus is open: the scene has its own back control.
          // v8.3.1: Settings opens over the current screen (no reset), blurred behind.
          if (_settingsOpen)
            Positioned.fill(
              child: SettingsDrawer(
                onClose: () => setState(() => _settingsOpen = false),
                incognito: _incognito,
                autosave: _autosave,
                onIncognito: (v) => setState(() => _incognito = v),
                onAutosave: (v) => setState(() => _autosave = v),
                onAccount: () => setState(() { _settingsOpen = false; _activeDrawer = 'account'; }),
              ),
            ),

          Positioned(
            left: 0,
            right: 0,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: Center(
                child: SpecularSweep(radius: 40, child: PermanentNavBar(
                  isComposerSummoned: _isComposerSummoned,
                  onToggleComposer: _toggleComposer,
                  onHome: () {
                    if (_activeDrawer != null) {
                      _requestSwitchSurface(null);
                    } else {
                      _openHomeComposer();
                    }
                  },
                  onApps: () => _openDrawer('apps'),
                  onSettings: () => setState(() => _settingsOpen = !_settingsOpen),
                  activeDrawer: _activeDrawer,
                )),
              ),
            ),
          ),

        ],
      ),
    );
  }
}

