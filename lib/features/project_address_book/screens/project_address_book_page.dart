import 'package:flutter/material.dart';

import '../models/project_address_book_models.dart';
import '../repositories/project_address_book_repository.dart';

class ProjectAddressBookPage extends StatefulWidget {
  const ProjectAddressBookPage({super.key});
  @override
  State<ProjectAddressBookPage> createState() => _ProjectAddressBookPageState();
}

class _ProjectAddressBookPageState extends State<ProjectAddressBookPage> {
  final ProjectAddressBookRepository _repository = ProjectAddressBookRepository();
  final TextEditingController _searchController = TextEditingController();
  ProjectAddressBookSnapshot? _snapshot;
  List<ProjectFeatureRecord> _features = const [];
  bool _loading = true;
  String? _error;
  String _query = '';
  int _mode = 0;
  final Map<String, BranchComparisonRecord> _comparisons = {};
  final Set<String> _comparisonLoading = {};
  final Map<String, String> _comparisonErrors = {};

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() { _searchController.dispose(); super.dispose(); }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() { _loading = true; _error = null; });
    try {
      final snapshot = await _repository.getSnapshot(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _features = _repository.getFeatures(snapshot);
        _loading = false;
        _comparisons.clear();
        _comparisonErrors.clear();
        _comparisonLoading.clear();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _loading = false; _error = error.toString(); });
    }
  }

  Future<void> _loadComparison(GitHubBranchRecord branch) async {
    if (_comparisons.containsKey(branch.name) ||
        _comparisonLoading.contains(branch.name) || branch.name == 'main') return;
    setState(() {
      _comparisonLoading.add(branch.name);
      _comparisonErrors.remove(branch.name);
    });
    try {
      final comparison = await _repository.compareBranch(branch.name);
      if (!mounted) return;
      setState(() {
        _comparisons[branch.name] = comparison;
        _comparisonLoading.remove(branch.name);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _comparisonLoading.remove(branch.name);
        _comparisonErrors[branch.name] = error.toString();
      });
    }
  }

  String _sectionTitle(String id) {
    for (final section in _snapshot?.sections ?? const <ProjectSectionRecord>[]) {
      if (section.id == id) return section.title;
    }
    return id == 'features' ? 'سایر قابلیت‌ها' : id;
  }

  GitHubPullRequestRecord? _pullRequestFor(String branchName) {
    for (final request in _snapshot?.pullRequests ?? const <GitHubPullRequestRecord>[]) {
      if (request.headBranch == branchName && request.baseBranch == 'main') return request;
    }
    return null;
  }

  String _branchStatus(GitHubBranchRecord branch) {
    if (branch.name == 'main') return 'شاخه اصلی برنامه';
    final comparison = _comparisons[branch.name];
    final request = _pullRequestFor(branch.name);
    if (comparison != null) {
      if (comparison.aheadBy == 0) {
        if (request?.mergedAt != null) return 'تغییرات ادغام‌شده در main';
        return 'همگام با main؛ تغییر منحصربه‌فرد ندارد';
      }
      if (request?.mergedAt != null) return 'PR ادغام‌شده؛ شاخه دارای تغییرات جدید است';
      if (request?.state == 'open') return 'دارای Pull Request باز و تغییرات مستقل';
      return 'دارای تغییرات مستقل نسبت به main';
    }
    if (request?.mergedAt != null) return 'دارای Pull Request ادغام‌شده؛ مقایسه لازم است';
    if (request?.state == 'open') return 'دارای Pull Request باز';
    if (request != null && request.state == 'closed') return 'Pull Request بسته‌شده؛ ادغام‌نشدن باید بررسی شود';
    return 'وضعیت تغییرات هنوز با main مقایسه نشده';
  }

  List<GitHubBranchRecord> get _filteredBranches {
    final snapshot = _snapshot;
    if (snapshot == null) return const [];
    if (_query.isEmpty) return snapshot.branches;
    final query = _query.toLowerCase();
    return snapshot.branches.where((branch) {
      final request = _pullRequestFor(branch.name);
      final values = [
        branch.name, branch.featureTitle, branch.featureDescription,
        _sectionTitle(branch.sectionId), request?.title ?? '',
      ];
      return values.any((value) => value.toLowerCase().contains(query));
    }).toList(growable: false);
  }

  List<ProjectFeatureRecord> get _filteredFeatures {
    if (_query.isEmpty) return _features;
    final query = _query.toLowerCase();
    return _features.where((feature) =>
      feature.title.toLowerCase().contains(query) ||
      feature.description.toLowerCase().contains(query) ||
      _sectionTitle(feature.sectionId).toLowerCase().contains(query) ||
      feature.branches.any((branch) => branch.name.toLowerCase().contains(query))
    ).toList(growable: false);
  }

  List<ProjectSectionRecord> get _filteredSections {
    final snapshot = _snapshot;
    if (snapshot == null) return const [];
    if (_query.isEmpty) return snapshot.sections;
    final query = _query.toLowerCase();
    return snapshot.sections.where((section) =>
      section.title.toLowerCase().contains(query) ||
      section.id.toLowerCase().contains(query) ||
      section.files.any((file) => file.toLowerCase().contains(query)) ||
      section.branches.any((branch) =>
        branch.name.toLowerCase().contains(query) ||
        branch.featureTitle.toLowerCase().contains(query))
    ).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    return Scaffold(
      appBar: AppBar(
        title: const Text('آدرس‌ها'),
        actions: [
          IconButton(
            tooltip: 'دریافت دوباره اطلاعات از GitHub',
            onPressed: _loading ? null : () => _load(forceRefresh: true),
            icon: const Icon(Icons.sync_rounded),
          ),
        ],
      ),
      body: _loading && snapshot == null
        ? const Center(child: CircularProgressIndicator())
        : _error != null && snapshot == null ? _errorView() : _content(snapshot!),
    );
  }

  Widget _errorView() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.cloud_off_outlined, size: 42),
        const SizedBox(height: 12),
        const Text('دریافت اطلاعات GitHub ناموفق بود.', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(_error ?? 'خطای نامشخص', textAlign: TextAlign.center),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _load(forceRefresh: true),
          icon: const Icon(Icons.refresh),
          label: const Text('تلاش دوباره'),
        ),
      ]),
    ),
  );

  Widget _content(ProjectAddressBookSnapshot snapshot) {
    final branches = _filteredBranches;
    final features = _filteredFeatures;
    final sections = _filteredSections;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _query = value.trim()),
          decoration: InputDecoration(
            hintText: 'جست‌وجوی شاخه، قابلیت، صفحه یا مسیر فایل',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _query.isEmpty ? null : IconButton(
              tooltip: 'پاک کردن جست‌وجو',
              onPressed: () {
                _searchController.clear();
                setState(() => _query = '');
              },
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment<int>(value: 0, icon: Icon(Icons.account_tree_outlined), label: Text('شاخه‌ها')),
              ButtonSegment<int>(value: 1, icon: Icon(Icons.extension_outlined), label: Text('قابلیت‌ها')),
              ButtonSegment<int>(value: 2, icon: Icon(Icons.dashboard_outlined), label: Text('بخش برنامه')),
            ],
            selected: {_mode},
            onSelectionChanged: (value) => setState(() => _mode = value.first),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(children: [
          _stat('${snapshot.branches.length}', 'شاخه'),
          const SizedBox(width: 18),
          _stat('${_features.length}', 'قابلیت'),
          const SizedBox(width: 18),
          _stat('${snapshot.sections.length}', 'بخش'),
          const Spacer(),
          if (_loading)
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          else
            const Icon(Icons.cloud_done_outlined, size: 17),
          const SizedBox(width: 5),
          const Text('اتصال GitHub', style: TextStyle(fontSize: 11)),
        ]),
      ),
      if (_error != null)
        MaterialBanner(
          content: Text('به‌روزرسانی کامل نشد: ' + _error!),
          leading: const Icon(Icons.warning_amber_rounded),
          actions: [
            TextButton(onPressed: () => _load(forceRefresh: true), child: const Text('تلاش مجدد')),
          ],
        ),
      Expanded(
        child: _mode == 0 ? _branchList(branches) : _mode == 1 ? _featureList(features) : _sectionList(sections),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
        child: Text(
          'آخرین دریافت: ${_formatDate(snapshot.fetchedAt)}  •  وضعیت شاخه با باز کردن هر شاخه و مقایسه با main بررسی می‌شود.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ]);
  }

  Widget _stat(String value, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(width: 4),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );

  Widget _branchList(List<GitHubBranchRecord> branches) {
    if (branches.isEmpty) return _emptyView();
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
      itemCount: branches.length,
      itemBuilder: (context, index) => _branchCard(branches[index]),
    );
  }

  Widget _branchCard(GitHubBranchRecord branch) {
    final comparison = _comparisons[branch.name];
    final request = _pullRequestFor(branch.name);
    final loading = _comparisonLoading.contains(branch.name);
    final error = _comparisonErrors[branch.name];
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: ExpansionTile(
        onExpansionChanged: (expanded) { if (expanded) _loadComparison(branch); },
        leading: Icon(branch.name == 'main' ? Icons.home_outlined : Icons.account_tree_outlined),
        title: Text(
          branch.name,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.right,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            branch.featureTitle + '  •  ' + _branchStatus(branch),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _detailLine('حوزه برنامه', _sectionTitle(branch.sectionId)),
          _detailLine('Commit شاخه', branch.sha),
          _detailLine('محافظت شاخه', branch.protected ? 'فعال' : 'غیرفعال'),
          if (request != null) ...[
            _detailLine('Pull Request', request.title),
            _detailLine('وضعیت PR', request.mergedAt != null ? 'ادغام‌شده' : request.state == 'open' ? 'باز' : 'بسته‌شده'),
            _detailLine('نشانی PR', request.url),
          ],
          const Divider(height: 20),
          const Text('مقایسه تغییرات با main', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (loading)
            const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
          else if (error != null)
            Text('مقایسه انجام نشد: ' + error)
          else if (comparison == null)
            const Text('برای دریافت فهرست فایل‌های تغییرکرده، شاخه را باز نگه دارید.')
          else ...[
            Text('وضعیت Git: ${comparison.status}  •  جلوتر: ${comparison.aheadBy}  •  عقب‌تر: ${comparison.behindBy}'),
            const SizedBox(height: 8),
            Text('فایل‌های تغییرکرده: ${comparison.files.length}'),
            if (comparison.files.isEmpty)
              const Padding(padding: EdgeInsets.only(top: 5), child: Text('فایل تغییریافته‌ای در مقایسه با main گزارش نشد.'))
            else
              ...comparison.files.map((file) => _changedFileTile(file)),
          ],
        ],
      ),
    );
  }

  Widget _changedFileTile(ChangedProjectFile file) {
    final existsInMain = _snapshot?.mainFiles.contains(file.path) ?? false;
    final statusText = file.status == 'added' ? 'افزوده‌شده در شاخه' : file.status == 'removed' ? 'حذف‌شده در شاخه' : 'ویرایش‌شده';
    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SelectableText(file.path, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
        Text(
          '$statusText  •  +${file.additions}  /  -${file.deletions}  •  ${existsInMain ? 'مسیر در main وجود دارد' : 'مسیر در main وجود ندارد'}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ]),
    );
  }

  Widget _featureList(List<ProjectFeatureRecord> features) {
    if (features.isEmpty) return _emptyView();
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
      itemCount: features.length,
      itemBuilder: (context, index) {
        final feature = features[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 9),
          child: ExpansionTile(
            leading: const Icon(Icons.extension_outlined),
            title: Text(feature.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${feature.branches.length} شاخه مرتبط  •  ${_sectionTitle(feature.sectionId)}'),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(feature.description),
              const SizedBox(height: 10),
              const Text('شاخه‌های توسعه', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 5),
              ...feature.branches.map((branch) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  const Icon(Icons.account_tree_outlined, size: 16),
                  const SizedBox(width: 7),
                  Expanded(child: Text(branch.name, textDirection: TextDirection.ltr, textAlign: TextAlign.right, style: const TextStyle(fontSize: 11))),
                  const SizedBox(width: 6),
                  Flexible(child: Text(_branchStatus(branch), textAlign: TextAlign.left, style: Theme.of(context).textTheme.bodySmall)),
                ]),
              )),
              const Divider(height: 18),
              Text('محل مرتبط در برنامه: ${_sectionTitle(feature.sectionId)}'),
              const SizedBox(height: 5),
              Text(
                'برای تأیید حضور دقیق قابلیت در نسخه اصلی، جزئیات شاخه را باز کنید تا فایل‌های آن با main مقایسه شود.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sectionList(List<ProjectSectionRecord> sections) {
    if (sections.isEmpty) return _emptyView();
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
      itemCount: sections.length,
      itemBuilder: (context, index) {
        final section = sections[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 9),
          child: ExpansionTile(
            leading: const Icon(Icons.folder_open_outlined),
            title: Text(section.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${section.files.length} فایل در main  •  ${section.branches.length} شاخه مرتبط'),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (section.branches.isNotEmpty) ...[
                const Text('شاخه‌های مرتبط', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 5),
                ...section.branches.map((branch) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(branch.name + '  •  ' + branch.featureTitle, textDirection: TextDirection.ltr, textAlign: TextAlign.right, style: const TextStyle(fontSize: 11)),
                )),
                const Divider(height: 18),
              ],
              const Text('فایل‌های موجود در main', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 5),
              ...section.files.take(100).map((file) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: SelectableText(file, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 11)),
              )),
              if (section.files.length > 100) Text('نمایش ۱۰۰ فایل از ${section.files.length} فایل'),
            ],
          ),
        );
      },
    );
  }

  Widget _detailLine(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 112, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
      Expanded(child: SelectableText(
        value,
        textDirection: value.startsWith('http') || (value.length > 25 && value.contains('/')) ? TextDirection.ltr : null,
        textAlign: TextAlign.right,
      )),
    ]),
  );

  Widget _emptyView() => const Center(child: Text('نتیجه‌ای مطابق جست‌وجو پیدا نشد.'));

  String _formatDate(DateTime value) {
    final local = value.toLocal();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${local.year}/${two(local.month)}/${two(local.day)} ${two(local.hour)}:${two(local.minute)}';
  }
}
