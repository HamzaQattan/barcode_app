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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: colors.onSurfaceVariant,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        textStyle: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 14.5,
        ),
      ),
      onPressed: _signingOut ? null : _signOut,
      child: const Text('تسجيل الخروج'),
    );
  }
}
