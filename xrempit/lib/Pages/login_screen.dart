import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../Components/button_mng.dart';
import '../Components/smooth_motion.dart';
import '../Components/text_file_mng.dart';
import '../Components/xrempit_logo.dart';
import '../Theme/app_theme.dart';

class LoginScreen extends StatefulWidget {
  final Function()? onTap;
  const LoginScreen({super.key, required this.onTap});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController emailCtrl = TextEditingController();
  final TextEditingController passCtrl = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    emailCtrl.dispose();
    passCtrl.dispose();
    super.dispose();
  }

  Future<void> signUser() async {
    if (_isLoading) return;
    final email = emailCtrl.text.trim();
    final password = passCtrl.text.trim();
    if (email.isEmpty || password.isEmpty) {
      _showAuthError('Missing Credentials', 'Please enter your email and password.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      if (mounted) {
        setState(() => _isLoading = false);
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);

      if (e.code == 'user-not-found') {
        _showAuthError('Account Not Found', 'No account exists for this email.');
      } else if (e.code == 'wrong-password') {
        _showAuthError('Incorrect Password', 'Please check your password and try again.');
      } else {
        _showAuthError('Sign In Failed', 'Incorrect email or password.');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showAuthError('Sign In Failed', 'Unable to sign in right now. Please try again.');
    }
  }

  void _showAuthError(String title, String message) {
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 56, 24, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: SmoothEntrance(
                    child: Card(
                      child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const XRempitBrandMark(iconSize: 42, fontSize: 28),
                          const SizedBox(height: 10),
                          Text(
                            'Sign in to report sightings & view live alerts',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: statusColors.mutedText,
                            ),
                          ),
                          const SizedBox(height: 28),
                          TextFieldMng(
                            controller: emailCtrl,
                            hintText: 'Email',
                            obscureText: false,
                            prefixIcon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                          ),
                          const SizedBox(height: 14),
                          TextFieldMng(
                            controller: passCtrl,
                            hintText: 'Password',
                            obscureText: true,
                            prefixIcon: Icons.lock_outline,
                          ),
                          const SizedBox(height: 20),
                          ButtonMng(
                            onTap: signUser,
                            text: 'Sign In',
                            isLoading: _isLoading,
                          ),
                          const SizedBox(height: 18),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Text(
                                'Not a member?',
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
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: Text(
                                  'Register now',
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
            Positioned(
              top: 10,
              right: 12,
              child: Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: statusColors.cardBorder),
                ),
                child: const ThemeToggleButton(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
