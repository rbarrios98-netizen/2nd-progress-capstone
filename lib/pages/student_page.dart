import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher_string.dart';
import '../core/providers.dart';
import '../models/project.dart';
import '../core/auth_notifier.dart';

class StudentPage extends ConsumerStatefulWidget {
  const StudentPage({super.key});

  @override
  ConsumerState<StudentPage> createState() => _StudentPageState();
}

class _StudentPageState extends ConsumerState<StudentPage> {
  late Future<List<Project>> _projectsFuture;
  late Future<List<Map<String, dynamic>>> _proposalsFuture;
  Stream<List<Map<String, dynamic>>>? _filesStream;
  Stream<List<Map<String, dynamic>>>? _schedulesStream;
  String? _role;
  String? _username;
  bool _loadingAccess = true;

  final TextEditingController _title1Ctl = TextEditingController();
  final TextEditingController _title2Ctl = TextEditingController();
  final TextEditingController _title3Ctl = TextEditingController();

  bool _submitting = false;
  int _selectedIndex = 0;
  String? _selectedProjectId;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final authSvc = ref.read(authServiceProvider);
    final token = await authSvc.getToken();
    if (token == null) {
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/login');
      return;
    }

    final r = await authSvc.getRole();
    final u = await authSvc.getUsername();
    final uid = authSvc.getCurrentUserId();

    setState(() {
      _role = r;
      _username = u;
      _projectsFuture = ref
          .read(apiServiceProvider)
          .fetchProjects(studentId: uid);
      _proposalsFuture = ref
          .read(apiServiceProvider)
          .fetchTitleProposals(studentId: uid);
      _schedulesStream = ref
          .read(apiServiceProvider)
          .streamSchedules(student: uid);
      _filesStream = ref
          .read(apiServiceProvider)
          .streamProjectFiles(studentId: uid);
      _loadingAccess = false;
    });
  }

  @override
  void dispose() {
    _title1Ctl.dispose();
    _title2Ctl.dispose();
    _title3Ctl.dispose();
    super.dispose();
  }

  Widget _buildAnalyticsCard(String label, String value) {
    return SizedBox(
      width: 160,
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndUploadFile({String? chapter}) async {
    final authState = ref.read(authNotifierProvider);
    final uid =
        authState.uid ?? ref.read(authServiceProvider).getCurrentUserId();
    if (uid == null) return;
    if (_selectedProjectId == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Select a project first')));
      return;
    }

    try {
      final result = await FilePicker.platform.pickFiles(withData: true);
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      final data = file.bytes;
      final name = file.name;
      if (data == null) throw Exception('No file bytes');

      final ts = DateTime.now().millisecondsSinceEpoch;
      final path = 'project_files/${_selectedProjectId!}/${ts}_$name';

      final url = await ref
          .read(storageServiceProvider)
          .uploadBytes(data, path);

      final meta = {
        'projectId': _selectedProjectId,
        'studentId': uid,
        'fileName': name,
        'fileUrl': url,
        'version': 1,
        'status': 'Pending Review',
        'uploadedAt': FieldValue.serverTimestamp(),
      };
      if (chapter != null) meta['chapter'] = chapter;

      await ref.read(apiServiceProvider).addProjectFileMetadata(meta);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('File uploaded')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Upload failed: $e')));
    }
  }

  Future<void> _submitTitles() async {
    final t1 = _title1Ctl.text.trim();
    final t2 = _title2Ctl.text.trim();
    final t3 = _title3Ctl.text.trim();
    if (t1.isEmpty || t2.isEmpty || t3.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter all three titles')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final uid =
          ref.read(authNotifierProvider).uid ??
          ref.read(authServiceProvider).getCurrentUserId();
      if (uid == null) throw Exception('Missing user id');
      await ref
          .read(apiServiceProvider)
          .createTitleProposal(
            studentId: uid,
            title1: t1,
            title2: t2,
            title3: t3,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Titles submitted')));
      _title1Ctl.clear();
      _title2Ctl.clear();
      _title3Ctl.clear();
      setState(() => _selectedIndex = 2);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Submit failed: $e')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _submitCard() {
    return Padding(
      padding: const EdgeInsets.all(12.0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Submit Three Title Proposals',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _title1Ctl,
                decoration: const InputDecoration(labelText: 'Title 1'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _title2Ctl,
                decoration: const InputDecoration(labelText: 'Title 2'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _title3Ctl,
                decoration: const InputDecoration(labelText: 'Title 3'),
              ),
              const SizedBox(height: 12),
              _submitting
                  ? const Center(child: CircularProgressIndicator())
                  : ElevatedButton(
                      onPressed: _submitTitles,
                      child: const Text('Submit Titles'),
                    ),
            ],
          ),
        ),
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
          leading: const Icon(Icons.dashboard),
          title: const Text('Dashboard'),
          selected: _selectedIndex == 0,
          onTap: () {
            setState(() => _selectedIndex = 0);
            if (isInDrawer) Navigator.pop(context);
          },
        ),
        ListTile(
          leading: const Icon(Icons.upload_file),
          title: const Text('Submit Titles'),
          selected: _selectedIndex == 1,
          onTap: () {
            setState(() => _selectedIndex = 1);
            if (isInDrawer) Navigator.pop(context);
          },
        ),
        ListTile(
          leading: const Icon(Icons.view_list),
          title: const Text('View Titles'),
          selected: _selectedIndex == 2,
          onTap: () {
            setState(() => _selectedIndex = 2);
            if (isInDrawer) Navigator.pop(context);
          },
        ),
        ListTile(
          leading: const Icon(Icons.schedule),
          title: const Text('Schedules'),
          selected: _selectedIndex == 3,
          onTap: () {
            setState(() => _selectedIndex = 3);
            if (isInDrawer) Navigator.pop(context);
          },
        ),
        ListTile(
          leading: const Icon(Icons.folder),
          title: const Text('Project Files'),
          selected: _selectedIndex == 4,
          onTap: () {
            setState(() => _selectedIndex = 4);
            if (isInDrawer) Navigator.pop(context);
          },
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Text(
            'My Projects',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Theme.of(context).textTheme.bodyMedium?.color,
            ),
          ),
        ),
        FutureBuilder<List<Project>>(
          future: _projectsFuture,
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting)
              return const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.0),
                child: LinearProgressIndicator(),
              );
            final projects = snap.data ?? [];
            if (projects.isEmpty)
              return const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.0),
                child: Text('No projects assigned yet'),
              );
            return Column(
              children: projects
                  .map(
                    (p) => ListTile(
                      leading: const Icon(Icons.work_outline),
                      title: Text(
                        p.approvedTitle.isNotEmpty ? p.approvedTitle : p.title,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        'Adviser: ${p.adviser.isNotEmpty ? p.adviser : 'Unassigned'} • ${p.status}',
                      ),
                      onTap: () {
                        setState(() {
                          _selectedProjectId = p.id;
                          _selectedIndex = 4;
                        });
                        if (isInDrawer) Navigator.pop(context);
                      },
                    ),
                  )
                  .toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _buildContentArea() {
    switch (_selectedIndex) {
      case 0:
        return FutureBuilder<List<Project>>(
          future: _projectsFuture,
          builder: (ctx, projSnap) {
            if (projSnap.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            final projects = projSnap.data ?? [];

            return FutureBuilder<List<Map<String, dynamic>>>(
              future: _proposalsFuture,
              builder: (ctx2, propSnap) {
                if (propSnap.connectionState == ConnectionState.waiting)
                  return const Center(child: CircularProgressIndicator());
                final proposals = propSnap.data ?? [];

                return StreamBuilder<List<Map<String, dynamic>>>(
                  stream: _schedulesStream,
                  builder: (ctx3, schedSnap) {
                    if (schedSnap.connectionState == ConnectionState.waiting)
                      return const Center(child: CircularProgressIndicator());
                    final schedules = schedSnap.data ?? [];

                    return StreamBuilder<List<Map<String, dynamic>>>(
                      stream: _filesStream,
                      builder: (ctx4, filesSnap) {
                        if (filesSnap.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final files = filesSnap.data ?? [];
                        final approvedProposals = proposals
                            .where(
                              (p) => (p['status'] ?? '')
                                  .toString()
                                  .toLowerCase()
                                  .contains('approved'),
                            )
                            .length;
                        final pendingProposals = proposals
                            .where(
                              (p) => (p['status'] ?? '')
                                  .toString()
                                  .toLowerCase()
                                  .contains('pending'),
                            )
                            .length;

                        return SingleChildScrollView(
                          padding: const EdgeInsets.all(12.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'My Dashboard',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: [
                                  _buildAnalyticsCard(
                                    'Projects Assigned',
                                    projects.length.toString(),
                                  ),
                                  _buildAnalyticsCard(
                                    'Proposals Submitted',
                                    proposals.length.toString(),
                                  ),
                                  _buildAnalyticsCard(
                                    'Approved Proposals',
                                    approvedProposals.toString(),
                                  ),
                                  _buildAnalyticsCard(
                                    'Pending Proposals',
                                    pendingProposals.toString(),
                                  ),
                                  _buildAnalyticsCard(
                                    'Schedules',
                                    schedules.length.toString(),
                                  ),
                                  _buildAnalyticsCard(
                                    'Uploaded Files',
                                    files.length.toString(),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(16.0),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Quick Summary',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'You have ${projects.length} project(s) assigned.',
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'You submitted ${proposals.length} title proposal(s).',
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'You have ${schedules.length} scheduled defense(s).',
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'You uploaded ${files.length} file(s).',
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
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
      case 1:
        return ListView(children: [_submitCard()]);
      case 2:
        return FutureBuilder<List<Map<String, dynamic>>>(
          future: _proposalsFuture,
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            final proposals = snap.data ?? [];
            if (proposals.isEmpty)
              return const Center(child: Text('No proposals'));
            return ListView.builder(
              itemCount: proposals.length,
              itemBuilder: (c, i) {
                final p = proposals[i];
                final submitted = p['submittedAt'];
                String submittedStr = '';
                try {
                  if (submitted is Timestamp)
                    submittedStr = DateFormat(
                      'yyyy-MM-dd – hh:mm a',
                    ).format(submitted.toDate().toLocal());
                } catch (_) {}
                return Card(
                  child: ListTile(
                    title: Text(
                      '${p['title1'] ?? ''}\n${p['title2'] ?? ''}\n${p['title3'] ?? ''}',
                    ),
                    subtitle: Text(
                      'Status: ${p['status'] ?? ''}\nSubmitted: $submittedStr',
                    ),
                    isThreeLine: true,
                  ),
                );
              },
            );
          },
        );
      case 3:
        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: _schedulesStream,
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            final schedules = snap.data ?? [];
            if (schedules.isEmpty)
              return const Center(child: Text('No schedules'));
            return ListView(
              children: schedules.map((s) {
                final scheduledAt = s['scheduledAt'];
                String when = 'TBD';
                try {
                  if (scheduledAt is Timestamp)
                    when = DateFormat(
                      'yyyy-MM-dd – hh:mm a',
                    ).format(scheduledAt.toDate().toLocal());
                } catch (_) {}
                return Card(
                  child: ListTile(
                    title: Text(when),
                    subtitle: Text(
                      '${s['location'] ?? ''} • ${s['purpose'] ?? ''}\nRemarks: ${s['remarks'] ?? s['notes'] ?? ''}',
                    ),
                  ),
                );
              }).toList(),
            );
          },
        );
      case 4:
        return FutureBuilder<List<Project>>(
          future: _projectsFuture,
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            final projects = snap.data ?? [];
            if (projects.isEmpty)
              return const Center(child: Text('No project assigned yet'));
            final project = projects.firstWhere(
              (p) => p.id == _selectedProjectId,
              orElse: () => projects.first,
            );

            return Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Title: ${project.title}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Adviser: ${project.adviser.isNotEmpty ? project.adviser : 'Unassigned'}',
                          ),
                          const SizedBox(height: 8),
                          Text('Status: ${project.status}'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: StreamBuilder<List<Map<String, dynamic>>>(
                      stream: _filesStream,
                      builder: (ctx, fsnap) {
                        if (fsnap.connectionState == ConnectionState.waiting)
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        final files = fsnap.data ?? [];

                        bool isFileInChapter(Map f, int n) {
                          final chap = (f['chapter'] ?? '')
                              .toString()
                              .toLowerCase();
                          if (chap.contains('chapter') &&
                              chap.contains(n.toString()))
                            return true;
                          final name = (f['fileName'] ?? '')
                              .toString()
                              .toLowerCase();
                          if (name.contains('chapter $n') ||
                              name.contains('chapter$n') ||
                              name.contains('ch $n'))
                            return true;
                          return false;
                        }

                        bool isChapterApproved(int n) {
                          final chFiles = files.where(
                            (f) => isFileInChapter(f, n),
                          );
                          for (var f in chFiles) {
                            final st = (f['status'] ?? '')
                                .toString()
                                .toLowerCase();
                            if (st.contains('approved') ||
                                st.contains('accepted'))
                              return true;
                          }
                          return false;
                        }

                        final approvedCount = List.generate(
                          5,
                          (i) => isChapterApproved(i + 1) ? 1 : 0,
                        ).fold(0, (a, b) => a + b);

                        final List<Widget> chapterWidgets = [];
                        for (var i = 1; i <= 5; i++) {
                          final chFiles = files
                              .where((f) => isFileInChapter(f, i))
                              .toList();
                          final approved = isChapterApproved(i);
                          final prevApproved = (i == 1)
                              ? true
                              : isChapterApproved(i - 1);

                          chapterWidgets.add(
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12.0),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Chapter $i',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        if (approved)
                                          Chip(
                                            label: const Text('Approved'),
                                            backgroundColor:
                                                Colors.green.shade100,
                                          )
                                        else
                                          const SizedBox.shrink(),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    if (prevApproved)
                                      Row(
                                        children: [
                                          ElevatedButton.icon(
                                            onPressed: () => _pickAndUploadFile(
                                              chapter: 'Chapter $i',
                                            ),
                                            icon: const Icon(Icons.upload_file),
                                            label: const Text('Upload'),
                                          ),
                                          const SizedBox(width: 8),
                                          TextButton(
                                            onPressed: () {
                                              showDialog(
                                                context: context,
                                                builder: (ctx) => AlertDialog(
                                                  title: Text(
                                                    'Chapter $i Files',
                                                  ),
                                                  content: SizedBox(
                                                    width: 500,
                                                    child: SingleChildScrollView(
                                                      child: Column(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children:
                                                            chFiles.isEmpty
                                                            ? [
                                                                const Text(
                                                                  'No files',
                                                                ),
                                                              ]
                                                            : chFiles.map<
                                                                Widget
                                                              >((f) {
                                                                final name =
                                                                    f['fileName'] ??
                                                                    '';
                                                                final url =
                                                                    f['fileUrl'] ??
                                                                    '';
                                                                final status =
                                                                    f['status'] ??
                                                                    '';
                                                                return ListTile(
                                                                  title: Text(
                                                                    name.toString(),
                                                                  ),
                                                                  subtitle: Text(
                                                                    'Status: $status',
                                                                  ),
                                                                  trailing: Row(
                                                                    mainAxisSize:
                                                                        MainAxisSize
                                                                            .min,
                                                                    children: [
                                                                      IconButton(
                                                                        icon: const Icon(
                                                                          Icons
                                                                              .open_in_new,
                                                                        ),
                                                                        onPressed:
                                                                            url !=
                                                                                    null &&
                                                                                url.toString().isNotEmpty
                                                                            ? () => launchUrlString(
                                                                                url.toString(),
                                                                              )
                                                                            : null,
                                                                      ),
                                                                      IconButton(
                                                                        icon: const Icon(
                                                                          Icons
                                                                              .comment,
                                                                        ),
                                                                        onPressed: () => _showFileReviews(
                                                                          f['id']?.toString() ??
                                                                              '',
                                                                        ),
                                                                      ),
                                                                    ],
                                                                  ),
                                                                );
                                                              }).toList(),
                                                      ),
                                                    ),
                                                  ),
                                                  actions: [
                                                    TextButton(
                                                      onPressed: () =>
                                                          Navigator.pop(ctx),
                                                      child: const Text(
                                                        'Close',
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              );
                                            },
                                            child: const Text('View Files'),
                                          ),
                                        ],
                                      )
                                    else
                                      const Text(
                                        'Locked until previous chapter is approved',
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }

                        return SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('Progress: $approvedCount / 5'),
                              const SizedBox(height: 12),
                              ...chapterWidgets,
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Future<void> _showFileReviews(String fileId) async {
    try {
      final reviews = await ref
          .read(apiServiceProvider)
          .fetchFileReviews(fileId);
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('File Reviews'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: reviews.map<Widget>((r) {
                  final adviser = r['adviser'] ?? r['adviserId'] ?? '';
                  final decision = r['decision'] ?? '';
                  final comments = r['comments'] ?? '';
                  return ListTile(
                    title: Text(adviser.toString()),
                    subtitle: Text('$decision\n$comments'),
                  );
                }).toList(),
              ),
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
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to load reviews: $e')));
    }
  }

  Future<void> _refreshAll() async {
    final uid =
        ref.read(authNotifierProvider).uid ??
        ref.read(authServiceProvider).getCurrentUserId();
    setState(() {
      _projectsFuture = ref
          .read(apiServiceProvider)
          .fetchProjects(studentId: uid);
      if (_role == 'admin') {
        _proposalsFuture = ref.read(apiServiceProvider).fetchTitleProposals();
      } else {
        _proposalsFuture = ref
            .read(apiServiceProvider)
            .fetchTitleProposals(studentId: uid);
      }
      _schedulesStream = ref
          .read(apiServiceProvider)
          .streamSchedules(student: uid);
      _filesStream = ref
          .read(apiServiceProvider)
          .streamProjectFiles(studentId: uid);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingAccess) {
      return Scaffold(
        appBar: AppBar(title: const Text('Student Dashboard')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => _refreshAll(),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              final authSvc = ref.read(authServiceProvider);
              await authSvc.logout();
              if (!mounted) return;
              Navigator.pushReplacementNamed(context, '/');
            },
          ),
        ],
      ),
      drawer: Drawer(child: _buildSidebar(true)),
      body: Row(
        children: [
          SizedBox(width: 280, child: _buildSidebar(false)),
          const VerticalDivider(width: 1),
          Expanded(child: _buildContentArea()),
        ],
      ),
    );
  }
}
