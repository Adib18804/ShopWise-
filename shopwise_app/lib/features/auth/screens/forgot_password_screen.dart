import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/shopwise_palette.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/language_provider.dart';
import '../widgets/auth_button.dart';
import '../widgets/auth_text_field.dart';

/// Forgot-password screen.
///
/// Calls [AuthNotifier.sendPasswordReset] with the submitted email.
/// Always shows the same success message regardless of whether the email is
/// registered — this prevents account enumeration.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();

  /// True once the Firebase call succeeds; flips the UI to the success view.
  bool _sent = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final email = _emailController.text.trim();
    await ref.read(authProvider.notifier).sendPasswordReset(email);

    if (!mounted) return;

    // Check whether a provider-level error was set (e.g. Google-only account).
    // For all other outcomes — including "email not found" — we show the same
    // generic success message so attackers cannot enumerate registered emails.
    final providerError = ref.read(authProvider).passwordResetError;

    if (providerError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(providerError),
          backgroundColor: context.shopColors.error,
        ),
      );
      ref.read(authProvider.notifier).clearPasswordResetError();
      return;
    }

    setState(() {
      _sent = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final isLoading = authState.isPasswordResetLoading;
    final isBn = ref.watch(languageProvider).language == AppLanguage.bn;

    return Scaffold(
      backgroundColor: context.shopColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: context.shopColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: _sent
              ? _SuccessView(
                  email: _emailController.text.trim(),
                  isBn: isBn,
                )
              : _FormView(
                  formKey: _formKey,
                  emailController: _emailController,
                  isLoading: isLoading,
                  isBn: isBn,
                  onSubmit: _submit,
                ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Form view — shown before the email is sent
// ---------------------------------------------------------------------------

class _FormView extends StatelessWidget {
  const _FormView({
    required this.formKey,
    required this.emailController,
    required this.isLoading,
    required this.isBn,
    required this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController emailController;
  final bool isLoading;
  final bool isBn;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) => Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Icon
            Center(
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: context.shopColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.lock_reset_rounded,
                  size: 42,
                  color: context.shopColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 28),

            // Title
            Text(
              isBn ? 'পাসওয়ার্ড রিসেট করুন' : 'Reset Password',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: context.shopColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              isBn
                  ? 'আপনার নিবন্ধিত ইমেইল ঠিকানা লিখুন। '
                      'যদি ঐ ইমেইলে অ্যাকাউন্ট থাকে, একটি রিসেট লিংক পাঠানো হবে।'
                  : 'Enter your registered email address. '
                      'If an account exists for that email, a reset link will be sent.',
              style: TextStyle(
                fontSize: 15,
                color: context.shopColors.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 36),

            // Email field
            AuthTextField(
              controller: emailController,
              label: isBn ? 'ইমেইল ঠিকানা' : 'Email Address',
              hint: isBn ? 'আপনার ইমেইল লিখুন' : 'Enter your email',
              keyboardType: TextInputType.emailAddress,
              prefixIcon: const Icon(Icons.email_outlined),
              enabled: !isLoading,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return isBn
                      ? 'ইমেইল ঠিকানা প্রয়োজন'
                      : 'Email address is required';
                }
                // Basic email format check
                final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
                if (!emailRegex.hasMatch(value.trim())) {
                  return isBn
                      ? 'সঠিক ইমেইল ঠিকানা লিখুন'
                      : 'Enter a valid email address';
                }
                return null;
              },
            ),
            const SizedBox(height: 28),

            // Submit button
            AuthButton(
              text: isBn ? 'রিসেট লিংক পাঠান' : 'Send Reset Link',
              onPressed: onSubmit,
              isLoading: isLoading,
            ),
          ],
        ),
      );

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(
      DiagnosticsProperty<GlobalKey<FormState>>('formKey', formKey),
    );
    properties.add(
      DiagnosticsProperty<TextEditingController>(
        'emailController',
        emailController,
      ),
    );
    properties.add(DiagnosticsProperty<bool>('isLoading', isLoading));
    properties.add(
      ObjectFlagProperty<VoidCallback>.has('onSubmit', onSubmit),
    );
  }
}

// ---------------------------------------------------------------------------
// Success view — shown after the email is dispatched
// ---------------------------------------------------------------------------

class _SuccessView extends StatelessWidget {
  const _SuccessView({required this.email, required this.isBn});
  final String email;
  final bool isBn;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          const SizedBox(height: 20),
          Center(
            child: Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: context.shopColors.success.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.mark_email_read_rounded,
                size: 48,
                color: context.shopColors.success,
              ),
            ),
          ),
          const SizedBox(height: 28),
          Text(
            isBn ? 'ইমেইল পাঠানো হয়েছে' : 'Email Sent',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: context.shopColors.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isBn
                ? 'যদি $email ঠিকানায় কোনো অ্যাকাউন্ট থাকে, '
                    'তাহলে একটি পাসওয়ার্ড রিসেট লিংক পাঠানো হয়েছে। '
                    'আপনার ইনবক্স এবং স্প্যাম ফোল্ডার দেখুন।'
                : 'If an account exists for $email, '
                    'a password reset link has been sent. '
                    'Please check your inbox and spam folder.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: context.shopColors.textSecondary,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 36),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.shopColors.primary,
                foregroundColor: context.shopColors.textOnPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child: Text(
                isBn ? 'লগইন পেজে ফিরে যান' : 'Back to Login',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      );

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(StringProperty('email', email));
  }
}
