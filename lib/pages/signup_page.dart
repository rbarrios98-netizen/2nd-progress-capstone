import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/auth_notifier.dart';

class SignupPage extends ConsumerStatefulWidget {
  const SignupPage({Key? key}) : super(key: key);

  @override
  ConsumerState<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends ConsumerState<SignupPage> {
  final _usernameCtl = TextEditingController();
  final _emailCtl = TextEditingController();
  final _passCtl = TextEditingController();
  final _confirmCtl = TextEditingController();
  final _fullNameCtl = TextEditingController();

  // student fields
  final _studentIdCtl = TextEditingController();
  final _courseCtl = TextEditingController();
  final _yearLevelCtl = TextEditingController();

  // adviser fields
  final _employeeIdCtl = TextEditingController();
  final _departmentCtl = TextEditingController();

  String _role = 'student';
  bool _loading = false;

  @override
  void dispose() {
    _usernameCtl.dispose();
    _emailCtl.dispose();
    _passCtl.dispose();
    _confirmCtl.dispose();
    _fullNameCtl.dispose();
    _studentIdCtl.dispose();
    _courseCtl.dispose();
    _yearLevelCtl.dispose();
    _employeeIdCtl.dispose();
    _departmentCtl.dispose();
    super.dispose();
  }

  Future<void> _doSignup() async {
    final username = _usernameCtl.text.trim();
    final email = _emailCtl.text.trim();
    final password = _passCtl.text;
    final confirm = _confirmCtl.text;

    if (password != confirm) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Passwords do not match')));
      return;
    }

    if (email.isEmpty || password.length < 6) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Email required; password >= 6 chars')),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      final Map<String, dynamic> userData = {
        'role': _role,
        'email': email,
        'username': username,
        'fullName': _fullNameCtl.text.trim(),
      };

      if (_role == 'student') {
        userData['studentId'] = _studentIdCtl.text.trim();
        userData['course'] = _courseCtl.text.trim();
        userData['yearLevel'] = _yearLevelCtl.text.trim();
      } else {
        userData['employeeId'] = _employeeIdCtl.text.trim();
        userData['department'] = _departmentCtl.text.trim();
      }

      final ok = await ref
          .read(authNotifierProvider.notifier)
          .register(userData, password);
      if (!ok) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Signup failed')));
        return;
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Registration submitted — awaiting approval'),
        ),
      );
      Navigator.pushReplacementNamed(context, '/login');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Signup error: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign Up')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                const Text(
                  'Create an account',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _fullNameCtl,
                  decoration: const InputDecoration(
                    labelText: 'Full name',
                    prefixIcon: Icon(Icons.person),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _usernameCtl,
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _emailCtl,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.email),
                  ),
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 8),
                if (_role == 'student') ...[
                  TextField(
                    controller: _studentIdCtl,
                    decoration: const InputDecoration(labelText: 'Student ID'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _courseCtl,
                    decoration: const InputDecoration(labelText: 'Course'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _yearLevelCtl,
                    decoration: const InputDecoration(labelText: 'Year Level'),
                  ),
                ] else ...[
                  TextField(
                    controller: _employeeIdCtl,
                    decoration: const InputDecoration(labelText: 'Employee ID'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _departmentCtl,
                    decoration: const InputDecoration(labelText: 'Department'),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: _passCtl,
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    prefixIcon: Icon(Icons.lock),
                  ),
                  obscureText: true,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _confirmCtl,
                  decoration: const InputDecoration(
                    labelText: 'Confirm Password',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                  obscureText: true,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _role,
                  items: const [
                    DropdownMenuItem(value: 'student', child: Text('Student')),
                    DropdownMenuItem(value: 'adviser', child: Text('Adviser')),
                  ],
                  onChanged: (v) => setState(() => _role = v ?? 'student'),
                  decoration: const InputDecoration(labelText: 'Role'),
                ),
                const SizedBox(height: 16),
                _loading
                    ? const Center(child: CircularProgressIndicator())
                    : SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _doSignup,
                          child: const Text('Sign Up'),
                        ),
                      ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () =>
                      Navigator.pushReplacementNamed(context, '/login'),
                  child: const Text('Have an account? Login'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
