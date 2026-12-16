import '../models/project_address_book_models.dart';
import '../services/github_project_service.dart';

class ProjectAddressBookRepository {
  ProjectAddressBookRepository({
    GitHubProjectService? service,
  }) : _service = service ?? GitHubProjectService.instance;

  final GitHubProjectService _service;

  Future<ProjectAddressBookSnapshot> getSnapshot({
    bool forceRefresh = false,
  }) =>
      _service.loadSnapshot(forceRefresh: forceRefresh);

  Future<BranchComparisonRecord> compareBranch(String branchName) =>
      _service.compareWithMain(branchName);

  List<ProjectFeatureRecord> getFeatures(ProjectAddressBookSnapshot snapshot) =>
      _service.buildFeatures(snapshot);
}
