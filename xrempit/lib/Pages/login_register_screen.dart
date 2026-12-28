import 'package:flutter/material.dart';

import '../Pages/login_screen.dart';
import '../Pages/signup_screen.dart';
//import 'package:xrempit/main.dart';



class LogOrRegScreen extends StatefulWidget {

  const LogOrRegScreen({super.key});

  @override
  State<LogOrRegScreen> createState() => _LogOrRegScreenState();

}

class _LogOrRegScreenState extends State<LogOrRegScreen> {
  
  // to toggle between login and register
  bool showLogin = true;
  
  void toggleScreens(){
    setState(() {
      showLogin = !showLogin;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.025),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: slide, child: child),
        );
      },
      child: showLogin
          ? LoginScreen(key: const ValueKey('login'), onTap: toggleScreens)
          : SignupScreen(key: const ValueKey('signup'), onTap: toggleScreens),
    );
  }
}