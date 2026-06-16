import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../models/project.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({Key? key}) : super(key: key);

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final ApiService api = ApiService();
  final AuthService _auth = AuthService();

  late Stream<List<Map<String, dynamic>>> _usersStream;
  late Stream<List<Map<String, dynamic>>> _titlesStream;
  late Stream<List<Project>> _projectsStream;
  late Stream<List<Map<String, dynamic>>> _schedulesStream;

  bool _authorized = false;
  bool _loading = true;
  int _selectedIndex = 2; // default to dashboard
  String? _role;
  String? _username;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final token = await _auth.getToken();
    if (token == null) {
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/login');
      return;
    }
    final r = await _auth.getRole();
    final u = await _auth.getUsername();
    setState(() {
      _role = r;
      _username = u;
      _authorized = (r == 'admin');
      _usersStream = api.streamUsers();
      _titlesStream = api.streamTitleProposals();
      _projectsStream = api.streamProjects();
      _schedulesStream = api.streamSchedules();
      _loading = false;
    });
  }

  Future<void> _refresh() async {
    setState(() {
      _usersStream = api.streamUsers();
      _titlesStream = api.streamTitleProposals();
      _projectsStream = api.streamProjects();
      _schedulesStream = api.streamSchedules();
    });
    try {
      await api.fetchUsers();
      await api.fetchTitleProposals();
      await api.fetchProjects();
    } catch (_) {}
  }

  Future<void> _setScheduleOutcome(
    String scheduleId,
    String outcome, {
    String? remarks,
  }) async {
    try {
      await api.updateScheduleOutcome(scheduleId, outcome, remarks: remarks);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Schedule updated')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to update schedule: $e')));
    }
  }

  Future<void> _handleSchedulePressed({
    required String proposalId,
    required String studentId,
    required String studentName,
  }) async {
    await _showScheduleDialog(
      proposalId: proposalId,
      studentId: studentId,
      studentName: studentName,
    );
  }

  Future<void> _showScheduleDialog({
    required String proposalId,
    required String studentId,
    required String studentName,
  }) async {
    final dateCtl = TextEditingController();
    DateTime? picked;
    String venue = '';
    String purpose = '';
    String notes = '';

    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setSt) => AlertDialog(
          title: Text('Schedule Defense for $studentName'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  readOnly: true,
                  controller: dateCtl,
                  decoration: const InputDecoration(labelText: 'Date & Time'),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx2,
                      initialDate: DateTime.now(),
                      firstDate: DateTime.now().subtract(
                        const Duration(days: 1),
                      ),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (d != null) {
                      final t = await showTimePicker(
                        context: ctx2,
                        initialTime: TimeOfDay.now(),
                      );
                      if (t != null) {
                        picked = DateTime(
                          d.year,
                          d.month,
                          d.day,
                          t.hour,
                          t.minute,
                        );
                        dateCtl.text = DateFormat(
                          'yyyy-MM-dd – hh:mm a',
                        ).format(picked!.toLocal());
                        setSt(() {});
                      }
                    }
                  },
                ),
                TextField(
                  decoration: const InputDecoration(labelText: 'Venue'),
                  onChanged: (v) => venue = v,
                ),
                TextField(
                  decoration: const InputDecoration(labelText: 'Purpose'),
                  onChanged: (v) => purpose = v,
                ),
                TextField(
                  decoration: const InputDecoration(labelText: 'Notes'),
                  onChanged: (v) => notes = v,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx2, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (picked == null) return;
                try {
                  final body = <String, dynamic>{
                    'proposalId': proposalId,
                    'student': studentId,
                    'scheduledAt': Timestamp.fromDate(picked!.toUtc()),
                    'location': venue,
                    'purpose': purpose,
                    'notes': notes,
                    'createdAt': FieldValue.serverTimestamp(),
                    'outcome': 'scheduled',
                  };
                  await api.createSchedule(body);
                  Navigator.pop(ctx2, true);
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Failed to schedule: $e')),
                  );
                }
              },
              child: const Text('Schedule'),
            ),
          ],
        ),
      ),
    );

    if (res == true) {
      await _refresh();
    }
  }

  void _showUserDialog(Map<String, dynamic> u) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(u['username'] ?? 'User'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Email: ${u['email'] ?? ''}'),
              const SizedBox(height: 8),
              Text('Role: ${u['role'] ?? ''}'),
              const SizedBox(height: 8),
              Text('Status: ${u['accountStatus'] ?? u['status'] ?? ''}'),
            ],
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
          selected: _selectedIndex == 2,
          leading: const Icon(Icons.dashboard),
          title: const Text('Dashboard'),
          onTap: () {
            setState(() => _selectedIndex = 2);
            if (isInDrawer) Navigator.pop(context);
          },
        ),
        ListTile(
          selected: _selectedIndex == 0,
          leading: const Icon(Icons.people),
          title: const Text('Users'),
          onTap: () {
            setState(() => _selectedIndex = 0);
            if (isInDrawer) Navigator.pop(context);
          },
        ),
        ListTile(
          selected: _selectedIndex == 1,
          leading: const Icon(Icons.title),
          title: const Text('Title Proposals'),
          onTap: () {
            setState(() => _selectedIndex = 1);
            if (isInDrawer) Navigator.pop(context);
          },
        ),
        ListTile(
          selected: _selectedIndex == 3,
          leading: const Icon(Icons.folder),
          title: const Text('Projects'),
          onTap: () {
            setState(() => _selectedIndex = 3);
            if (isInDrawer) Navigator.pop(context);
          },
        ),
        ListTile(
          selected: _selectedIndex == 4,
          leading: const Icon(Icons.schedule),
          title: const Text('Schedules'),
          onTap: () {
            setState(() => _selectedIndex = 4);
            if (isInDrawer) Navigator.pop(context);
          },
        ),
      ],
    );
  }

  Widget _buildContentArea() {
    if (!_authorized) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('Unauthorized — admin access required'),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () =>
                  Navigator.pushReplacementNamed(context, '/login'),
              child: const Text('Login'),
            ),
          ],
        ),
      );
    }

    switch (_selectedIndex) {
      case 0:
        return _buildUsersView();
      case 1:
        return _buildTitlesView();
      case 3:
        return _buildProjectsView();
      case 4:
        return _buildSchedulesView();
      case 2:
      default:
        return _buildDashboardView();
    }
  }

  Widget _buildUsersView() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _usersStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return Center(child: Text('Error: ${snapshot.error}'));
        final users = snapshot.data ?? [];
        if (users.isEmpty) return const Center(child: Text('No users found'));

        return SingleChildScrollView(
          padding: const EdgeInsets.all(12.0),
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: const [
              DataColumn(label: Text('ID')),
              DataColumn(label: Text('Username')),
              DataColumn(label: Text('Status')),
              DataColumn(label: Text('Role')),
              DataColumn(label: Text('Actions')),
            ],
            rows: users.map((u) {
              return DataRow(
                cells: [
                  DataCell(Text('${u['id'] ?? ''}')),
                  DataCell(Text(u['username'] ?? '')),
                  DataCell(Text(u['accountStatus'] ?? u['status'] ?? '')),
                  DataCell(Text(u['role'] ?? '')),
                  DataCell(
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => _showUserDialog(u),
                          child: const Text('View'),
                        ),
                        TextButton(
                          onPressed:
                              (u['accountStatus'] == 'Approved' ||
                                  (u['status'] == 'accepted'))
                              ? null
                              : () async {
                                  try {
                                    await api.updateUserStatus(
                                      u['id'],
                                      'Approved',
                                    );
                                    await _refresh();
                                  } catch (e) {
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Failed to update user: $e',
                                        ),
                                      ),
                                    );
                                  }
                                },
                          child: const Text('Approve'),
                        ),
                        TextButton(
                          onPressed:
                              (u['accountStatus'] == 'Rejected' ||
                                  (u['status'] == 'rejected'))
                              ? null
                              : () async {
                                  try {
                                    await api.updateUserStatus(
                                      u['id'],
                                      'Rejected',
                                    );
                                    await _refresh();
                                  } catch (e) {
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Failed to update user: $e',
                                        ),
                                      ),
                                    );
                                  }
                                },
                          child: const Text('Reject'),
                        ),
                        TextButton(
                          onPressed: (u['accountStatus'] == 'Inactive')
                              ? null
                              : () async {
                                  try {
                                    await api.updateUserStatus(
                                      u['id'],
                                      'Inactive',
                                    );
                                    await _refresh();
                                  } catch (e) {
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Failed to update user: $e',
                                        ),
                                      ),
                                    );
                                  }
                                },
                          child: const Text('Deactivate'),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () async {
                            final uid = u['id']?.toString() ?? '';
                            if (uid.isEmpty) return;
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Delete User'),
                                content: const Text(
                                  'Are you sure you want to delete this user? This will remove the user record from the database.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('Cancel'),
                                  ),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red,
                                    ),
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('Delete'),
                                  ),
                                ],
                              ),
                            );
                            if (confirm != true) return;
                            try {
                              await api.deleteUser(uid);
                              await _refresh();
                            } catch (e) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Failed to delete user: $e'),
                                ),
                              );
                            }
                          },
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _buildTitlesView() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _titlesStream,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
        final proposals = snap.data ?? [];
        if (proposals.isEmpty)
          return const Center(child: Text('No proposals found'));

        // Need user display names to show full name for each proposal
        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: _usersStream,
          builder: (context, usersSnap) {
            if (usersSnap.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            if (usersSnap.hasError)
              return Center(child: Text('Error: ${usersSnap.error}'));
            final users = usersSnap.data ?? [];

            final Map<String, String> userNames = {};
            for (var u in users) {
              try {
                final id = (u['id'] ?? u['uid'] ?? '').toString();
                final display =
                    (u['fullName'] ?? u['username'] ?? u['email'] ?? '')
                        .toString();
                if (id.isNotEmpty)
                  userNames[id] = display.isNotEmpty ? display : id;
              } catch (_) {}
            }

            return StreamBuilder<List<Map<String, dynamic>>>(
              stream: _schedulesStream,
              builder: (ctxSched, schedSnap) {
                final schedules = schedSnap.data ?? <Map<String, dynamic>>[];

                // Map proposalId -> whether remarks indicate 'Title Defended'
                final Map<String, bool> defended = {};
                for (var s in schedules) {
                  try {
                    final pid = (s['proposalId'] ?? '').toString();
                    final remarks = (s['remarks'] ?? s['notes'] ?? '')
                        .toString();
                    if (pid.isEmpty) continue;
                    if (remarks.toLowerCase().contains('title defended'))
                      defended[pid] = true;
                  } catch (_) {}
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(12.0),
                  itemCount: proposals.length,
                  itemBuilder: (context, index) {
                    final p = proposals[index];
                    final id = (p['id'] ?? '').toString();
                    final title1 = (p['title1'] ?? '').toString();
                    final title2 = (p['title2'] ?? '').toString();
                    final title3 = (p['title3'] ?? '').toString();
                    final studentId = (p['studentId'] ?? p['student'] ?? '')
                        .toString();
                    final studentName =
                        userNames[studentId] ??
                        (p['studentName'] ?? studentId).toString();
                    final status = (p['status'] ?? '').toString();

                    // submittedAt may be a Timestamp, string or int
                    DateTime? submittedDt;
                    final submittedRaw =
                        p['submittedAt'] ?? p['submitted_at'] ?? p['createdAt'];
                    try {
                      if (submittedRaw is Timestamp)
                        submittedDt = submittedRaw.toDate().toLocal();
                      else if (submittedRaw is int)
                        submittedDt = DateTime.fromMillisecondsSinceEpoch(
                          submittedRaw,
                        ).toLocal();
                      else if (submittedRaw is String &&
                          submittedRaw.isNotEmpty)
                        submittedDt = DateTime.tryParse(
                          submittedRaw,
                        )?.toLocal();
                    } catch (_) {
                      submittedDt = null;
                    }
                    final submittedStr = submittedDt != null
                        ? DateFormat('yyyy-MM-dd – hh:mm a').format(submittedDt)
                        : '';

                    // approvedAt may be present when a title was approved
                    final approvedTitle =
                        (p['approvedTitle'] ?? p['approved_title'] ?? '')
                            .toString();
                    DateTime? approvedDt;
                    final approvedRaw =
                        p['approvedAt'] ?? p['approved_at'] ?? p['approved_on'];
                    try {
                      if (approvedRaw is Timestamp)
                        approvedDt = approvedRaw.toDate().toLocal();
                      else if (approvedRaw is int)
                        approvedDt = DateTime.fromMillisecondsSinceEpoch(
                          approvedRaw,
                        ).toLocal();
                      else if (approvedRaw is String && approvedRaw.isNotEmpty)
                        approvedDt = DateTime.tryParse(approvedRaw)?.toLocal();
                    } catch (_) {
                      approvedDt = null;
                    }
                    final approvedStr = approvedDt != null
                        ? DateFormat('yyyy-MM-dd – hh:mm a').format(approvedDt)
                        : '';

                    Future<void> _approve(String chosenTitle) async {
                      try {
                        await api.updateTitleProposalStatus(
                          id,
                          'approved',
                          approvedTitle: chosenTitle,
                        );
                        await _refresh();
                      } catch (e) {
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Failed to update: $e')),
                        );
                      }
                    }

                    Future<void> _reject() async {
                      try {
                        await api.updateTitleProposalStatus(
                          id,
                          'rejected',
                          remarks: 'Rejected after defense',
                        );
                        await _refresh();
                      } catch (e) {
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Failed to update: $e')),
                        );
                      }
                    }

                    Widget titleRow(String label, String text) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.0),
                        child: Row(
                          children: [
                            Expanded(child: Text('$label $text')),
                            TextButton(
                              onPressed: id.isEmpty
                                  ? null
                                  : () => _approve(text),
                              child: const Text('Approve'),
                            ),
                            TextButton(
                              onPressed: id.isEmpty ? null : () => _reject(),
                              child: const Text('Reject'),
                            ),
                          ],
                        ),
                      );
                    }

                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 6.0),
                      child: Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Proposed Titles',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            titleRow('1.', title1),
                            titleRow('2.', title2),
                            titleRow('3.', title3),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Student: $studentName • Status: ${status.isNotEmpty ? status : '-'}${submittedStr.isNotEmpty ? ' • Submitted: $submittedStr' : ''}',
                                    style: const TextStyle(
                                      color: Colors.black87,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: id.isEmpty
                                      ? null
                                      : () => _handleSchedulePressed(
                                          proposalId: id,
                                          studentId: studentId,
                                          studentName: studentName,
                                        ),
                                  child: const Text('Schedule'),
                                ),
                              ],
                            ),
                            if (status.toString().toLowerCase().contains(
                              'approved',
                            ))
                              Padding(
                                padding: const EdgeInsets.only(top: 8.0),
                                child: Text(
                                  'Student: $studentName • Approved: ${approvedTitle.isNotEmpty ? approvedTitle : '-'}${approvedStr.isNotEmpty ? ' • On: $approvedStr' : ''}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Colors.green[700],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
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
          scrollDirection: Axis.horizontal,
          child: DataTable(
            dataRowHeight: 72,
            columns: const [
              DataColumn(label: Text('Student')),
              DataColumn(label: Text('Title')),
              DataColumn(label: Text('Adviser')),
              DataColumn(label: Text('Status')),
              DataColumn(label: Text('Actions')),
            ],
            rows: projects.map((proj) {
              return DataRow(
                cells: [
                  DataCell(
                    Align(
                      alignment: Alignment.topLeft,
                      child: Text(proj.student),
                    ),
                  ),
                  DataCell(
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 300),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              proj.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.black),
                            ),
                            if (proj.approvedTitle.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4.0),
                                child: Text(
                                  proj.approvedTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.black,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  DataCell(
                    Align(
                      alignment: Alignment.topLeft,
                      child: Text(proj.adviser),
                    ),
                  ),
                  DataCell(
                    Align(
                      alignment: Alignment.topLeft,
                      child: Text(proj.status),
                    ),
                  ),
                  DataCell(
                    Align(
                      alignment: Alignment.topLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () async {
                              await showDialog<void>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Project Details'),
                                  content: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Title: ${proj.title}'),
                                      const SizedBox(height: 8),
                                      Text('Student: ${proj.student}'),
                                      const SizedBox(height: 8),
                                      Text('Adviser: ${proj.adviser}'),
                                      const SizedBox(height: 8),
                                      Text('Status: ${proj.status}'),
                                    ],
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: const Text('Close'),
                                    ),
                                  ],
                                ),
                              );
                            },
                            child: const Text('View'),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () async {
                              // Assign adviser: open a selection dialog (list of advisers)
                              try {
                                final advisers = await api.fetchAdvisers();
                                final selection = await showDialog<String?>(
                                  context: context,
                                  builder: (ctx) => SimpleDialog(
                                    title: const Text('Assign Adviser'),
                                    children: advisers.map((a) {
                                      final aid = a['id']?.toString() ?? '';
                                      final display =
                                          (a['fullName'] ??
                                                  a['username'] ??
                                                  a['email'] ??
                                                  '')
                                              .toString();
                                      return SimpleDialogOption(
                                        onPressed: () =>
                                            Navigator.pop(ctx, aid),
                                        child: Text(display),
                                      );
                                    }).toList(),
                                  ),
                                );
                                if (selection != null && selection.isNotEmpty) {
                                  await api.assignAdviserToProject(
                                    proj.id,
                                    selection,
                                  );
                                  await _refresh();
                                }
                              } catch (e) {
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Failed to load advisers: $e',
                                    ),
                                  ),
                                );
                              }
                            },
                            child: const Text('Assign Adviser'),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () async {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Delete Project'),
                                  content: const Text(
                                    'Delete this project? This cannot be undone.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(ctx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    ElevatedButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: const Text('Delete'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirm == true) {
                                try {
                                  await api.deleteProject(proj.id);
                                  await _refresh();
                                } catch (e) {
                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Failed to delete project: $e',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red,
                            ),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _buildSchedulesView() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _schedulesStream,
      builder: (context, schedSnap) {
        if (schedSnap.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator());
        if (schedSnap.hasError)
          return Center(child: Text('Error: ${schedSnap.error}'));
        final schedules = schedSnap.data ?? <Map<String, dynamic>>[];

        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: _usersStream,
          builder: (context, usersSnap) {
            if (usersSnap.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            if (usersSnap.hasError)
              return Center(child: Text('Error: ${usersSnap.error}'));
            final users = (usersSnap.data as List<dynamic>?) ?? <dynamic>[];

            if (schedules.isEmpty)
              return const Center(child: Text('No schedules'));

            final Map<String, String> userNames = {};
            for (var u in users) {
              try {
                final id = (u['id'] ?? u['uid'] ?? '').toString();
                final display =
                    (u['fullName'] ?? u['username'] ?? u['email'] ?? '')
                        .toString();
                if (id.isNotEmpty)
                  userNames[id] = display.isNotEmpty ? display : id;
              } catch (_) {}
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.all(12.0),
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Student')),
                  DataColumn(label: Text('When')),
                  DataColumn(label: Text('Venue')),
                  DataColumn(label: Text('Purpose')),
                  DataColumn(label: Text('Remarks')),
                  DataColumn(label: Text('Actions')),
                ],
                rows: schedules.map((s) {
                  final id = s['id']?.toString() ?? '';
                  final studentRaw = s['student'] ?? s['studentId'] ?? '';
                  final studentKey = studentRaw?.toString() ?? '';
                  final student = userNames[studentKey] ?? studentKey;
                  final scheduledAtRaw = s['scheduledAt'] ?? s['scheduled_at'];
                  DateTime? dt;
                  try {
                    if (scheduledAtRaw is Timestamp)
                      dt = scheduledAtRaw.toDate().toLocal();
                    else if (scheduledAtRaw is String &&
                        scheduledAtRaw.isNotEmpty)
                      dt = DateTime.tryParse(scheduledAtRaw)?.toLocal();
                  } catch (_) {
                    dt = null;
                  }
                  final scheduledStr = dt != null
                      ? DateFormat('yyyy-MM-dd – hh:mm a').format(dt)
                      : '';
                  final location = s['location']?.toString() ?? '';
                  final purpose = s['purpose']?.toString() ?? '';
                  final notes = s['notes']?.toString() ?? '';
                  final remarks = s['remarks']?.toString() ?? notes;
                  final outcome = s['outcome']?.toString() ?? '';

                  // Determine remark display text and color
                  final remarkText = remarks.isNotEmpty ? remarks : '';
                  Color remarkColor;
                  try {
                    final lower = remarkText.toLowerCase();
                    if (lower.contains('title defended')) {
                      remarkColor = Colors.green;
                    } else if (outcome.toLowerCase().contains('no-show') ||
                        lower.contains('no-show')) {
                      remarkColor = Colors.red;
                    } else {
                      remarkColor =
                          Theme.of(context).textTheme.bodyMedium?.color ??
                          Colors.black;
                    }
                  } catch (_) {
                    remarkColor =
                        Theme.of(context).textTheme.bodyMedium?.color ??
                        Colors.black;
                  }

                  return DataRow(
                    cells: [
                      DataCell(Text(student)),
                      DataCell(Text(scheduledStr)),
                      DataCell(Text(location)),
                      DataCell(
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: 200),
                          child: Text(purpose),
                        ),
                      ),
                      DataCell(
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: 250),
                          child: Text(
                            remarkText,
                            style: TextStyle(color: remarkColor),
                          ),
                        ),
                      ),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: id.isEmpty
                                  ? null
                                  : () async {
                                      await _setScheduleOutcome(
                                        id,
                                        'conducted',
                                        remarks: 'Title Defended',
                                      );
                                    },
                              child: const Text('Mark Conducted'),
                            ),
                            TextButton(
                              onPressed: id.isEmpty
                                  ? null
                                  : () async {
                                      await _setScheduleOutcome(id, 'no-show');
                                    },
                              child: const Text('Mark No-Show'),
                            ),
                            IconButton(
                              tooltip: 'Edit Remarks',
                              icon: const Icon(Icons.edit),
                              onPressed: () async {
                                final ctl = TextEditingController(
                                  text: remarks,
                                );
                                final res = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('Edit Remarks'),
                                    content: TextField(
                                      controller: ctl,
                                      decoration: const InputDecoration(
                                        labelText: 'Remarks',
                                      ),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: const Text('Cancel'),
                                      ),
                                      ElevatedButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text('Save'),
                                      ),
                                    ],
                                  ),
                                );
                                if (res == true)
                                  await _setScheduleOutcome(
                                    id,
                                    outcome,
                                    remarks: ctl.text,
                                  );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDashboardView() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _usersStream,
      builder: (context, usersSnap) {
        if (usersSnap.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator());
        if (usersSnap.hasError)
          return Center(child: Text('Error: ${usersSnap.error}'));
        final users = usersSnap.data ?? <Map<String, dynamic>>[];

        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: _titlesStream,
          builder: (context, titlesSnap) {
            if (titlesSnap.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            if (titlesSnap.hasError)
              return Center(child: Text('Error: ${titlesSnap.error}'));
            final titles = titlesSnap.data ?? <Map<String, dynamic>>[];

            return StreamBuilder<List<Project>>(
              stream: _projectsStream,
              builder: (context, projSnap) {
                if (projSnap.connectionState == ConnectionState.waiting)
                  return const Center(child: CircularProgressIndicator());
                if (projSnap.hasError)
                  return Center(child: Text('Error: ${projSnap.error}'));
                final projects = projSnap.data ?? <Project>[];

                final int userCount = users.length;
                final int accepted = titles
                    .where(
                      (t) => (t['status'] ?? '')
                          .toString()
                          .toLowerCase()
                          .contains('approved'),
                    )
                    .length;
                final int rejected = titles
                    .where(
                      (t) => (t['status'] ?? '')
                          .toString()
                          .toLowerCase()
                          .contains('rejected'),
                    )
                    .length;

                final Map<String, int> advisees = {};
                for (var p in projects) {
                  final key = p.adviser.trim().isEmpty
                      ? 'Unassigned'
                      : p.adviser;
                  advisees[key] = (advisees[key] ?? 0) + 1;
                }

                final adviserEntries = advisees.entries.toList()
                  ..sort((a, b) => b.value.compareTo(a.value));

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(12.0),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 900),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Card(
                            elevation: 6,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'System Summary',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Users',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text('$userCount'),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Approved Titles',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text('$accepted'),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Rejected Titles',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text('$rejected'),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Card(
                            elevation: 4,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Advisee Count by Adviser',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  if (adviserEntries.isEmpty)
                                    const Text('No adviser data available'),
                                  ...adviserEntries.map(
                                    (e) => Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4.0,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(child: Text(e.key)),
                                          Text('${e.value}'),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final showSidebar = width >= 700;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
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
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: showSidebar
                  ? Row(
                      children: [
                        SizedBox(
                          width: 260,
                          child: Material(
                            color: Theme.of(context).canvasColor,
                            child: _buildSidebar(false),
                          ),
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(child: _buildContentArea()),
                      ],
                    )
                  : _buildContentArea(),
            ),
      floatingActionButton: _authorized
          ? FloatingActionButton(onPressed: () {}, child: const Icon(Icons.add))
          : null,
    );
  }
}
