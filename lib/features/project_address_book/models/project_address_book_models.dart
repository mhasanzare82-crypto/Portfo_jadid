class GitHubBranchRecord {
  final String name;
  final String sha;
  final bool protected;
  final String featureTitle;
  final String featureDescription;
  final String sectionId;

  const GitHubBranchRecord({
    required this.name,
    required this.sha,
    required this.protected,
    required this.featureTitle,
    required this.featureDescription,
    required this.sectionId,
  });
}

class GitHubPullRequestRecord {
  final String headBranch;
  final String baseBranch;
  final String title;
  final String state;
  final String url;
  final DateTime? mergedAt;
  final DateTime? updatedAt;

  const GitHubPullRequestRecord({
    required this.headBranch,
    required this.baseBranch,
    required this.title,
    required this.state,
    required this.url,
    required this.mergedAt,
    required this.updatedAt,
  });
}

class ProjectSectionRecord {
  final String id;
  final String title;
  final List<String> files;
  final List<GitHubBranchRecord> branches;

  const ProjectSectionRecord({
    required this.id,
    required this.title,
    required this.files,
    required this.branches,
  });
}

class ProjectAddressBookSnapshot {
  final List<GitHubBranchRecord> branches;
  final List<GitHubPullRequestRecord> pullRequests;
  final List<ProjectSectionRecord> sections;
  final Set<String> mainFiles;
  final DateTime fetchedAt;

  const ProjectAddressBookSnapshot({
    required this.branches,
    required this.pullRequests,
    required this.sections,
    required this.mainFiles,
    required this.fetchedAt,
  });
}

class ChangedProjectFile {
  final String path;
  final String status;
  final int additions;
  final int deletions;

  const ChangedProjectFile({
    required this.path,
    required this.status,
    required this.additions,
    required this.deletions,
  });
}

class BranchComparisonRecord {
  final String status;
  final int aheadBy;
  final int behindBy;
  final List<ChangedProjectFile> files;

  const BranchComparisonRecord({
    required this.status,
    required this.aheadBy,
    required this.behindBy,
    required this.files,
  });
}

class ProjectFeatureRecord {
  final String title;
  final String description;
  final String sectionId;
  final List<GitHubBranchRecord> branches;

  const ProjectFeatureRecord({
    required this.title,
    required this.description,
    required this.sectionId,
    required this.branches,
  });
}
