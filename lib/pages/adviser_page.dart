import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../models/project.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';

class AdviserPage extends StatefulWidget {
  const AdviserPage({super.key});

  @override
  State<AdviserPage> createState() => _AdviserPageState();
}

class _AdviserPageState extends State<AdviserPage> {
  final ApiService api = ApiService();
  late Stream<List<Project>> _projectsStream;
  late Stream<List<Map<String, dynamic>>> _filesStream;
  final AuthService _auth = AuthService();
  String? _role;
  String? _username;
  bool _authorized = false;
  bool _loadingAccess = true;
  String? _selectedProjectId;
  String? _selectedAdvisee;
  String _adviserView = 'dashboard';

  @override
  void initState() {
    super.initState();
    _checkAccess();
  }

  Future<void> _checkAccess() async {
    final token = await _auth.getToken();
    if (token == null) {
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/login');
      return;
    }
    final r = await _auth.getRole();
    final u = await _auth.getUsername();
    final uid = _auth.getCurrentUserId();
    setState(() {
      _role = r;
      _username = u;
      _authorized = (r == 'adviser' || r == 'admin');
      _projectsStream = _authorized
          ? api.streamProjects(adviserId: uid)
          : Stream.value(<Project>[]);
      _filesStream = _authorized
          ? api.streamProjectFiles()
          : Stream.value(<Map<String, dynamic>>[]);
      _loadingAccess = false;
    });
  }

  Future<void> _refresh() async {
    final uid = _auth.getCurrentUserId();
    setState(() {
      _projectsStream = api.streamProjects(adviserId: uid);
      _selectedProjectId = null;
    });
    try {
      await api.fetchProjects(adviserId: uid);
    } catch (_) {}
  }

  Future<int> _computeUnreadMessages(Set<String> projectIds) async {
    var count = 0;
    for (final id in projectIds) {
      try {
        final msgs = await api.fetchProjectMessages(id);
        for (var m in msgs) {
          final isRead = m['isRead'];
          if (isRead is bool) {
            if (!isRead) count++;
          } else if (isRead is String) {
            if (isRead.toLowerCase() == 'false') count++;
          }
        }
      } catch (_) {}
    }
    return count;
  }

  Widget _statCard(String title, String value, IconData icon) {
    return Container(
      width: 150,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Theme.of(context).dividerColor.withOpacity(0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: const TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  // Project details dialog removed (unused) to keep codebase minimal.

  Widget _buildSidebar(bool isInDrawer) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        UserAccountsDrawerHeader(
          accountName: Text(_username ?? ''),
          accountEmail: Text(_role ?? ''),
          currentAccountPicture: CircleAvatar(
            child: Text(
              (_username != null && _username!.isNotEmpty)
                  ? _username![0].toUpperCase()
                  : '?',
            ),
          ),
        ),
        ListTile(
          selected: _adviserView == 'dashboard',
          leading: const Icon(Icons.dashboard),
          title: const Text('Dashboard'),
          onTap: () {
            setState(() => _adviserView = 'dashboard');
            if (isInDrawer) Navigator.pop(context);
          },
        ),
        ListTile(
          selected: _adviserView == 'projects',
          leading: const Icon(Icons.folder),
          title: const Text('Projects'),
          onTap: () {
            setState(() => _adviserView = 'projects');
            if (isInDrawer) Navigator.pop(context);
          },
        ),
        ListTile(
          selected: _adviserView == 'my_advisee',
          leading: const Icon(Icons.person),
          title: const Text('My Advisee'),
          onTap: () {
            setState(() => _adviserView = 'my_advisee');
            if (isInDrawer) Navigator.pop(context);
          },
        ),
      ],
    );
  }

  Widget _buildMyAdviseeView() {
    return StreamBuilder<List<Project>>(
      stream: _projectsStream,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
        final projects = snap.data ?? [];
        if (projects.isEmpty)
          return const Center(child: Text('No advisees found.'));

        // Deduplicate student names
        final students =
            projects
                .map((p) => p.student.toString().trim())
                .where((s) => s.isNotEmpty)
                .toSet()
                .toList()
              ..sort((a, b) => a.compareTo(b));

        return SingleChildScrollView(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: students.map((studentName) {
              return ListTile(
                leading: CircleAvatar(
                  child: Text(
                    studentName.isNotEmpty ? studentName[0].toUpperCase() : '?',
                  ),
                ),
                title: Text(studentName),
                onTap: () {
                  // Select the first project for this student (if any) and switch to Projects view
                  final proj = projects.firstWhere(
                    (p) => p.student.toString().trim() == studentName,
                    orElse: () => Project(
                      id: '',
                      title: '',
                      domain: '',
                      student: '',
                      adviser: '',
                      status: '',
                    ),
                  );
                  setState(() {
                    _selectedAdvisee = studentName;
                    _selectedProjectId = proj.id.isNotEmpty ? proj.id : null;
                    _filesStream = proj.id.isNotEmpty
                        ? api.streamProjectFiles(projectId: proj.id)
                        : api.streamProjectFiles();
                    _adviserView = 'projects';
                  });
                },
              );
            }).toList(),
          ),
        );
      },
    );
  }

  // Advisees UI removed per user request.

  Widget _buildMainPanel() {
    return StreamBuilder<List<Project>>(
      stream: _projectsStream,
      builder: (context, projSnap) {
        if (projSnap.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator());
        if (projSnap.hasError)
          return Center(child: Text('Error: ${projSnap.error}'));
        final projects = projSnap.data ?? [];
        final projectCount = projects.length;
        final uniqueStudents = projects
            .map((p) => p.student)
            .where((s) => s.isNotEmpty)
            .toSet()
            .length;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(12.0),
                child: Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Overview',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text('Projects: $projectCount'),
                            Text('Students: $uniqueStudents'),
                            if (_selectedAdvisee != null)
                              Text('Selected: ${_selectedAdvisee!}'),
                          ],
                        ),
                        const Icon(Icons.school, size: 40),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12.0),
                child: StreamBuilder<List<Map<String, dynamic>>>(
                  stream: _filesStream,
                  builder: (context, fSnap) {
                    if (fSnap.connectionState == ConnectionState.waiting) {
                      return const SizedBox(
                        height: 88,
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final allFiles = fSnap.data ?? [];
                    final projectIds = projects
                        .map((p) => p.id)
                        .whereType<String>()
                        .toSet();
                    final adviserFiles = allFiles
                        .where(
                          (f) => projectIds.contains(
                            (f['projectId'] ?? '').toString(),
                          ),
                        )
                        .toList();
                    final pendingReviews = adviserFiles
                        .where(
                          (f) => (f['status'] ?? '')
                              .toString()
                              .toLowerCase()
                              .contains('pending'),
                        )
                        .length;
                    final approved = adviserFiles.where((f) {
                      final s = (f['status'] ?? '').toString().toLowerCase();
                      return s.contains('approved') &&
                          !s.contains('needs revision');
                    }).length;
                    final needsRevision = adviserFiles.where((f) {
                      final s = (f['status'] ?? '').toString().toLowerCase();
                      return s.contains('revision') ||
                          s.contains('needs revision');
                    }).length;

                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _statCard(
                          'Assigned Students',
                          '$uniqueStudents',
                          Icons.group,
                        ),
                        _statCard(
                          'Pending Reviews',
                          '$pendingReviews',
                          Icons.pending_actions,
                        ),
                        _statCard(
                          'Approved Files',
                          '$approved',
                          Icons.check_circle_outline,
                        ),
                        _statCard(
                          'Needs Revision',
                          '$needsRevision',
                          Icons.edit,
                        ),
                        FutureBuilder<int>(
                          future: _computeUnreadMessages(projectIds),
                          builder: (ctx, uSnap) {
                            final unread =
                                uSnap.connectionState == ConnectionState.waiting
                                ? '...'
                                : '${uSnap.data ?? 0}';
                            return _statCard(
                              'Unread Messages',
                              unread,
                              Icons.mark_chat_unread,
                            );
                          },
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: _filesStream,
                builder: (context, fSnap) {
                  if (fSnap.connectionState == ConnectionState.waiting)
                    return const Center(child: CircularProgressIndicator());
                  final allFiles = fSnap.data ?? [];
                  final projectIds = projects
                      .map((p) => p.id)
                      .whereType<String>()
                      .toSet();
                  final adviserFiles = allFiles
                      .where(
                        (f) => projectIds.contains(
                          (f['projectId'] ?? '').toString(),
                        ),
                      )
                      .toList();
                  final recent = adviserFiles.take(6).toList();
                  final pending = adviserFiles
                      .where(
                        (f) => (f['status'] ?? '')
                            .toString()
                            .toLowerCase()
                            .contains('pending'),
                      )
                      .toList();

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(8.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Recent File Submissions',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 8),
                              ...recent.map((f) {
                                final name = f['fileName'] ?? '';
                                final url = f['fileUrl'] ?? '';
                                final uploadedAt = f['uploadedAt'];
                                String dateStr = '';
                                try {
                                  if (uploadedAt is Timestamp) {
                                    dateStr = DateFormat(
                                      'yyyy-MM-dd – hh:mm a',
                                    ).format(uploadedAt.toDate().toLocal());
                                  }
                                } catch (_) {}
                                final projId = (f['projectId'] ?? '')
                                    .toString();
                                final student = projects
                                    .firstWhere(
                                      (p) => p.id == projId,
                                      orElse: () => Project(
                                        id: '',
                                        title: '',
                                        domain: '',
                                        student: '',
                                        adviser: '',
                                        status: '',
                                      ),
                                    )
                                    .student;
                                return ListTile(
                                  title: Text(name),
                                  subtitle: Text(
                                    'Student: $student — $dateStr',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.open_in_new),
                                        onPressed: url != ''
                                            ? () => launchUrlString(
                                                url,
                                                mode: LaunchMode
                                                    .externalApplication,
                                              )
                                            : null,
                                      ),
                                      TextButton(
                                        onPressed: () async {
                                          final commentsCtl =
                                              TextEditingController();
                                          String decision = 'Approved';
                                          bool markComplete = false;
                                          final fileId = f['id'] ?? '';
                                          final res = await showDialog<bool>(
                                            context: context,
                                            builder: (ctx) => StatefulBuilder(
                                              builder: (ctx2, setSt) => AlertDialog(
                                                title: const Text(
                                                  'Add File Review',
                                                ),
                                                content: Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    TextField(
                                                      controller: commentsCtl,
                                                      decoration:
                                                          const InputDecoration(
                                                            labelText:
                                                                'Comments',
                                                          ),
                                                    ),
                                                    const SizedBox(height: 8),
                                                    DropdownButtonFormField<
                                                      String
                                                    >(
                                                      value: decision,
                                                      items: const [
                                                        DropdownMenuItem(
                                                          value: 'Approved',
                                                          child: Text(
                                                            'Approved',
                                                          ),
                                                        ),
                                                        DropdownMenuItem(
                                                          value:
                                                              'Needs Revision',
                                                          child: Text(
                                                            'Needs Revision',
                                                          ),
                                                        ),
                                                        DropdownMenuItem(
                                                          value: 'Rejected',
                                                          child: Text(
                                                            'Rejected',
                                                          ),
                                                        ),
                                                        DropdownMenuItem(
                                                          value:
                                                              'Final Approved',
                                                          child: Text(
                                                            'Final Approved',
                                                          ),
                                                        ),
                                                      ],
                                                      onChanged: (v) => setSt(
                                                        () => decision =
                                                            v ?? 'Approved',
                                                      ),
                                                      decoration:
                                                          const InputDecoration(
                                                            labelText:
                                                                'Decision',
                                                          ),
                                                    ),
                                                    CheckboxListTile(
                                                      value: markComplete,
                                                      onChanged: (v) => setSt(
                                                        () => markComplete =
                                                            v ?? false,
                                                      ),
                                                      title: const Text(
                                                        'Mark project completed',
                                                      ),
                                                      controlAffinity:
                                                          ListTileControlAffinity
                                                              .leading,
                                                    ),
                                                  ],
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(
                                                          ctx,
                                                          false,
                                                        ),
                                                    child: const Text('Cancel'),
                                                  ),
                                                  ElevatedButton(
                                                    onPressed: () async {
                                                      final adviserId =
                                                          _auth
                                                              .getCurrentUserId() ??
                                                          '';
                                                      try {
                                                        await api.addFileReview(
                                                          fileId: fileId,
                                                          adviserId: adviserId,
                                                          comments:
                                                              commentsCtl.text,
                                                          decision: decision,
                                                        );
                                                        if (markComplete &&
                                                            _selectedProjectId !=
                                                                null)
                                                          await api
                                                              .updateProjectStatus(
                                                                _selectedProjectId!,
                                                                'Completed',
                                                              );
                                                        Navigator.pop(
                                                          ctx,
                                                          true,
                                                        );
                                                      } catch (e) {
                                                        if (!mounted) return;
                                                        ScaffoldMessenger.of(
                                                          context,
                                                        ).showSnackBar(
                                                          SnackBar(
                                                            content: Text(
                                                              'Failed: $e',
                                                            ),
                                                          ),
                                                        );
                                                      }
                                                    },
                                                    child: const Text('Submit'),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                          if (res == true) setState(() {});
                                        },
                                        child: const Text('Review'),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(8.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Pending Reviews',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 8),
                              ...pending.map((f) {
                                final fileName = f['fileName'] ?? '';
                                final projId = (f['projectId'] ?? '')
                                    .toString();
                                final proj = projects.firstWhere(
                                  (p) => p.id == projId,
                                  orElse: () => Project(
                                    id: '',
                                    title: '',
                                    domain: '',
                                    student: '',
                                    adviser: '',
                                    status: '',
                                  ),
                                );
                                final projectTitle = proj.title;
                                return ListTile(
                                  title: Text(
                                    projectTitle.isNotEmpty
                                        ? projectTitle
                                        : proj.student,
                                  ),
                                  subtitle: Text(fileName),
                                  trailing: TextButton(
                                    onPressed: () {
                                      setState(() {
                                        _selectedAdvisee = proj.student;
                                        _selectedProjectId = projId;
                                        _filesStream = api.streamProjectFiles(
                                          projectId: projId,
                                        );
                                      });
                                    },
                                    child: const Text('Review'),
                                  ),
                                );
                              }).toList(),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      StreamBuilder<List<Map<String, dynamic>>>(
                        stream: api.streamSchedules(),
                        builder: (ctx2, schSnap) {
                          if (schSnap.connectionState ==
                              ConnectionState.waiting)
                            return const SizedBox();
                          final scheds = (schSnap.data ?? [])
                              .where(
                                (s) => projectIds.contains(
                                  (s['projectId'] ?? '').toString(),
                                ),
                              )
                              .toList();
                          scheds.sort((a, b) {
                            try {
                              final da = DateTime.parse(
                                (a['scheduledAt'] ?? '').toString(),
                              );
                              final db = DateTime.parse(
                                (b['scheduledAt'] ?? '').toString(),
                              );
                              return da.compareTo(db);
                            } catch (_) {
                              return 0;
                            }
                          });
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(8.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Upcoming Activities',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  ...scheds.take(5).map((s) {
                                    final when =
                                        s['scheduledAt'] ??
                                        s['scheduled_at'] ??
                                        '';
                                    String whenStr = '';
                                    try {
                                      if (when is Timestamp)
                                        whenStr = DateFormat(
                                          'yyyy-MM-dd – hh:mm a',
                                        ).format(when.toDate().toLocal());
                                      else if (when is String &&
                                          when.isNotEmpty)
                                        whenStr = DateTime.parse(
                                          when,
                                        ).toLocal().toString();
                                    } catch (_) {}
                                    return ListTile(
                                      title: Text(
                                        s['title']?.toString() ??
                                            s['projectId']?.toString() ??
                                            'Schedule',
                                      ),
                                      subtitle: Text(whenStr),
                                    );
                                  }).toList(),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showProjectFilesDialog(Project proj) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Files for ${proj.title}'),
        content: SizedBox(
          width: double.maxFinite,
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: api.streamProjectFiles(projectId: proj.id),
            builder: (ctx2, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const SizedBox(
                  height: 120,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snap.hasError) {
                return Text('Error loading files: ${snap.error}');
              }
              final files = snap.data ?? [];
              if (files.isEmpty) {
                return const Text('No files submitted for this project yet.');
              }
              return ListView.separated(
                shrinkWrap: true,
                itemCount: files.length,
                separatorBuilder: (_, __) => const Divider(),
                itemBuilder: (context, index) {
                  final file = files[index];
                  final name = file['fileName'] ?? 'Untitled file';
                  final status = file['status'] ?? 'Unknown';
                  final uploadedAt = file['uploadedAt'];
                  String dateStr = '';
                  try {
                    if (uploadedAt is Timestamp) {
                      dateStr = DateFormat(
                        'yyyy-MM-dd – hh:mm a',
                      ).format(uploadedAt.toDate().toLocal());
                    } else if (uploadedAt is String && uploadedAt.isNotEmpty) {
                      dateStr = DateTime.parse(uploadedAt).toLocal().toString();
                    }
                  } catch (_) {}
                  final url = file['fileUrl'] ?? '';
                  return ListTile(
                    title: Text(name.toString()),
                    subtitle: Text(
                      'Status: $status${dateStr.isNotEmpty ? ' • $dateStr' : ''}',
                    ),
                    trailing: url.toString().isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.open_in_new),
                            onPressed: () => launchUrlString(
                              url.toString(),
                              mode: LaunchMode.externalApplication,
                            ),
                          )
                        : null,
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildProjectsView() {
    return StreamBuilder<List<Project>>(
      stream: _projectsStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return Center(child: Text('Error: ${snapshot.error}'));
        final projects = snapshot.data ?? [];
        if (projects.isEmpty)
          return const Center(child: Text('No projects found'));

        return SingleChildScrollView(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: const [
                    DataColumn(label: Text('Student')),
                    DataColumn(label: Text('Title')),
                    DataColumn(label: Text('Actions')),
                  ],
                  rows: projects.map((proj) {
                    return DataRow(
                      cells: [
                        DataCell(Text(proj.student)),
                        DataCell(
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 300),
                            child: Text(
                              proj.approvedTitle.isNotEmpty
                                  ? proj.approvedTitle
                                  : proj.title,
                            ),
                          ),
                        ),
                        DataCell(
                          TextButton(
                            onPressed: () => _showProjectFilesDialog(proj),
                            child: const Text('View'),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  Widget _buildContentArea() {
    switch (_adviserView) {
      case 'projects':
        return _buildProjectsView();
      case 'my_advisee':
        return _buildMyAdviseeView();
      case 'dashboard':
      default:
        return _buildMainPanel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final showSidebar = width >= 700;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Adviser Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _refresh,
          ),
          if (_username != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    child: Text(
                      (_username != null && _username!.isNotEmpty)
                          ? _username![0].toUpperCase()
                          : '?',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_username!, style: const TextStyle(fontSize: 14)),
                      Text(_role ?? '', style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await _auth.logout();
              if (!mounted) return;
              Navigator.pushReplacementNamed(context, '/');
            },
          ),
        ],
      ),
      drawer: showSidebar ? null : Drawer(child: _buildSidebar(true)),
      body: _loadingAccess
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: _authorized
                  ? (showSidebar
                        ? Row(
                            children: [
                              SizedBox(
                                width: 300,
                                child: Material(
                                  color: Theme.of(context).canvasColor,
                                  child: _buildSidebar(false),
                                ),
                              ),
                              const VerticalDivider(width: 1),
                              Expanded(child: _buildContentArea()),
                              const SizedBox.shrink(),
                            ],
                          )
                        : _buildContentArea())
                  : Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text('Unauthorized — adviser access required'),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: () => Navigator.pushReplacementNamed(
                              context,
                              '/login',
                            ),
                            child: const Text('Login'),
                          ),
                        ],
                      ),
                    ),
            ),
    );
  }
}
