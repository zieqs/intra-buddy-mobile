import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/ui/primary_button.dart';
import '../../../../core/constants/app_constants.dart';
import '../providers/password_reset_controller.dart';
import '../widgets/password_strength_bar.dart';

class ResetPasswordScreen extends ConsumerStatefulWidget {
  final String email;

  const ResetPasswordScreen({super.key, required this.email});

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _codeController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final error = await ref
        .read(passwordResetControllerProvider.notifier)
        .resetPassword(
          email: widget.email,
          code: _codeController.text.trim(),
          newPassword: _passwordController.text,
        );
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    context.go('/login?reset=1');
  }

  Future<void> _resend() async {
    final error = await ref
        .read(passwordResetControllerProvider.notifier)
        .sendCode(widget.email);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error ?? 'Code sent. Check your inbox.')),
    );
  }

  Future<void> _backToSignIn() async {
    if (ref.read(passwordResetControllerProvider).resetting) return;
    final error = await ref
        .read(passwordResetControllerProvider.notifier)
        .cancel();
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    context.go('/login');
  }

  Future<void> _handleSystemBack() async {
    if (ref.read(passwordResetControllerProvider).resetting) return;
    final error = await ref
        .read(passwordResetControllerProvider.notifier)
        .cancel();
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(passwordResetControllerProvider);
    final busy = state.resetting || state.sendingCode;
    final codeLocked = state.codeVerified || state.passwordUpdated;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_handleSystemBack());
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Reset Password',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Enter the 6-digit code sent to',
                      textAlign: TextAlign.center,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: context.muted),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.email,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      key: const Key('reset-code-field'),
                      controller: _codeController,
                      enabled: !codeLocked,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      maxLength: AppConstants.passwordResetCodeLength,
                      decoration: const InputDecoration(
                        labelText: '6-digit code',
                        hintText: '123456',
                        prefixIcon: Icon(Icons.confirmation_number_outlined),
                        counterText: '',
                      ),
                      validator: (value) {
                        final code = value?.trim() ?? '';
                        if (code.isEmpty) {
                          return 'Please enter the code from your email';
                        }
                        if (code.length !=
                                AppConstants.passwordResetCodeLength ||
                            !RegExp(r'^\d+$').hasMatch(code)) {
                          return 'Enter the 6-digit code from your email';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('reset-password-field'),
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'New Password',
                        prefixIcon: const Icon(Icons.lock_outlined),
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? 'Show password'
                              : 'Hide password',
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off
                                : Icons.visibility,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                        ),
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a new password';
                        }
                        if (value.length < AppConstants.minPasswordLength) {
                          return 'Password must be at least ${AppConstants.minPasswordLength} characters';
                        }
                        return null;
                      },
                    ),
                    PasswordStrengthBar(password: _passwordController.text),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('reset-confirm-field'),
                      controller: _confirmPasswordController,
                      obscureText: _obscureConfirm,
                      decoration: InputDecoration(
                        labelText: 'Confirm Password',
                        prefixIcon: const Icon(Icons.lock_outlined),
                        suffixIcon:
                            _confirmPasswordController.text.isNotEmpty &&
                                _confirmPasswordController.text ==
                                    _passwordController.text
                            ? const Icon(
                                Icons.check_circle,
                                color: AppColors.secondary,
                              )
                            : IconButton(
                                tooltip: _obscureConfirm
                                    ? 'Show password'
                                    : 'Hide password',
                                icon: Icon(
                                  _obscureConfirm
                                      ? Icons.visibility_off
                                      : Icons.visibility,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _obscureConfirm = !_obscureConfirm;
                                  });
                                },
                              ),
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (value) {
                        if (value == null ||
                            value.isEmpty ||
                            value != _passwordController.text) {
                          return 'Passwords do not match';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),
                    PrimaryButton(
                      key: const Key('reset-submit-button'),
                      label: 'Reset Password',
                      loading: state.resetting,
                      loadingLabel: 'Resetting…',
                      onPressed: busy ? null : _submit,
                    ),
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: busy || codeLocked ? null : _resend,
                      child: Text(
                        state.sendingCode ? 'Sending code…' : 'Resend Code',
                        style: const TextStyle(color: AppColors.primary),
                      ),
                    ),
                    TextButton(
                      onPressed: state.resetting ? null : _backToSignIn,
                      child: const Text(
                        'Back to Sign In',
                        style: TextStyle(color: AppColors.primary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
