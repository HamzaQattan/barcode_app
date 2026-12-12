import 'package:flutter/material.dart';

class SignOutButton extends StatefulWidget {
  const SignOutButton({super.key, required this.onSignOut});

  final Future<void> Function() onSignOut;

  @override
  State<SignOutButton> createState() => _SignOutButtonState();
}

class _SignOutButtonState extends State<SignOutButton> {
  bool _signingOut = false;

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      await widget.onSignOut();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر تسجيل الخروج. حاول مرة أخرى.')),
      );
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: colors.error),
      onPressed: _signingOut ? null : _signOut,
      icon: const Icon(Icons.logout_rounded, size: 19),
      label: const Text('تسجيل الخروج'),
    );
  }
}
