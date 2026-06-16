import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/project.dart';
import '../models/title.dart';

class ApiService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<List<Project>> fetchProjects({
    String? studentId,
    String? adviserId,
  }) async {
    try {
      Query query = _firestore.collection('projects');
      if (studentId != null && studentId.isNotEmpty) {
        query = query.where('studentId', isEqualTo: studentId);
      }
      if (adviserId != null && adviserId.isNotEmpty) {
        query = query.where('adviserId', isEqualTo: adviserId);
      }
      final snapshot = await query.get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data() as Map);
        data['id'] = doc.id;
        return Project.fromJson(data);
      }).toList();
    } catch (e) {
      throw Exception('Failed to load projects: $e');
    }
  }

  /// Stream projects for real-time updates.
  Stream<List<Project>> streamProjects({String? studentId, String? adviserId}) {
    Query query = _firestore.collection('projects');
    if (studentId != null && studentId.isNotEmpty) {
      query = query.where('studentId', isEqualTo: studentId);
    }
    if (adviserId != null && adviserId.isNotEmpty) {
      query = query.where('adviserId', isEqualTo: adviserId);
    }
    return query.snapshots().map((snap) {
      return snap.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data() as Map);
        data['id'] = doc.id;
        return Project.fromJson(data);
      }).toList();
    });
  }

  Future<Project> createProject(Map<String, dynamic> body) async {
    try {
      final docRef = await _firestore.collection('projects').add(body);
      final doc = await docRef.get();
      final data = Map<String, dynamic>.from(doc.data() as Map);
      data['id'] = doc.id;
      return Project.fromJson(data);
    } catch (e) {
      throw Exception('Failed to create project: $e');
    }
  }

  Future<TitleModel> createTitle({
    required String titleName,
    required String studentId,
    String status = 'pending',
  }) async {
    try {
      final body = {
        'titleName': titleName,
        'studentId': studentId,
        'status': status,
        'submissionDate': FieldValue.serverTimestamp(),
      };
      final docRef = await _firestore.collection('titles').add(body);
      final doc = await docRef.get();
      final data = Map<String, dynamic>.from(doc.data() as Map);
      data['id'] = doc.id;
      return TitleModel.fromJson(data);
    } catch (e) {
      throw Exception('Failed to create title: $e');
    }
  }

  // --- Title proposal APIs -------------------------------------------------
  Future<Map<String, dynamic>> createTitleProposal({
    required String studentId,
    required String title1,
    required String title2,
    required String title3,
    String status = 'pending',
  }) async {
    try {
      final body = {
        'studentId': studentId,
        'title1': title1,
        'title2': title2,
        'title3': title3,
        'status': status.toString().toLowerCase(),
        'submittedAt': FieldValue.serverTimestamp(),
      };
      final docRef = await _firestore.collection('title_proposals').add(body);
      final doc = await docRef.get();
      final data = Map<String, dynamic>.from(doc.data() as Map);
      data['id'] = doc.id;
      return data;
    } catch (e) {
      throw Exception('Failed to create title proposal: $e');
    }
  }

  Future<List<Map<String, dynamic>>> fetchTitleProposals({
    String? studentId,
  }) async {
    try {
      Query query = _firestore.collection('title_proposals');
      if (studentId != null && studentId.isNotEmpty) {
        query = query.where('studentId', isEqualTo: studentId);
      }
      final snapshot = await query
          .orderBy('submittedAt', descending: true)
          .get();
      return snapshot.docs.map((d) {
        final data = Map<String, dynamic>.from(d.data() as Map);
        data['id'] = d.id;
        return data;
      }).toList();
    } catch (e) {
      final err = e.toString();
      // Firestore composite index error fallback: try a weaker query and filter client-side
      if (err.contains('requires an index') ||
          err.contains('create_composite') ||
          err.contains('failed-precondition')) {
        try {
          Query fallback = _firestore.collection('title_proposals');
          final snap = await fallback
              .orderBy('submittedAt', descending: true)
              .get();
          var results = snap.docs.map((d) {
            final data = Map<String, dynamic>.from(d.data() as Map);
            data['id'] = d.id;
            return data;
          }).toList();
          if (studentId != null && studentId.isNotEmpty) {
            results = results
                .where((m) => (m['studentId']?.toString() ?? '') == studentId)
                .toList();
          }
          return results;
        } catch (e2) {
          final urlMatch = RegExp(
            r'https?://\S+create_composite\S*',
          ).firstMatch(err);
          final url = urlMatch?.group(0);
          if (url != null) {
            throw Exception('Failed to load proposals: $e. Create index: $url');
          }
          throw Exception('Failed to load proposals: $e');
        }
      }
      throw Exception('Failed to load proposals: $e');
    }
  }

  /// Stream title proposals for real-time updates.
  Stream<List<Map<String, dynamic>>> streamTitleProposals({String? studentId}) {
    Query query = _firestore.collection('title_proposals');
    if (studentId != null && studentId.isNotEmpty) {
      query = query.where('studentId', isEqualTo: studentId);
    }
    // Order by submittedAt if present; snapshots will return in server order.
    return query.snapshots().map((snap) {
      final list = snap.docs.map((d) {
        final data = Map<String, dynamic>.from(d.data() as Map);
        data['id'] = d.id;
        return data;
      }).toList();
      // sort by submittedAt descending if available
      list.sort((a, b) {
        try {
          final da = a['submittedAt'];
          final db = b['submittedAt'];
          DateTime ta = DateTime.fromMillisecondsSinceEpoch(0);
          DateTime tb = DateTime.fromMillisecondsSinceEpoch(0);
          if (da is Timestamp) ta = da.toDate();
          if (db is Timestamp) tb = db.toDate();
          return tb.compareTo(ta);
        } catch (_) {
          return 0;
        }
      });
      return list;
    });
  }

  Future<void> updateTitleProposalStatus(
    String id,
    String status, {
    String? approvedTitle,
    String? remarks,
  }) async {
    try {
      // store normalized lowercase status values (e.g., 'approved', 'rejected')
      final normalized = status.toString().toLowerCase();
      final Map<String, dynamic> body = {'status': normalized};
      if (approvedTitle != null) body['approvedTitle'] = approvedTitle;
      if (remarks != null) body['remarks'] = remarks;
      // record server timestamp when a proposal is approved
      if (normalized == 'approved') {
        body['approvedAt'] = FieldValue.serverTimestamp();
      }
      await _firestore.collection('title_proposals').doc(id).update(body);
      // If approved, create a project record automatically (if not already existing)
      if (status.toString().toLowerCase() == 'approved') {
        final doc = await _firestore
            .collection('title_proposals')
            .doc(id)
            .get();
        if (doc.exists) {
          final data = doc.data() as Map<String, dynamic>;
          final studentId = data['studentId']?.toString() ?? '';
          final aTitle =
              approvedTitle ?? data['approvedTitle'] ?? data['title1'] ?? '';
          if (studentId.isNotEmpty && aTitle.isNotEmpty) {
            // determine domain
            final domain = await classifyProject({'approvedTitle': aTitle});
            // avoid duplicate project with same title and student
            final existing = await _firestore
                .collection('projects')
                .where('title', isEqualTo: aTitle)
                .where('studentId', isEqualTo: studentId)
                .limit(1)
                .get();
            if (existing.docs.isEmpty) {
              // try to resolve student display name
              String studentDisplay = studentId;
              try {
                final udoc = await _firestore
                    .collection('users')
                    .doc(studentId)
                    .get();
                if (udoc.exists) {
                  final udata = udoc.data();
                  studentDisplay =
                      (udata?['fullName'] ??
                              udata?['username'] ??
                              udata?['email'] ??
                              studentId)
                          .toString();
                }
              } catch (_) {}

              final projectBody = {
                'studentId': studentId,
                'student': studentDisplay,
                'title': aTitle,
                'adviserId': '',
                'adviser': '',
                'domain': domain,
                'similarityScore': 0.0,
                'status': 'In Progress',
                'createdAt': FieldValue.serverTimestamp(),
              };
              await _firestore.collection('projects').add(projectBody);
            }
          }
        }
      }
    } catch (e) {
      throw Exception('Failed to update proposal status: $e');
    }
  }

  Future<List<TitleModel>> fetchTitlesByStudent(String? studentId) async {
    try {
      Query query = _firestore.collection('titles');
      if (studentId != null && studentId.isNotEmpty) {
        query = query.where('studentId', isEqualTo: studentId);
      }
      query = query.orderBy('submissionDate', descending: true);
      final snapshot = await query.get();
      return snapshot.docs.map((doc) {
        final map = <String, dynamic>{
          'id': doc.id,
          'titleName': doc.get('titleName'),
          'studentId': doc.get('studentId'),
          'status': doc.get('status'),
          'submissionDate': doc.get('submissionDate'),
        };
        return TitleModel.fromJson(map);
      }).toList();
    } catch (e) {
      throw Exception('Failed to load titles: $e');
    }
  }

  /// Checks whether the student is allowed to submit new titles.
  /// If the student's most recent three submissions are all 'rejected',
  /// this throws an Exception with a user-facing message to stop resubmission.
  Future<void> checkSubmissionAllowed(String studentId) async {
    // Allow students to resubmit regardless of previous rejections.
    // This method intentionally does nothing so students can submit again.
    return;
  }

  Future<List<TitleModel>> fetchAllTitles() async {
    try {
      final snapshot = await _firestore
          .collection('titles')
          .orderBy('submissionDate', descending: true)
          .get();
      return snapshot.docs.map((doc) {
        final map = <String, dynamic>{
          'id': doc.id,
          'titleName': doc.get('titleName'),
          'studentId': doc.get('studentId'),
          'status': doc.get('status'),
          'submissionDate': doc.get('submissionDate'),
        };
        return TitleModel.fromJson(map);
      }).toList();
    } catch (e) {
      throw Exception('Failed to load all titles: $e');
    }
  }

  Future<void> updateTitleStatus(String id, String status) async {
    try {
      await _firestore.collection('titles').doc(id).update({'status': status});

      // If this title was approved and it's the only approved title for the student,
      // create a project entry automatically.
      if (status.toString().toLowerCase() == 'approved') {
        final titleDoc = await _firestore.collection('titles').doc(id).get();
        if (!titleDoc.exists) return;
        final tdata = titleDoc.data() as Map<String, dynamic>;
        final studentId = tdata['studentId']?.toString() ?? '';
        final titleName = tdata['titleName']?.toString() ?? '';

        if (studentId.isNotEmpty && titleName.isNotEmpty) {
          final approvedSnapshot = await _firestore
              .collection('titles')
              .where('studentId', isEqualTo: studentId)
              .where('status', isEqualTo: 'approved')
              .get();

          if (approvedSnapshot.docs.length == 1) {
            // ensure we don't duplicate an existing project for the same title+student
            final existingProj = await _firestore
                .collection('projects')
                .where('title', isEqualTo: titleName)
                .where('student', isEqualTo: studentId)
                .limit(1)
                .get();

            if (existingProj.docs.isEmpty) {
              final projectBody = {
                'title': titleName,
                'domain': tdata['domain'] ?? '',
                'student': studentId,
                'adviser': tdata['adviser'] ?? '',
                'status': 'active',
              };
              await createProject(projectBody);
            }
          }
        }
      }
    } catch (e) {
      throw Exception('Failed to update title status: $e');
    }
  }

  Future<void> updateUserStatus(String uid, String status) async {
    try {
      // Normalize status to the accountStatus field used by the app
      await _firestore.collection('users').doc(uid).update({
        'accountStatus': status,
      });
    } catch (e) {
      throw Exception('Failed to update user status: $e');
    }
  }

  /// Delete a user document from Firestore. Note: this does not remove the
  /// user's Firebase Authentication account (requires admin privileges).
  Future<void> deleteUser(String uid) async {
    try {
      await _firestore.collection('users').doc(uid).delete();
    } catch (e) {
      throw Exception('Failed to delete user: $e');
    }
  }

  Future<String> classifyProject(Map<String, dynamic> body) async {
    try {
      // Lightweight keyword-based classifier for demonstration.
      final text =
          ((body['approvedTitle'] ?? body['title'] ?? body['titleName'])
              as String?) ??
          '';
      final lower = text.toLowerCase();
      if (lower.contains('machine') ||
          lower.contains('learning') ||
          lower.contains('ai') ||
          lower.contains('neural')) {
        return 'Artificial Intelligence';
      }
      if (lower.contains('mobile') ||
          lower.contains('android') ||
          lower.contains('ios') ||
          lower.contains('flutter')) {
        return 'Mobile App';
      }
      if (lower.contains('web') ||
          lower.contains('website') ||
          lower.contains('frontend') ||
          lower.contains('react') ||
          lower.contains('angular')) {
        return 'Web Development';
      }
      if (lower.contains('database') ||
          lower.contains('sql') ||
          lower.contains('nosql') ||
          lower.contains('firestore')) {
        return 'Database';
      }
      if (lower.contains('iot') ||
          lower.contains('sensor') ||
          lower.contains('embedded')) {
        return 'IoT';
      }
      if (lower.contains('security') ||
          lower.contains('encryption') ||
          lower.contains('auth')) {
        return 'Security';
      }
      return body['domain'] as String? ?? 'Other';
    } catch (e) {
      throw Exception('Failed to classify: $e');
    }
  }

  Future<List<Map<String, dynamic>>> fetchUsers() async {
    try {
      final snapshot = await _firestore.collection('users').get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data() as Map);
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      throw Exception('Failed to load users: $e');
    }
  }

  /// Stream users for real-time updates.
  Stream<List<Map<String, dynamic>>> streamUsers() {
    final col = _firestore.collection('users');
    return col.snapshots().map((snap) {
      return snap.docs.map((d) {
        final data = Map<String, dynamic>.from(d.data() as Map);
        data['id'] = d.id;
        return data;
      }).toList();
    });
  }

  /// Return users with role 'adviser' and approved accounts.
  Future<List<Map<String, dynamic>>> fetchAdvisers() async {
    try {
      Query query = _firestore
          .collection('users')
          .where('role', isEqualTo: 'adviser');
      // Prefer approved accounts
      query = query.where('accountStatus', isEqualTo: 'Approved');
      final snapshot = await query.get();
      return snapshot.docs.map((d) {
        final data = Map<String, dynamic>.from(d.data() as Map);
        data['id'] = d.id;
        return data;
      }).toList();
    } catch (e) {
      throw Exception('Failed to load advisers: $e');
    }
  }

  /// Assign an adviser to a project by updating the project doc with adviserId and adviser display name.
  Future<void> assignAdviserToProject(
    String projectId,
    String adviserId,
  ) async {
    try {
      String adviserDisplay = '';
      if (adviserId.isNotEmpty) {
        final udoc = await _firestore.collection('users').doc(adviserId).get();
        if (udoc.exists) {
          final data = udoc.data();
          adviserDisplay =
              (data?['fullName'] ?? data?['username'] ?? data?['email'] ?? '')
                  .toString();
        }
      }
      await _firestore.collection('projects').doc(projectId).update({
        'adviserId': adviserId,
        'adviser': adviserDisplay,
        'status': 'Assigned',
      });
    } catch (e) {
      throw Exception('Failed to assign adviser: $e');
    }
  }

  Future<Map<String, dynamic>?> fetchProjectById(String projectId) async {
    try {
      final doc = await _firestore.collection('projects').doc(projectId).get();
      if (!doc.exists) return null;
      final data = Map<String, dynamic>.from(doc.data() as Map);
      data['id'] = doc.id;
      return data;
    } catch (e) {
      throw Exception('Failed to fetch project: $e');
    }
  }

  Future<Map<String, dynamic>> createSchedule(Map<String, dynamic> body) async {
    try {
      final docRef = await _firestore.collection('schedules').add(body);
      final doc = await docRef.get();
      final data = Map<String, dynamic>.from(doc.data() as Map);
      data['id'] = doc.id;
      return data;
    } catch (e) {
      throw Exception('Failed to create schedule: $e');
    }
  }

  Future<List<Map<String, dynamic>>> fetchSchedules({
    String? student,
    String? proposalId,
    String? projectId,
  }) async {
    try {
      Query query = _firestore.collection('schedules');

      if (student != null && student.isNotEmpty) {
        query = query.where('student', isEqualTo: student);
      }
      if (proposalId != null && proposalId.isNotEmpty) {
        query = query.where('proposalId', isEqualTo: proposalId);
      }
      if (projectId != null && projectId.isNotEmpty) {
        query = query.where('projectId', isEqualTo: projectId);
      }

      final snapshot = await query.get();
      return snapshot.docs.map((doc) {
        final out = <String, dynamic>{'id': doc.id};
        final raw = doc.data();
        if (raw is Map) {
          raw.forEach((k, v) {
            out[k.toString()] = v;
          });
        }
        return out;
      }).toList();
    } catch (e) {
      throw Exception('Failed to load schedules: $e');
    }
  }

  /// Stream schedules for real-time updates.
  Stream<List<Map<String, dynamic>>> streamSchedules({
    String? student,
    String? proposalId,
    String? projectId,
  }) {
    Query query = _firestore.collection('schedules');
    if (student != null && student.isNotEmpty) {
      query = query.where('student', isEqualTo: student);
    }
    if (proposalId != null && proposalId.isNotEmpty) {
      query = query.where('proposalId', isEqualTo: proposalId);
    }
    if (projectId != null && projectId.isNotEmpty) {
      query = query.where('projectId', isEqualTo: projectId);
    }
    return query.snapshots().map((snap) {
      return snap.docs.map((doc) {
        final out = <String, dynamic>{'id': doc.id};
        final raw = doc.data();
        if (raw is Map) raw.forEach((k, v) => out[k.toString()] = v);
        return out;
      }).toList();
    });
  }

  Future<void> updateScheduleOutcome(
    String scheduleId,
    String outcome, {
    String? remarks,
  }) async {
    try {
      final body = <String, dynamic>{
        'outcome': outcome.toString().toLowerCase(),
      };
      if (remarks != null) body['remarks'] = remarks;
      if (outcome.toString().toLowerCase() == 'conducted') {
        body['conductedAt'] = FieldValue.serverTimestamp();
      }
      await _firestore.collection('schedules').doc(scheduleId).update(body);
    } catch (e) {
      throw Exception('Failed to update schedule outcome: $e');
    }
  }

  Future<void> updateProjectStatus(String projectId, String status) async {
    try {
      await _firestore.collection('projects').doc(projectId).update({
        'status': status,
      });
    } catch (e) {
      throw Exception('Failed to update project status: $e');
    }
  }

  /// Delete a project document by id.
  Future<void> deleteProject(String projectId) async {
    try {
      await _firestore.collection('projects').doc(projectId).delete();
    } catch (e) {
      throw Exception('Failed to delete project: $e');
    }
  }

  // Project file metadata
  Future<Map<String, dynamic>> addProjectFileMetadata(
    Map<String, dynamic> body,
  ) async {
    try {
      final docRef = await _firestore.collection('project_files').add(body);
      final doc = await docRef.get();
      final data = Map<String, dynamic>.from(doc.data() as Map);
      data['id'] = doc.id;
      return data;
    } catch (e) {
      throw Exception('Failed to add file metadata: $e');
    }
  }

  Future<List<Map<String, dynamic>>> fetchProjectFiles({
    String? projectId,
    String? studentId,
  }) async {
    try {
      Query query = _firestore.collection('project_files');
      if (projectId != null && projectId.isNotEmpty) {
        query = query.where('projectId', isEqualTo: projectId);
      }
      if (studentId != null && studentId.isNotEmpty) {
        query = query.where('studentId', isEqualTo: studentId);
      }
      final snapshot = await query
          .orderBy('uploadedAt', descending: true)
          .get();
      return snapshot.docs.map((d) {
        final data = Map<String, dynamic>.from(d.data() as Map);
        data['id'] = d.id;
        return data;
      }).toList();
    } catch (e) {
      // Some compound queries require a composite index in Firestore. If the
      // server responds with that error (cloud_firestore/failed-precondition)
      // attempt a safe client-side fallback to avoid crashing the UI.
      final err = e.toString();
      if (err.contains('requires an index') ||
          err.contains('create_composite') ||
          err.contains('failed-precondition')) {
        try {
          // Fallback: query by projectId only (if provided) and filter
          // client-side by studentId to avoid requiring a composite index.
          Query fallback = _firestore.collection('project_files');
          if (projectId != null && projectId.isNotEmpty) {
            fallback = fallback.where('projectId', isEqualTo: projectId);
          }
          final snap = await fallback
              .orderBy('uploadedAt', descending: true)
              .get();
          var results = snap.docs.map((d) {
            final data = Map<String, dynamic>.from(d.data() as Map);
            data['id'] = d.id;
            return data;
          }).toList();

          if (studentId != null && studentId.isNotEmpty) {
            results = results
                .where((m) => (m['studentId']?.toString() ?? '') == studentId)
                .toList();
          }
          return results;
        } catch (e2) {
          // If fallback fails, include the index creation URL if present in the
          // original Firestore error message to help the developer create it.
          final urlMatch = RegExp(
            r'https?://\S+create_composite\S*',
          ).firstMatch(err);
          final url = urlMatch?.group(0);
          if (url != null) {
            throw Exception(
              'Failed to fetch project files: $e. The query requires a composite index. Create it here: $url',
            );
          }
          throw Exception('Failed to fetch project files: $e');
        }
      }
      throw Exception('Failed to fetch project files: $e');
    }
  }

  /// Stream project files for real-time updates.
  Stream<List<Map<String, dynamic>>> streamProjectFiles({
    String? projectId,
    String? studentId,
  }) {
    Query query = _firestore.collection('project_files');
    if (projectId != null && projectId.isNotEmpty) {
      query = query.where('projectId', isEqualTo: projectId);
    }
    if (studentId != null && studentId.isNotEmpty) {
      query = query.where('studentId', isEqualTo: studentId);
    }
    query = query.orderBy('uploadedAt', descending: true);
    return query.snapshots().map((snap) {
      return snap.docs.map((d) {
        final data = Map<String, dynamic>.from(d.data() as Map);
        data['id'] = d.id;
        return data;
      }).toList();
    });
  }

  // File review operations
  Future<Map<String, dynamic>> addFileReview({
    required String fileId,
    required String adviserId,
    required String comments,
    required String decision,
  }) async {
    try {
      final body = {
        'fileId': fileId,
        'adviserId': adviserId,
        'comments': comments,
        'decision': decision,
        'createdAt': FieldValue.serverTimestamp(),
      };
      final docRef = await _firestore.collection('file_reviews').add(body);
      final doc = await docRef.get();

      // update file status
      await _firestore.collection('project_files').doc(fileId).update({
        'status': decision,
      });

      // Also add a review message to the parent project's messages subcollection
      try {
        final fileDoc = await _firestore
            .collection('project_files')
            .doc(fileId)
            .get();
        if (fileDoc.exists) {
          final fdata = fileDoc.data() as Map<String, dynamic>;
          final projectId = (fdata['projectId'] ?? '').toString();
          if (projectId.isNotEmpty) {
            // resolve adviser's display name for better chat readability
            String adviserDisplay = 'Adviser';
            try {
              final udoc = await _firestore
                  .collection('users')
                  .doc(adviserId)
                  .get();
              if (udoc.exists) {
                final ud = udoc.data();
                adviserDisplay =
                    (ud?['fullName'] ?? ud?['username'] ?? ud?['email'] ?? '')
                        .toString();
                if (adviserDisplay.trim().isEmpty) adviserDisplay = 'Adviser';
              }
            } catch (_) {}

            final reviewMessage =
                'Review by $adviserDisplay — $decision\n\nComments: $comments';
            // Use the existing sendMessage helper to write into projects/{id}/messages
            try {
              await sendMessage(
                projectId: projectId,
                senderId: adviserId,
                senderRole: 'adviser',
                senderDisplay: adviserDisplay,
                message: reviewMessage,
              );
            } catch (_) {
              // non-fatal - don't fail the review if message posting fails
            }
          }
        }
      } catch (_) {}

      final data = Map<String, dynamic>.from(doc.data() as Map);
      data['id'] = doc.id;
      return data;
    } catch (e) {
      throw Exception('Failed to add file review: $e');
    }
  }

  Future<List<Map<String, dynamic>>> fetchFileReviews(String fileId) async {
    try {
      final snapshot = await _firestore
          .collection('file_reviews')
          .where('fileId', isEqualTo: fileId)
          .orderBy('createdAt', descending: true)
          .get();
      return snapshot.docs.map((d) {
        final data = Map<String, dynamic>.from(d.data() as Map);
        data['id'] = d.id;
        return data;
      }).toList();
    } catch (e) {
      throw Exception('Failed to fetch file reviews: $e');
    }
  }

  // Chat messages stored in Firestore under projects/{projectId}/messages
  Future<Map<String, dynamic>> sendMessage({
    required String projectId,
    required String senderId,
    required String senderRole,
    String? senderDisplay,
    required String message,
  }) async {
    try {
      final col = _firestore
          .collection('projects')
          .doc(projectId)
          .collection('messages');
      final body = {
        'projectId': projectId,
        'senderId': senderId,
        'senderRole': senderRole,
        'message': message,
        'createdAt': FieldValue.serverTimestamp(),
        'isRead': false,
      };
      if (senderDisplay != null) body['senderDisplay'] = senderDisplay;
      final docRef = await col.add(body);
      final doc = await docRef.get();
      final data = Map<String, dynamic>.from(doc.data() as Map);
      data['id'] = doc.id;
      final created = data['createdAt'];
      if (created is Timestamp) {
        data['timestamp'] = created.millisecondsSinceEpoch;
      } else if (created is int) {
        data['timestamp'] = created;
      } else {
        data['timestamp'] = 0;
      }
      return data;
    } catch (e) {
      throw Exception('Failed to send message: $e');
    }
  }

  /// Stream messages for a given projectId from Firestore subcollection.
  Stream<List<Map<String, dynamic>>> streamProjectMessages(String projectId) {
    final col = _firestore
        .collection('projects')
        .doc(projectId)
        .collection('messages')
        .orderBy('createdAt', descending: false);
    return col.snapshots().map((snap) {
      return snap.docs.map((d) {
        final m = Map<String, dynamic>.from(d.data() as Map);
        m['id'] = d.id;
        final created = m['createdAt'];
        if (created is Timestamp) {
          m['timestamp'] = created.millisecondsSinceEpoch;
        } else if (created is int) {
          m['timestamp'] = created;
        } else {
          m['timestamp'] = 0;
        }
        return m;
      }).toList();
    });
  }

  /// Fetch messages once for a given projectId from Firestore subcollection.
  Future<List<Map<String, dynamic>>> fetchProjectMessages(
    String projectId,
  ) async {
    try {
      final snap = await _firestore
          .collection('projects')
          .doc(projectId)
          .collection('messages')
          .orderBy('createdAt', descending: false)
          .get();
      return snap.docs.map((d) {
        final m = Map<String, dynamic>.from(d.data() as Map);
        m['id'] = d.id;
        final created = m['createdAt'];
        if (created is Timestamp) {
          m['timestamp'] = created.millisecondsSinceEpoch;
        } else if (created is int) {
          m['timestamp'] = created;
        } else {
          m['timestamp'] = 0;
        }
        return m;
      }).toList();
    } catch (e) {
      throw Exception('Failed to fetch messages: $e');
    }
  }
}
