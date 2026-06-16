class Project {
  final String id;
  final String title;
  final String approvedTitle;
  final String domain;
  final String student;
  final String adviser;
  final String status;

  Project({
    required this.id,
    required this.title,
    this.approvedTitle = '',
    required this.domain,
    required this.student,
    required this.adviser,
    required this.status,
  });

  factory Project.fromJson(Map<String, dynamic> json) {
    return Project(
      id: json['id']?.toString() ?? '',
      title: json['title'] ?? '',
      approvedTitle: json['approvedTitle'] ?? json['approved_title'] ?? '',
      domain: json['domain'] ?? '',
      student: json['student'] ?? '',
      adviser: json['adviser'] ?? '',
      status: json['status'] ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'approvedTitle': approvedTitle,
    'domain': domain,
    'student': student,
    'adviser': adviser,
    'status': status,
  };
}
