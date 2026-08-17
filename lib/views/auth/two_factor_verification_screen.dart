import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/services/two_factor_service.dart';

class TwoFactorVerificationScreen extends ConsumerStatefulWidget {
  const TwoFactorVerificationScreen({
    super.key, 
    required this.secret,
    this.onVerified,
  });
  
  final String secret;
  final VoidCallback? onVerified;

  @override
  ConsumerState<TwoFactorVerificationScreen> createState() => _TwoFactorVerificationScreenState();
}

class _TwoFactorVerificationScreenState extends ConsumerState<TwoFactorVerificationScreen> {
  final TextEditingController _codeController = TextEditingController();
  final TwoFactorService _twoFactorService = TwoFactorService();
  String? _error;

  void _verify() {
    final code = _codeController.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Code must be 6 digits');
      return;
    }

    final isValid = _twoFactorService.verifyTotpCode(widget.secret, code);
    if (isValid) {
      if (widget.onVerified != null) {
        widget.onVerified!();
      } else {
        context.go('/chats');
      }
    } else {
      setState(() => _error = 'Incorrect verification code.');
    }
  }

  void _cancel() {
    ref.read(authNotifierProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Two-Step Verification'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _cancel,
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.security, size: 64, color: AppTheme.primaryColor),
            const SizedBox(height: 24),
            const Text(
              'Enter the 6-digit code from your authenticator app.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 32),
            TextField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, letterSpacing: 4),
              decoration: InputDecoration(
                hintText: '000000',
                errorText: _error,
              ),
              onChanged: (v) {
                if (v.length == 6) _verify();
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _verify,
              child: const Text('Verify'),
            ),
          ],
        ),
      ),
    );
  }
}
