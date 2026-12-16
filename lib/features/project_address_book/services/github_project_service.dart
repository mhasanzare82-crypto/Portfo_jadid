import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/project_address_book_models.dart';

class GitHubProjectService {
  GitHubProjectService._();

  static final GitHubProjectService instance = GitHubProjectService._();

  static const String _owner = 'mhasanzare82-crypto';
  static const String _repository = 'Portfo_jadid';
  static const String _apiRoot = 'https://api.github.com';
  static const Duration _requestTimeout = Duration(seconds: 25);
  static const Duration _cacheDuration = Duration(minutes: 5);

  ProjectAddressBookSnapshot? _cachedSnapshot;
  DateTime? _cacheTime;

  Future<dynamic> _getJson(String path) async {
    final uri = Uri.parse(_apiRoot + path);
    final response = await http.get(uri, headers: const {
      'Accept': 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
      'User-Agent': 'Portfo-Jadid-Address-Book',
    }).timeout(_requestTimeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final remaining = response.headers['x-ratelimit-remaining'];
      final suffix = remaining == null ? '' : ' (درخواست‌های باقی‌مانده: ' + remaining + ')';
      throw GitHubProjectException(
        'پاسخ GitHub ناموفق بود: HTTP ' +
            response.statusCode.toString() +
            suffix,
      );
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Future<ProjectAddressBookSnapshot> loadSnapshot({
    bool forceRefresh = false,
  }) async {
    final cache = _cachedSnapshot;
    final cachedAt = _cacheTime;
    if (!forceRefresh &&
        cache != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < _cacheDuration) {
      return cache;
    }

    final results = await Future.wait<dynamic>([
      _getJson('/repos/' + _owner + '/' + _repository + '/branches?per_page=100'),
      _getJson('/repos/' + _owner + '/' + _repository +
          '/pulls?state=all&per_page=100&sort=updated&direction=desc'),
    ]);

    final branchJson = results[0] as List<dynamic>;
    final pullJson = results[1] as List<dynamic>;

    final pullRequests = pullJson.map((item) {
      final map = item as Map<String, dynamic>;
      final head = map['head'] as Map<String, dynamic>? ?? const {};
      final base = map['base'] as Map<String, dynamic>? ?? const {};
      return GitHubPullRequestRecord(
        headBranch: (head['ref'] ?? '').toString(),
        baseBranch: (base['ref'] ?? '').toString(),
        title: (map['title'] ?? '').toString(),
        state: (map['state'] ?? '').toString(),
        url: (map['html_url'] ?? '').toString(),
        mergedAt: DateTime.tryParse((map['merged_at'] ?? '').toString()),
        updatedAt: DateTime.tryParse((map['updated_at'] ?? '').toString()),
      );
    }).toList(growable: false);

    final rawBranches = branchJson.map((item) {
      final map = item as Map<String, dynamic>;
      final commit = map['commit'] as Map<String, dynamic>? ?? const {};
      final name = (map['name'] ?? '').toString();
      final metadata = _featureMetadata(name);
      return GitHubBranchRecord(
        name: name,
        sha: (commit['sha'] ?? '').toString(),
        protected: map['protected'] == true,
        featureTitle: metadata.$1,
        featureDescription: metadata.$2,
        sectionId: metadata.$3,
      );
    }).toList(growable: false);

    final main = rawBranches.where((branch) => branch.name == 'main').firstOrNull;
    if (main == null || main.sha.isEmpty) {
      throw const GitHubProjectException('شاخه main در پاسخ GitHub پیدا نشد.');
    }

    final treeJson = await _getJson(
      '/repos/' + _owner + '/' + _repository +
          '/git/trees/' + main.sha + '?recursive=1',
    ) as Map<String, dynamic>;
    if (treeJson['truncated'] == true) {
      throw const GitHubProjectException(
        'فهرست فایل‌های main از محدودیت GitHub عبور کرده است؛ امکان تحلیل کامل مسیرها وجود ندارد.',
      );
    }

    final tree = (treeJson['tree'] as List<dynamic>? ?? const []);
    final mainFiles = tree
        .whereType<Map<String, dynamic>>()
        .where((item) => item['type'] == 'blob')
        .map((item) => (item['path'] ?? '').toString())
        .where((path) => path.isNotEmpty)
        .toSet();

    final sections = _buildSections(mainFiles, rawBranches);
    final snapshot = ProjectAddressBookSnapshot(
      branches: rawBranches,
      pullRequests: pullRequests,
      sections: sections,
      mainFiles: mainFiles,
      fetchedAt: DateTime.now(),
    );

    _cachedSnapshot = snapshot;
    _cacheTime = DateTime.now();
    return snapshot;
  }

  Future<BranchComparisonRecord> compareWithMain(String branchName) async {
    if (branchName == 'main') {
      return const BranchComparisonRecord(
        status: 'شاخه اصلی',
        aheadBy: 0,
        behindBy: 0,
        files: [],
      );
    }

    final encodedBranch = Uri.encodeComponent(branchName);
    final json = await _getJson(
      '/repos/' + _owner + '/' + _repository +
          '/compare/main...' + encodedBranch,
    ) as Map<String, dynamic>;

    final files = (json['files'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((item) => ChangedProjectFile(
              path: (item['filename'] ?? '').toString(),
              status: (item['status'] ?? 'modified').toString(),
              additions: (item['additions'] as num?)?.toInt() ?? 0,
              deletions: (item['deletions'] as num?)?.toInt() ?? 0,
            ))
        .toList(growable: false);

    return BranchComparisonRecord(
      status: (json['status'] ?? 'unknown').toString(),
      aheadBy: (json['ahead_by'] as num?)?.toInt() ?? 0,
      behindBy: (json['behind_by'] as num?)?.toInt() ?? 0,
      files: files,
    );
  }

  List<ProjectFeatureRecord> buildFeatures(ProjectAddressBookSnapshot snapshot) {
    final grouped = <String, List<GitHubBranchRecord>>{};
    for (final branch in snapshot.branches) {
      if (branch.name == 'main') continue;
      grouped.putIfAbsent(branch.featureTitle, () => []).add(branch);
    }

    final features = grouped.entries.map((entry) {
      final first = entry.value.first;
      return ProjectFeatureRecord(
        title: entry.key,
        description: first.featureDescription,
        sectionId: first.sectionId,
        branches: List.unmodifiable(entry.value),
      );
    }).toList()
      ..sort((a, b) => a.title.compareTo(b.title));
    return features;
  }

  List<ProjectSectionRecord> _buildSections(
    Set<String> mainFiles,
    List<GitHubBranchRecord> branches,
  ) {
    final fileGroups = <String, List<String>>{};
    for (final path in mainFiles) {
      final parts = path.split('/');
      if (parts.length < 3 || parts[0] != 'lib') continue;
      String sectionId;
      if (parts[1] == 'features' && parts.length >= 3) {
        sectionId = parts[2];
      } else {
        sectionId = parts[1];
      }
      fileGroups.putIfAbsent(sectionId, () => []).add(path);
    }

    final ids = fileGroups.keys.toList()..sort();
    return ids.map((id) {
      final linkedBranches = branches
          .where((branch) => branch.name != 'main' && branch.sectionId == id)
          .toList(growable: false);
      final paths = fileGroups[id]!..sort();
      return ProjectSectionRecord(
        id: id,
        title: _sectionTitle(id),
        files: List.unmodifiable(paths),
        branches: linkedBranches,
      );
    }).toList(growable: false);
  }

  String _sectionTitle(String id) {
    const titles = <String, String>{
      'account_management': 'مدیریت حساب',
      'trade_management': 'مدیریت معاملات',
      'market': 'بازارها و داده‌های بازار',
      'lbankchartfutures': 'چارت LBank Futures',
      'technical_chart': 'چارت تحلیل تکنیکال',
      'project_address_book': 'آدرس‌ها و دفترچه پروژه',
      'core': 'هسته و تنظیمات برنامه',
      'database': 'پایگاه داده',
    };
    return titles[id] ?? id.replaceAll('_', ' ');
  }

  (String, String, String) _featureMetadata(String branch) {
    final value = branch.toLowerCase();
    if (value == 'main') {
      return ('نسخه اصلی برنامه', 'شاخه پیش‌فرض و مبنای بررسی فایل‌های حاضر در برنامه.', 'features');
    }
    if (value.contains('account-management-account-summary')) {
      return ('خلاصه حساب', 'نمایش اطلاعات و خلاصه وضعیت حساب.', 'account_management');
    }
    if (value.contains('account-management-asset-management')) {
      return ('مدیریت دارایی حساب', 'مدیریت دارایی‌ها و نمادهای ثبت‌شده در حساب.', 'account_management');
    }
    if (value.contains('capital-management')) {
      return ('مدیریت سرمایه', 'ثبت و مدیریت سرمایه و گردش‌های مرتبط با حساب.', 'account_management');
    }
    if (value.contains('profit-loss')) {
      return ('گزارش سود و زیان حساب', 'محاسبه و نمایش سود و زیان حساب و گزارش‌های عملکرد.', 'account_management');
    }
    if (value.contains('profit-target') || value.contains('target-management')) {
      return ('مدیریت اهداف سود حساب', 'تعریف و پیگیری اهداف سود حساب.', 'account_management');
    }
    if (value.contains('account-performance')) {
      return ('عملکرد حساب', 'یکپارچه‌سازی عملکرد حساب، اهداف سود و گزارش سود و زیان.', 'account_management');
    }
    if (value.contains('account-management')) {
      return ('مدیریت حساب', 'صفحه‌ها و اجزای اصلی مدیریت حساب.', 'account_management');
    }
    if (value.contains('open-closed-pnl')) {
      return ('اتصال سود و زیان معاملات به حساب', 'یکپارچه‌سازی سود و زیان معاملات باز و بسته با عملکرد حساب.', 'trade_management');
    }
    if (value.contains('open-trades')) {
      return ('مدیریت معاملات باز', 'نمایش و مدیریت معاملات باز.', 'trade_management');
    }
    if (value.contains('trade-history')) {
      return ('تاریخچه معاملات', 'نمایش سوابق معاملات بسته‌شده.', 'trade_management');
    }
    if (value.contains('new-trade')) {
      return ('ثبت معامله جدید', 'فرم و جریان ثبت معامله جدید.', 'trade_management');
    }
    if (value.contains('trade-overview')) {
      return ('نمای کلی معاملات', 'نمای کلی و خلاصه وضعیت معاملات.', 'trade_management');
    }
    if (value.contains('trade-profit-target')) {
      return ('اهداف سود معاملات', 'مدیریت اهداف سود مرتبط با معامله.', 'trade_management');
    }
    if (value.contains('trade-management')) {
      return ('مدیریت معاملات', 'صفحه‌ها و قابلیت‌های مدیریت معاملات.', 'trade_management');
    }
    if (value.contains('trading-calculator')) {
      return ('ماشین‌حساب معاملاتی', 'محاسبه حجم، مارجین، اهرم و ریسک معامله.', 'trade_management');
    }
    if (value.contains('backup')) {
      return ('پشتیبان‌گیری و بازیابی', 'تهیه و بازیابی نسخه پشتیبان اطلاعات برنامه.', 'database');
    }
    if (value.contains('gallery-picture')) {
      return ('گالری تصاویر معاملاتی', 'مدیریت تصاویر و مستندات تصویری معاملات.', 'trade_management');
    }
    if (value.contains('lbankchartfutures')) {
      return ('چارت LBank Futures', 'نمودار قراردادهای آتی، کندل‌ها و ابزارهای ترسیم.', 'lbankchartfutures');
    }
    if (value.contains('technical_chart')) {
      return ('چارت تحلیل تکنیکال', 'صفحه نمودار تحلیل تکنیکال.', 'technical_chart');
    }
    if (value.contains('multi-source-market-charts')) {
      return ('نمودارهای چندمنبعی بازار', 'نمایش نمودار بازار از صرافی‌ها و منابع مختلف.', 'market');
    }
    if (value.contains('market-source-diagnostics')) {
      return ('عیب‌یابی منابع قیمت', 'بررسی وضعیت و پاسخ‌گویی منابع داده بازار.', 'market');
    }
    if (value.contains('multi-source-market-data') ||
        value.contains('live-market-data') ||
        value.contains('lbank-price') ||
        value.contains('lbank-linear') ||
        value.contains('lbank-perpetual') ||
        value.contains('lbank-futures-market-cache') ||
        value.contains('lbank-signal-trade') ||
        value.contains('lbank-three-way') ||
        value.contains('timestamp-market-feed')) {
      return ('داده و قیمت بازار', 'سرویس‌ها، کش نمادها و مسیرهای دریافت قیمت بازار.', 'market');
    }
    if (value.contains('live-pnl')) {
      return ('محاسبه سود شناور معاملات', 'اتصال قیمت زنده به محاسبه سود و زیان شناور.', 'trade_management');
    }
    if (value.contains('live-account-risk')) {
      return ('گزارش ریسک و سرمایه زنده', 'گزارش ریسک و سرمایه بر پایه داده‌های بازار.', 'account_management');
    }
    if (value.contains('typography')) {
      return ('تنظیمات تایپوگرافی و فونت', 'تنظیم اندازه متن، اعداد، نمادها و فونت‌ها.', 'core');
    }
    if (value == 'setting' || value.contains('decimal-settings')) {
      return ('تنظیمات نمایش اعداد', 'تنظیم قالب اعداد و دقت اعشار.', 'core');
    }
    if (value.contains('modern-signal-trade-ui')) {
      return ('رابط کاربری Signal Trade', 'پوسته و چیدمان بصری داشبورد.', 'account_management');
    }
    if (value.contains('shared-market-symbols')) {
      return ('اشتراک نمادهای بازار', 'هماهنگ‌سازی نمادهای بازار با چارت LBank.', 'market');
    }
    if (value.contains('integration/')) {
      return ('یکپارچه‌سازی ماژول‌ها', 'شاخه تجمیعی برای اتصال چند قابلیت به نسخه اصلی.', 'features');
    }
    return (_humanizeBranch(branch), 'قابلیت استخراج‌شده از نام شاخه GitHub؛ جزئیات فایل‌ها با مقایسه شاخه مشخص می‌شود.', 'features');
  }

  String _humanizeBranch(String branch) {
    final name = branch.split('/').last;
    return name
        .replaceAll('-', ' ')
        .replaceAll('_', ' ')
        .split(' ')
        .where((word) => word.isNotEmpty)
        .map((word) => word[0].toUpperCase() + word.substring(1))
        .join(' ');
  }
}

class GitHubProjectException implements Exception {
  final String message;
  const GitHubProjectException(this.message);

  @override
  String toString() => message;
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}
