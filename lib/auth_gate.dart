import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.hasError) return const _AuthErrorScreen();
        if (snapshot.connectionState == ConnectionState.waiting && auth.currentSession == null) {
          return const Scaffold(backgroundColor: Colors.black, body: Center(child: CircularProgressIndicator()));
        }
        return auth.currentSession != null ? child : const AuthScreen();
      },
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool creating = false, busy = false, obscure = true;
  SupabaseClient get client => Supabase.instance.client;

  void message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value), behavior: SnackBarBehavior.floating));
  }

  Future<void> submit() async {
    final address = email.text.trim();
    if (!address.contains('@') || password.text.length < 6) {
      message('Valid email aur kam se kam 6-character password enter karo.');
      return;
    }
    setState(() => busy = true);
    try {
      if (creating) {
        final result = await client.auth.signUp(email: address, password: password.text);
        if (result.session == null) message('Account ban gaya. Email confirmation link check karo.');
      } else {
        await client.auth.signInWithPassword(email: address, password: password.text);
      }
    } on AuthException catch (e) {
      message(e.message);
    } catch (_) {
      message('Sign-in nahi ho paya. Internet connection check karo.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> google() async {
    setState(() => busy = true);
    try {
      final launched = await client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'io.supabase.antiblocker://login-callback',
      );
      if (!launched) message('Google sign-in launch nahi ho paya.');
    } on AuthException catch (e) {
      message(e.message);
    } catch (_) {
      message('Google sign-in abhi configure nahi hua hai.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() { email.dispose(); password.dispose(); super.dispose(); }

  InputDecoration fieldDecoration(String label, IconData icon) => InputDecoration(
    labelText: label, labelStyle: const TextStyle(color: Color(0xFF9AA3B2)),
    prefixIcon: Icon(icon, color: const Color(0xFF9AA3B2)),
    filled: true, fillColor: const Color(0xFF111722),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: Color(0xFF252D3A))),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: Color(0xFF7560E8))),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(26),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Icon(Icons.shield_rounded, color: Color(0xFF55CFFF), size: 62),
          const SizedBox(height: 16),
          const Text('ANTIBLOCKER', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 22, letterSpacing: 3, fontWeight: FontWeight.w900)),
          const SizedBox(height: 22),
          Text(creating ? 'Create your account' : 'Welcome back', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          const Text('Your focus space, your rules.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF9AA3B2), fontSize: 13)),
          const SizedBox(height: 30),
          TextField(controller: email, keyboardType: TextInputType.emailAddress, style: const TextStyle(color: Colors.white), decoration: fieldDecoration('Email address', Icons.email_outlined)),
          const SizedBox(height: 14),
          TextField(controller: password, obscureText: obscure, style: const TextStyle(color: Colors.white), decoration: fieldDecoration('Password', Icons.lock_outline).copyWith(
            suffixIcon: IconButton(onPressed: () => setState(() => obscure = !obscure), icon: Icon(obscure ? Icons.visibility : Icons.visibility_off, color: Colors.white54)))),
          const SizedBox(height: 20),
          SizedBox(height: 52, child: FilledButton(
            onPressed: busy ? null : submit,
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF7560E8), foregroundColor: Colors.white),
            child: busy ? const SizedBox(width: 21, height: 21, child: CircularProgressIndicator(strokeWidth: 2)) : Text(creating ? 'Create account' : 'Sign in', style: const TextStyle(fontWeight: FontWeight.w800)))),
          const SizedBox(height: 16),
          const Row(children: [
            Expanded(child: Divider(color: Color(0xFF30343D))),
            Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('OR', style: TextStyle(color: Color(0xFF858D9B), fontSize: 11))),
            Expanded(child: Divider(color: Color(0xFF30343D))),
          ]),
          const SizedBox(height: 16),
          OutlinedButton.icon(onPressed: busy ? null : google, icon: const Icon(Icons.g_mobiledata_rounded, size: 27),
            label: const Text('Continue with Google'),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Color(0xFF343B49)), minimumSize: const Size.fromHeight(50))),
          const SizedBox(height: 22),
          TextButton(onPressed: busy ? null : () => setState(() => creating = !creating),
            child: Text(creating ? 'Already have an account? Sign in' : 'New here? Create an account', style: const TextStyle(color: Color(0xFFB8AEFF), fontWeight: FontWeight.w700))),
        ],
      )),
    ))),
  );
}

class _AuthErrorScreen extends StatelessWidget {
  const _AuthErrorScreen();
  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: Colors.black,
    body: Center(child: Text('Could not restore account session.', style: TextStyle(color: Colors.white))),
  );
}
