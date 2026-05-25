import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ScanMangaLibraryApp());
}

class ScanMangaLibraryApp extends StatelessWidget {
  const ScanMangaLibraryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Scan Manga Library',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.deepPurple,
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

class SavedPage {
  final String title;
  final String url;
  final String status;
  final String savedAt;
  final String lastOpenedAt;

  const SavedPage({
    required this.title,
    required this.url,
    required this.status,
    required this.savedAt,
    required this.lastOpenedAt,
  });

  SavedPage copyWith({
    String? title,
    String? url,
    String? status,
    String? savedAt,
    String? lastOpenedAt,
  }) {
    return SavedPage(
      title: title ?? this.title,
      url: url ?? this.url,
      status: status ?? this.status,
      savedAt: savedAt ?? this.savedAt,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'url': url,
      'status': status,
      'savedAt': savedAt,
      'lastOpenedAt': lastOpenedAt,
    };
  }

  factory SavedPage.fromJson(Map<String, dynamic> json) {
    return SavedPage(
      title: json['title'] ?? 'Sans titre',
      url: json['url'] ?? '',
      status: json['status'] ?? 'À lire',
      savedAt: json['savedAt'] ?? '',
      lastOpenedAt: json['lastOpenedAt'] ?? '',
    );
  }
}

class StorageService {
  static const String pagesKey = 'saved_pages';

  Future<List<SavedPage>> loadPages() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(pagesKey);

    if (raw == null || raw.isEmpty) {
      return [];
    }

    try {
      final decoded = jsonDecode(raw);

      if (decoded is! List) {
        return [];
      }

      return decoded
          .whereType<Map>()
          .map((item) => SavedPage.fromJson(Map<String, dynamic>.from(item)))
          .where((page) => page.url.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> savePages(List<SavedPage> pages) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode(pages.map((page) => page.toJson()).toList());
    await prefs.setString(pagesKey, raw);
  }

  Future<void> addOrUpdatePage(SavedPage page) async {
    final pages = await loadPages();
    final index = pages.indexWhere((item) => item.url == page.url);

    if (index >= 0) {
      pages[index] = page;
    } else {
      pages.insert(0, page);
    }

    await savePages(pages);
  }

  Future<void> replacePageUrl({
    required String oldUrl,
    required String newUrl,
    required String newTitle,
  }) async {
    final pages = await loadPages();
    final index = pages.indexWhere((page) => page.url == oldUrl);

    if (index < 0) {
      return;
    }

    final existing = pages[index];

    pages[index] = existing.copyWith(
      title: newTitle.trim().isEmpty ? existing.title : newTitle,
      url: newUrl,
      status: existing.status == 'À lire' ? 'En cours' : existing.status,
      lastOpenedAt: DateTime.now().toIso8601String(),
    );

    await savePages(pages);
  }

  Future<void> deletePage(String url) async {
    final pages = await loadPages();
    pages.removeWhere((page) => page.url == url);
    await savePages(pages);
  }

  Future<void> updateStatus(String url, String status) async {
    final pages = await loadPages();
    final index = pages.indexWhere((page) => page.url == url);

    if (index >= 0) {
      pages[index] = pages[index].copyWith(status: status);
      await savePages(pages);
    }
  }

  Future<void> updateLastOpened(String url) async {
    final pages = await loadPages();
    final index = pages.indexWhere((page) => page.url == url);

    if (index >= 0) {
      pages[index] = pages[index].copyWith(
        lastOpenedAt: DateTime.now().toIso8601String(),
      );
      await savePages(pages);
    }
  }
}

enum HomeTab {
  browser,
  library,
  history,
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  HomeTab currentTab = HomeTab.browser;
  String currentUrl = 'https://www.google.com';
  String? openedFromLibraryUrl;

  void openUrl(String url, {String? libraryUrl}) {
    setState(() {
      currentUrl = normalizeUrl(url);
      openedFromLibraryUrl = libraryUrl;
      currentTab = HomeTab.browser;
    });
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;

    switch (currentTab) {
      case HomeTab.browser:
        body = BrowserScreen(
          initialUrl: currentUrl,
          libraryEntryUrl: openedFromLibraryUrl,
        );
        break;
      case HomeTab.library:
        body = LibraryScreen(
          onOpenUrl: (url) => openUrl(url, libraryUrl: url),
        );
        break;
      case HomeTab.history:
        body = HistoryScreen(
          onOpenUrl: (url) => openUrl(url, libraryUrl: url),
        );
        break;
    }

    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentTab.index,
        onDestinationSelected: (index) {
          setState(() {
            currentTab = HomeTab.values[index];
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.public),
            label: 'Navigateur',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmarks),
            label: 'Bibliothèque',
          ),
          NavigationDestination(
            icon: Icon(Icons.history),
            label: 'Historique',
          ),
        ],
      ),
    );
  }
}

class BrowserScreen extends StatefulWidget {
  final String initialUrl;
  final String? libraryEntryUrl;

  const BrowserScreen({
    super.key,
    required this.initialUrl,
    required this.libraryEntryUrl,
  });

  @override
  State<BrowserScreen> createState() => BrowserScreenState();
}

class BrowserScreenState extends State<BrowserScreen> {
  final StorageService storage = StorageService();
  final TextEditingController urlController = TextEditingController();

  late final WebViewController webViewController;

  String currentUrl = '';
  String currentTitle = 'Page web';
  String? trackedLibraryUrl;
  int progress = 0;

  @override
  void initState() {
    super.initState();

    currentUrl = normalizeUrl(widget.initialUrl);
    trackedLibraryUrl = widget.libraryEntryUrl;
    urlController.text = currentUrl;

    webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (value) {
            if (!mounted) return;
            setState(() {
              progress = value;
            });
          },
          onPageStarted: (url) {
            if (!mounted) return;
            setState(() {
              currentUrl = url;
              urlController.text = url;
              progress = 0;
            });
          },
          onPageFinished: (url) async {
            final title = await webViewController.getTitle();
            final cleanTitle = title?.trim().isNotEmpty == true
                ? title!.trim()
                : url;

            if (!mounted) return;
            setState(() {
              currentUrl = url;
              urlController.text = url;
              currentTitle = cleanTitle;
              progress = 100;
            });

            if (trackedLibraryUrl != null) {
              await storage.replacePageUrl(
                oldUrl: trackedLibraryUrl!,
                newUrl: url,
                newTitle: cleanTitle,
              );
              trackedLibraryUrl = url;
            } else {
              await storage.updateLastOpened(url);
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(currentUrl));
  }

  @override
  void didUpdateWidget(covariant BrowserScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    final newUrl = normalizeUrl(widget.initialUrl);

    if (newUrl != currentUrl) {
      currentUrl = newUrl;
      trackedLibraryUrl = widget.libraryEntryUrl;
      urlController.text = newUrl;
      webViewController.loadRequest(Uri.parse(newUrl));
    }
  }

  Future<void> goToUrl() async {
    final url = normalizeUrl(urlController.text);

    if (!isValidHttpUrl(url)) {
      showMessage(context, 'URL invalide.');
      return;
    }

    setState(() {
      currentUrl = url;
      urlController.text = url;
      trackedLibraryUrl = null;
    });

    await webViewController.loadRequest(Uri.parse(url));
  }

  Future<void> saveCurrentPage() async {
    final titleController = TextEditingController(text: currentTitle);

    final customTitle = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Ajouter à la bibliothèque'),
          content: TextField(
            controller: titleController,
            decoration: const InputDecoration(
              labelText: 'Nom dans la bibliothèque',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(context, titleController.text.trim());
              },
              child: const Text('Sauvegarder'),
            ),
          ],
        );
      },
    );

    if (customTitle == null) return;

    final now = DateTime.now().toIso8601String();

    final page = SavedPage(
      title: customTitle.isEmpty ? currentTitle : customTitle,
      url: currentUrl,
      status: 'À lire',
      savedAt: now,
      lastOpenedAt: now,
    );

    await storage.addOrUpdatePage(page);

    trackedLibraryUrl = currentUrl;

    if (!mounted) return;
    showMessage(context, 'Page ajoutée à la bibliothèque.');
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          if (progress < 100)
            LinearProgressIndicator(value: progress / 100),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: TextField(
                      controller: urlController,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.go,
                      onSubmitted: (_) => goToUrl(),
                      style: const TextStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        labelText: 'URL',
                        border: OutlineInputBorder(),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  tooltip: 'Ouvrir',
                  onPressed: goToUrl,
                  icon: const Icon(Icons.arrow_forward),
                ),
                const SizedBox(width: 4),
                IconButton.filledTonal(
                  tooltip: 'Ajouter',
                  onPressed: saveCurrentPage,
                  icon: const Icon(Icons.bookmark_add_outlined),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 42,
            child: Row(
              children: [
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Retour',
                  onPressed: () async {
                    if (await webViewController.canGoBack()) {
                      await webViewController.goBack();
                    }
                  },
                  icon: const Icon(Icons.arrow_back),
                ),
                IconButton(
                  tooltip: 'Avancer',
                  onPressed: () async {
                    if (await webViewController.canGoForward()) {
                      await webViewController.goForward();
                    }
                  },
                  icon: const Icon(Icons.arrow_forward),
                ),
                IconButton(
                  tooltip: 'Actualiser',
                  onPressed: () => webViewController.reload(),
                  icon: const Icon(Icons.refresh),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    currentTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: WebViewWidget(controller: webViewController),
          ),
        ],
      ),
    );
  }
}

class LibraryScreen extends StatefulWidget {
  final void Function(String url) onOpenUrl;

  const LibraryScreen({
    super.key,
    required this.onOpenUrl,
  });

  @override
  State<LibraryScreen> createState() => LibraryScreenState();
}

class LibraryScreenState extends State<LibraryScreen> {
  final StorageService storage = StorageService();

  List<SavedPage> pages = [];
  bool loading = true;
  String filter = 'Tous';

  @override
  void initState() {
    super.initState();
    loadPages();
  }

  Future<void> loadPages() async {
    final loadedPages = await storage.loadPages();

    if (!mounted) return;
    setState(() {
      pages = loadedPages;
      loading = false;
    });
  }

  List<SavedPage> get filteredPages {
    if (filter == 'Tous') {
      return pages;
    }

    return pages.where((page) => page.status == filter).toList();
  }

  Future<void> changeStatus(SavedPage page, String status) async {
    await storage.updateStatus(page.url, status);
    await loadPages();
  }

  Future<void> deletePage(SavedPage page) async {
    await storage.deletePage(page.url);
    await loadPages();
  }

  Future<void> openPage(SavedPage page) async {
    await storage.updateLastOpened(page.url);
    widget.onOpenUrl(page.url);
  }

  @override
  Widget build(BuildContext context) {
    final visiblePages = filteredPages;

    return SafeArea(
      child: Column(
        children: [
          AppBar(
            title: const Text('Bibliothèque'),
            actions: [
              IconButton(
                onPressed: loadPages,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: DropdownButtonFormField<String>(
              initialValue: filter,
              decoration: const InputDecoration(
                labelText: 'Filtrer',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: const [
                DropdownMenuItem(value: 'Tous', child: Text('Tous')),
                DropdownMenuItem(value: 'À lire', child: Text('À lire')),
                DropdownMenuItem(value: 'En cours', child: Text('En cours')),
                DropdownMenuItem(value: 'Lu', child: Text('Lu')),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  filter = value;
                });
              },
            ),
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : visiblePages.isEmpty
                    ? const EmptyState(
                        icon: Icons.bookmarks_outlined,
                        title: 'Bibliothèque vide',
                        message:
                            'Ouvre une page dans le navigateur puis appuie sur Ajouter.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: visiblePages.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final page = visiblePages[index];

                          return Card(
                            child: ListTile(
                              title: Text(
                                page.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      page.url,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 4),
                                    Text('Statut : ${page.status}'),
                                  ],
                                ),
                              ),
                              onTap: () => openPage(page),
                              trailing: PopupMenuButton<String>(
                                onSelected: (value) {
                                  if (value == 'open') {
                                    openPage(page);
                                  }

                                  if (value == 'todo') {
                                    changeStatus(page, 'À lire');
                                  }

                                  if (value == 'progress') {
                                    changeStatus(page, 'En cours');
                                  }

                                  if (value == 'done') {
                                    changeStatus(page, 'Lu');
                                  }

                                  if (value == 'delete') {
                                    deletePage(page);
                                  }
                                },
                                itemBuilder: (context) {
                                  return const [
                                    PopupMenuItem(
                                      value: 'open',
                                      child: Text('Ouvrir'),
                                    ),
                                    PopupMenuDivider(),
                                    PopupMenuItem(
                                      value: 'todo',
                                      child: Text('Marquer à lire'),
                                    ),
                                    PopupMenuItem(
                                      value: 'progress',
                                      child: Text('Marquer en cours'),
                                    ),
                                    PopupMenuItem(
                                      value: 'done',
                                      child: Text('Marquer lu'),
                                    ),
                                    PopupMenuDivider(),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Supprimer'),
                                    ),
                                  ];
                                },
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class HistoryScreen extends StatefulWidget {
  final void Function(String url) onOpenUrl;

  const HistoryScreen({
    super.key,
    required this.onOpenUrl,
  });

  @override
  State<HistoryScreen> createState() => HistoryScreenState();
}

class HistoryScreenState extends State<HistoryScreen> {
  final StorageService storage = StorageService();

  List<SavedPage> pages = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    loadHistory();
  }

  Future<void> loadHistory() async {
    final loadedPages = await storage.loadPages();

    loadedPages.sort((a, b) {
      return b.lastOpenedAt.compareTo(a.lastOpenedAt);
    });

    if (!mounted) return;
    setState(() {
      pages = loadedPages
          .where((page) => page.lastOpenedAt.isNotEmpty)
          .toList();
      loading = false;
    });
  }

  Future<void> openPage(SavedPage page) async {
    await storage.updateLastOpened(page.url);
    widget.onOpenUrl(page.url);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          AppBar(
            title: const Text('Historique'),
            actions: [
              IconButton(
                onPressed: loadHistory,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : pages.isEmpty
                    ? const EmptyState(
                        icon: Icons.history,
                        title: 'Aucun historique',
                        message:
                            'Les pages ouvertes depuis la bibliothèque apparaîtront ici.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: pages.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final page = pages[index];

                          return Card(
                            child: ListTile(
                              leading: const Icon(Icons.history),
                              title: Text(
                                page.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(formatDate(page.lastOpenedAt)),
                              onTap: () => openPage(page),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56),
            const SizedBox(height: 12),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

String normalizeUrl(String input) {
  final trimmed = input.trim();

  if (trimmed.isEmpty) {
    return 'https://www.google.com';
  }

  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }

  return 'https://$trimmed';
}

bool isValidHttpUrl(String value) {
  final uri = Uri.tryParse(value);

  if (uri == null) return false;
  if (!uri.hasScheme) return false;
  if (uri.scheme != 'http' && uri.scheme != 'https') return false;
  if (uri.host.isEmpty) return false;

  return true;
}

String formatDate(String isoDate) {
  if (isoDate.isEmpty) {
    return 'Jamais ouvert';
  }

  final date = DateTime.tryParse(isoDate);

  if (date == null) {
    return isoDate;
  }

  String twoDigits(int value) => value.toString().padLeft(2, '0');

  return '${twoDigits(date.day)}/${twoDigits(date.month)}/${date.year} '
      '${twoDigits(date.hour)}:${twoDigits(date.minute)}';
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}

