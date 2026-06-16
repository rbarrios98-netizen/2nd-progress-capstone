import 'package:cloud_firestore/cloud_firestore.dart';

class TitleModel {
  final String id;
  final String titleName;
  final String studentId;
  final String status;
  final DateTime? submissionDate;

  TitleModel({
    required this.id,
    required this.titleName,
    required this.studentId,
    required this.status,
    this.submissionDate,
  });

  factory TitleModel.fromJson(Map<String, dynamic> json) {
    final submission = json['submissionDate'];
    DateTime? dt;
    if (submission is Timestamp) {
      dt = submission.toDate();
    } else if (submission is DateTime) {
      dt = submission;
    }

    return TitleModel(
      id: json['id']?.toString() ?? '',
      titleName: json['titleName'] ?? '',
      studentId: json['studentId'] ?? '',
      status: json['status'] ?? '',
      submissionDate: dt,
    );
  }

  Map<String, dynamic> toJson() => {
    'titleName': titleName,
    'studentId': studentId,
    'status': status,
    'submissionDate': submissionDate != null
        ? Timestamp.fromDate(submissionDate!)
        : FieldValue.serverTimestamp(),
  };
}
