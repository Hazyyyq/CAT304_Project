import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../Components/button_mng.dart';
import '../Components/smooth_motion.dart';
import '../Components/text_file_mng.dart';
import '../Components/xrempit_logo.dart';
import '../Models/user_role.dart';
import '../Services/firestore_service.dart';
import '../Theme/app_theme.dart';

class SignupScreen extends StatefulWidget {
  final Function()? onTap;
  const SignupScreen({super.key, required this.onTap});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final TextEditingController nameCtrl = TextEditingController();
  final TextEditingController emailCtrl = TextEditingController();
  final TextEditingController passCtrl = TextEditingController();
  final TextEditingController confirmPassCtrl = TextEditingController();
  final TextEditingController badgeCtrl = TextEditingController();
  final TextEditingController stationCtrl = TextEditingController();
  final TextEditingController officerCodeCtrl = TextEditingController();

  bool isLoading = false;
  bool isPoliceSignup = false;

  @override
  void dispose() {
    nameCtrl.dispose();
    emailCtrl.dispose();
    passCtrl.dispose();
    confirmPassCtrl.dispose();
    badgeCtrl.dispose();
    stationCtrl.dispose();
    officerCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> regUser() async {
    if (isLoading) return;
    final String name = nameCtrl.text.trim();
    final String email = emailCtrl.text.trim();
    final String password = passCtrl.text.trim();
    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      _showErrorDialog('Please fill in your name, email, and password.');
      return;
    }

    final Map<String, dynamic> profilePayload;
    try {
      profilePayload = buildSignupUserPayload(
        name: name,
        email: email,
        isPoliceSignup: isPoliceSignup,
        badgeNumber: badgeCtrl.text,
        station: stationCtrl.text,
        verificationCode: officerCodeCtrl.text,
      );
    } on ArgumentError catch (e) {
      _showErrorDialog(e.message?.toString() ?? 'Invalid officer details.');
      return;
    }

    setState(() => isLoading = true);

    User? createdUser;
    try {
      if (passCtrl.text != confirmPassCtrl.text) {
        throw FirebaseAuthException(code: 'password-not-matched');
      }

      final UserCredential userCredential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      createdUser = userCredential.user;
      if (createdUser == null) {
        throw StateError('Failed to create user session.');
      }

      await firestoreDb.collection('users').doc(createdUser.uid).set({
        ...profilePayload,
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      setState(() => isLoading = false);
      _showSuccessDialog();
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      if (e.code == 'password-not-matched') {
        _showErrorDialog('Passwords do not match.');
      } else if (e.code == 'email-already-in-use') {
        _showErrorDialog('This email is already registered.');
      } else if (e.code == 'invalid-email') {
        _showErrorDialog('Please enter a valid email address.');
      } else if (e.code == 'weak-password') {
        _showErrorDialog('Password is too weak (minimum 6 characters).');
      } else {
        _showErrorDialog('Registration failed: ${e.code}');
      }
    } catch (e) {
      debugPrint('Signup Firestore error: $e');
      if (createdUser != null) {
        try {
          await createdUser.delete();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => isLoading = false);
      _showErrorDialog('Something went wrong: $e');
    }
  }

  void _showErrorDialog(String message) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Registration Error'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showSuccessDialog() {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Account Created'),
        content: const Text('Your XRempit account is ready.'),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Account'),
        actions: const [
          ThemeToggleButton(color: Color(0xFFF8FAFC)),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SmoothEntrance(
              child: Card(
                child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const XRempitBrandMark(iconSize: 36, fontSize: 24),
                    const SizedBox(height: 24),
                    TextFieldMng(
                      controller: nameCtrl,
                      obscureText: false,
                      hintText: 'Full Name',
                      prefixIcon: Icons.person_outline,
                    ),
                    const SizedBox(height: 14),
                    TextFieldMng(
                      controller: emailCtrl,
                      obscureText: false,
                      hintText: 'Email',
                      prefixIcon: Icons.email_outlined,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 14),
                    TextFieldMng(
                      controller: passCtrl,
                      obscureText: true,
                      hintText: 'Password',
                      prefixIcon: Icons.lock_outline,
                    ),
                    const SizedBox(height: 14),
                    TextFieldMng(
                      controller: confirmPassCtrl,
                      obscureText: true,
                      hintText: 'Confirm Password',
                      prefixIcon: Icons.lock_reset_outlined,
                    ),
                    const SizedBox(height: 12),
                    Material(
                      color: statusColors.inputFill,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: statusColors.cardBorder),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                        ),
                        title: const Text(
                          'Register as Police Officer',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        value: isPoliceSignup,
                        onChanged: isLoading
                            ? null
                            : (value) {
                                setState(() => isPoliceSignup = value);
                              },
                      ),
                    ),
                    if (isPoliceSignup) ...[
                      const SizedBox(height: 8),
                      TextFieldMng(
                        controller: badgeCtrl,
                        obscureText: false,
                        hintText: 'Badge Number',
                        prefixIcon: Icons.badge_outlined,
                      ),
                      const SizedBox(height: 14),
                      TextFieldMng(
                        controller: stationCtrl,
                        obscureText: false,
                        hintText: 'Police Station / Unit',
                        prefixIcon: Icons.local_police_outlined,
                      ),
                      const SizedBox(height: 14),
                      TextFieldMng(
                        controller: officerCodeCtrl,
                        obscureText: true,
                        hintText: 'Officer Verification Code',
                        prefixIcon: Icons.verified_user_outlined,
                      ),
                    ],
                    const SizedBox(height: 22),
                    ButtonMng(
                      onTap: regUser,
                      text: 'Sign Up',
                      isLoading: isLoading,
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Already a member?',
                          style: TextStyle(color: statusColors.mutedText),
                        ),
                        TextButton(
                          onPressed: widget.onTap,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            minimumSize: const Size(0, 36),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            'Login now',
                            style: TextStyle(
                              color: theme.colorScheme.secondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
