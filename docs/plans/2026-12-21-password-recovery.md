# Password Recovery (Email OTP) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let a student who forgot their password request a 6-digit email code, set a new password in-app, and sign in again.

**Architecture:** Extend the existing auth layers (`AuthService` → `AuthRemoteDataSource` → `AuthRepositoryImpl`) with three calls (`resetPasswordForEmail`, recovery `verifyOTP`, `updateUser(password)`), add a `PasswordResetController` (`Notifier`) owning the multi-step state, and add two public auth screens wired through GoRouter. Verify and update-password are separate repository calls so a rejected new password can be retried over the recovery session without requesting another code.

**Tech Stack:** Flutter 3.47.8 / Dart 3.13.7, Riverpod 3 (`NotifierProvider`), go_router 17, supabase_flutter 2.15.4 (gotrue 2.25.0), mocktail, flutter_test.

**Spec:** `docs/design/2026-12-21-password-recovery-design.md`

## Global Constraints

- No new dependencies; no database migration.
- Email rule: `authService.isValidStudentEmail` (`@s.unikl.edu.my`), same error copy as login/signup.
- Code: exactly 6 digits (`AppConstants.passwordResetCodeLength = 6`), numeric keyboard, digits-only, max length 6.
- New password: minimum 8 characters (`AppConstants.minPasswordLength`), with confirm field and existing `PasswordStrengthBar`.
- Send-code success is enumeration-neutral; same UI for unknown and known emails.
- Reuse `AuthController.mapAuthError`; new exact copy:
  - invalid/expired code → `That code is invalid or has expired. Request a new code and try again.`
  - same-as-old password → `Choose a password that's different from your current one.`
  - reset success copy on login → `Password updated. Sign in with your new password.`
- Success flow signs out the recovery session and returns to `/login?reset=1`.
- `flutter analyze` clean, `dart format --output=none --set-exit-if-changed .` clean, `flutter test` green after every task.
- Conventional commits, one task per commit.

## Review Focus

1. **Code opened on another device / expired or already-used code** — verify returns the mapped invalid/expired message, clears busy flags, leaves no recovery session, and lets the student resend a code (Tasks 3, 5).
2. **Auth-state change mid-reset** — `verifyOTP` creates a session and fires `authStateChanges`; the router must not bounce `/reset-password` to `/dashboard` while the recovery state is active (Tasks 3, 6).
3. **Password rejected after the code was consumed** (leaked/weak/same-as-old) — stay on reset screen with recovery session active; retry updates the password without another verify call (Tasks 3, 5).
4. **Leaving the reset screen after verification** (back link, system back) — cancel signs out the recovery session instead of leaving the student signed in (Tasks 3, 5, 6).
5. **Rate limits, offline/server errors, unknown emails** — mapped friendly messages, no stuck loading flags, no enumeration difference (Tasks 2, 3, 4).

---

### Task 1: Recovery calls in auth service, datasource, and repository

**Files:**
- Modify: `lib/src/core/services/auth_service.dart`
- Modify: `lib/src/features/auth/data/datasources/auth_remote_datasource.dart`
- Modify: `lib/src/features/auth/domain/repositories/auth_repository.dart`
- Modify: `lib/src/features/auth/data/repositories/auth_repository_impl.dart`
- Test: `test/src/core/services/auth_service_test.dart`
- Test: `test/src/features/auth/data/repositories/auth_repository_impl_test.dart` (create)

**Interfaces:**
- Produces on `AuthService`:
  - `Future<void> requestPasswordReset(String email)` → `_client.auth.resetPasswordForEmail(email.trim())`
  - `Future<supabase.AuthResponse> verifyRecoveryCode({required String email, required String code})` → `_client.auth.verifyOTP(type: OtpType.recovery, email: email.trim(), token: code.trim())`
  - `Future<supabase.UserResponse> updatePassword(String password)` → `_client.auth.updateUser(supabase.UserAttributes(password: password))`
- Produces on `AuthRemoteDataSource` (named params):
  - `Future<void> requestPasswordReset({required String email})`
  - `Future<AuthResponse> verifyRecoveryCode({required String email, required String code})`
  - `Future<UserResponse> updatePassword({required String password})`
- Produces on `AuthRepository` (all `Future<Result<void>>`):
  - `requestPasswordReset({required String email})`
  - `verifyRecoveryCode({required String email, required String code})`
  - `updatePassword({required String newPassword})`
- `AuthRepositoryImpl` returns `Right(null)` on success, `Left(AuthFailure(e.message))` for `supabase.AuthException`, `Left(ServerFailure(e.toString()))` otherwise (same pattern as `signOut`).

- [ ] **Step 1: Write failing service tests in `auth_service_test.dart`**

Add mock classes `_MockAuthResponse implements AuthResponse`, `_MockUserResponse implements UserResponse`; in `setUpAll` call `registerFallbackValue(UserAttributes())`. Add a `group('password recovery')` with tests:
  - `requestPasswordReset trims the email` — stub `resetPasswordForEmail(any())` async `{}`, call `service.requestPasswordReset(' student@s.unikl.edu.my ')`, verify `resetPasswordForEmail('student@s.unikl.edu.my')` called once.
  - `verifyRecoveryCode sends a recovery OTP` — stub `verifyOTP(email: 'student@s.unikl.edu.my', token: '123456', type: OtpType.recovery)` returning `_MockAuthResponse`, expect returned future completes; verify the call once.
  - `updatePassword sends a password attribute` — stub `updateUser(any())` returning `_MockUserResponse`; call `service.updatePassword('newPass123')`; capture argument with `captureAny()` and assert `(captured as UserAttributes).password == 'newPass123'`.

- [ ] **Step 2: Run `flutter test test/src/core/services/auth_service_test.dart` and confirm compile failure**

Expected: fails because the methods don't exist.

- [ ] **Step 3: Write failing repository tests in `auth_repository_impl_test.dart`**

Create `_MockAuthRemoteDataSource extends Mock implements AuthRemoteDataSource`. Add tests for all three methods:
  - success returns `Right(null)` and delegates with exact arguments (`requestPasswordReset(email: 'student@s.unikl.edu.my')`, `verifyRecoveryCode(email: ..., code: '123456')`, `updatePassword(password: 'newPass123')` — note impl maps `newPassword` to datasource `password`);
  - `AuthException('Token has expired or is invalid')` → left failure is `AuthFailure` with that message;
  - `Exception('boom')` → left failure is `ServerFailure` with `'Exception: boom'`.

- [ ] **Step 4: Run repository test and confirm failure**

Run: `flutter test test/src/features/auth/data/repositories/auth_repository_impl_test.dart`
Expected: compile failure for missing methods.

- [ ] **Step 5: Implement methods in service, datasource, repository contract, and repository impl**

Match the signatures in Interfaces. Use the existing `supabase_flutter` alias/import style in each file.

- [ ] **Step 6: Run both test files and format/analyze**

Run: `flutter test test/src/core/services/auth_service_test.dart test/src/features/auth/data/repositories/auth_repository_impl_test.dart && dart format --output=none --set-exit-if-changed . && flutter analyze`
Expected: all pass, no format diff, no issues.

- [ ] **Step 7: Commit**

```bash
git add lib/src/core/services/auth_service.dart lib/src/features/auth/data/datasources/auth_remote_datasource.dart lib/src/features/auth/domain/repositories/auth_repository.dart lib/src/features/auth/data/repositories/auth_repository_impl.dart test/src/core/services/auth_service_test.dart test/src/features/auth/data/repositories/auth_repository_impl_test.dart
git commit -m "feat(auth): add password recovery data layer"
```

---

### Task 2: Map password recovery errors

**Files:**
- Modify: `lib/src/features/auth/presentation/providers/auth_controller.dart`
- Test: `test/src/features/auth/presentation/providers/auth_controller_test.dart`

**Interfaces:**
- Consumes: nothing new.
- Produces: `AuthController.mapAuthError` handles:
  - message containing `token has expired`, `invalid token`, or `otp_expired` → `That code is invalid or has expired. Request a new code and try again.`
  - message containing `different from the old password` → `Choose a password that's different from your current one.`

- [ ] **Step 1: Add failing `mapAuthError` tests**

In `auth_controller_test.dart` `group('mapAuthError')` add:
  - `maps expired/invalid recovery codes` looping `['Token has expired or is invalid', 'Invalid token', 'otp_expired']` expecting the exact invalid-code message.
  - `maps same-password rejection` for `'New password should be different from the old password.'` expecting the exact same-as-old message.

- [ ] **Step 2: Run the test file and confirm the new tests fail**

Run: `flutter test test/src/features/auth/presentation/providers/auth_controller_test.dart`
Expected: new assertions fail with `Something went wrong. Please try again.`

- [ ] **Step 3: Implement the two checks in `mapAuthError`** (after lowercasing, before the generic fallback; existing weak-password/rate-limit/network checks must keep passing).

- [ ] **Step 4: Run the test file and confirm all pass**

Run: `flutter test test/src/features/auth/presentation/providers/auth_controller_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/src/features/auth/presentation/providers/auth_controller.dart test/src/features/auth/presentation/providers/auth_controller_test.dart
git commit -m "feat(auth): map password recovery errors"
```

---

### Task 3: PasswordResetController state machine

**Files:**
- Create: `lib/src/features/auth/presentation/providers/password_reset_controller.dart`
- Create: `test/src/features/auth/presentation/providers/password_reset_controller_test.dart`

**Interfaces:**
- Consumes: repository methods and `mapAuthError` from Tasks 1–2; `authRepositoryProvider` / `authControllerProvider` from existing auth files; `authRepositoryProvider` is declared in `auth_controller.dart`.
- Produces:
  ```dart
  class PasswordResetState {
    final bool sendingCode;
    final bool resetting;
    final bool codeVerified;
    final bool recoveryActive;
    const PasswordResetState({
      this.sendingCode = false,
      this.resetting = false,
      this.codeVerified = false,
      this.recoveryActive = false,
    });
  }

  final passwordResetControllerProvider =
      NotifierProvider<PasswordResetController, PasswordResetState>(
        PasswordResetController.new,
      );

  class PasswordResetController extends Notifier<PasswordResetState> {
    @override
    PasswordResetState build() => const PasswordResetState();

    Future<String?> sendCode(String email); // null = success, else user-facing message
    Future<String?> resetPassword({
      required String email,
      required String code,
      required String newPassword,
    }); // null = success, else user-facing message
    Future<void> cancel();
    void clear();
  }
  ```

Behavior:
- `sendCode(email)`: trim email; set `sendingCode: true`; `await repo.requestPasswordReset(email: trimmed)`; clear `sendingCode`; return `null` on `Right`, else `AuthController.mapAuthError(failure.message)`.
- `resetPassword(...)`:
  - If `!state.codeVerified`: set `resetting: true, recoveryActive: true` **before** awaiting `repo.verifyRecoveryCode(email: email.trim(), code: code.trim())`. On failure set `resetting: false, recoveryActive: false` and return mapped error. On success set `codeVerified: true` (keep `recoveryActive: true`).
  - If already `codeVerified`: set `resetting: true` only (skip verify — retry after failed password update).
  - `await repo.updatePassword(newPassword: newPassword)`. On failure set `resetting: false` (keep `codeVerified` and `recoveryActive` true) and return mapped error.
  - On update success: `await ref.read(authControllerProvider.notifier).signOut()` then `state = const PasswordResetState()` and return `null`.
- `cancel()`: if `state.recoveryActive` await `authControllerProvider.notifier.signOut()`; then `state = const PasswordResetState()`.
- `clear()`: `state = const PasswordResetState()`.

- [ ] **Step 1: Write failing controller tests**

Set up the container like `auth_controller_test.dart`: mock `AuthService` (`currentUser` → `null`), mock `AuthRepository`, fake `LogbookReminderScheduler` overriding `logbookReminderSchedulerProvider`; listen/await `authControllerProvider.future` first; stub `repo.signOut()` → `Right(null)`. Tests:
  1. `sendCode trims email, reports loading, and returns null on success` — use a `Completer<Result<void>>`; call `sendCode(' student@s.unikl.edu.my ')`; while pending expect `state.sendingCode == true`; complete `Right(null)`; expect returned `null`, `sendingCode == false`, repo called with trimmed email.
  2. `sendCode maps rate-limit errors` — repo returns `Left(AuthFailure('For security purposes, you can only request this after 42 seconds.'))`; expect `'Too many attempts. Please wait a moment and try again.'`, `sendingCode == false`.
  3. `resetPassword verifies, updates, signs out, and clears state` — verify/update return `Right(null)`; expect `null`, repo verify called once with trimmed email/code, update called with new password, `signOut` called, state equals fresh `PasswordResetState()` (all flags false).
  4. `resetPassword keeps recoveryActive while verifying` — verify returns pending completer; after calling (unawaited), expect `recoveryActive == true`, `resetting == true`, `codeVerified == false`; complete with failure `Left(AuthFailure('Token has expired or is invalid'))`; await; expect mapped invalid-code message, `recoveryActive == false`, `codeVerified == false`, `resetting == false`, update never called.
  5. `resetPassword retries update without re-verifying after rejection` — verify `Right(null)`; update returns `Left(AuthFailure('Password is known to be weak and easy to guess, please pick a stronger password.'))` first, then `Right(null)`; first call returns weak-password message and state `codeVerified == true`, `recoveryActive == true`, `resetting == false`; second call returns `null`; verify called once, update twice, signOut called.
  6. `cancel signs out an active recovery session and clears state` — fail update to leave recovery active; call `cancel()`; expect `signOut` called and all flags false.
  7. `cancel does not sign out when no recovery session is active` — `cancel()` on fresh state; `verifyNever(() => repo.signOut())`.

- [ ] **Step 2: Run controller test and confirm failure**

Run: `flutter test test/src/features/auth/presentation/providers/password_reset_controller_test.dart`
Expected: compile failure for missing provider/state.

- [ ] **Step 3: Implement `password_reset_controller.dart`** with the state/signatures/behavior above. Import `auth_controller.dart` for `authRepositoryProvider`, `authControllerProvider`, and `AuthController.mapAuthError`.

- [ ] **Step 4: Run test, format, analyze**

Run: `flutter test test/src/features/auth/presentation/providers/password_reset_controller_test.dart && dart format --output=none --set-exit-if-changed . && flutter analyze`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add lib/src/features/auth/presentation/providers/password_reset_controller.dart test/src/features/auth/presentation/providers/password_reset_controller_test.dart
git commit -m "feat(auth): add password reset controller"
```

---

### Task 4: ForgotPasswordScreen

**Files:**
- Create: `lib/src/features/auth/presentation/screens/forgot_password_screen.dart`
- Create: `test/src/features/auth/presentation/screens/forgot_password_screen_test.dart`

**Interfaces:**
- Consumes: `passwordResetControllerProvider.sendCode`, `authServiceProvider` (for `isValidStudentEmail`), existing `BrandMark`, `PrimaryButton`, theme (`context.muted`, `AppColors.primary`).
- Produces route `/forgot-password` screen with:
  - heading text `Forgot Password?`
  - helper copy `"Enter your @s.unikl.edu.my email and we'll send you a 6-digit code."` and generic `"If an account exists for that email, we'll send a 6-digit code."`
  - email field key `Key('forgot-email-field')`, validator messages identical to login (`Please enter your email`, `Use your @s.unikl.edu.my email`)
  - `PrimaryButton` label `Send Code`, loading label `Sending code…`, disabled/loading while `state.sendingCode`
  - `TextButton` `Back to Sign In` → `context.go('/login')`
  - on submit: validate → `await controller.sendCode(email)` → if error show `SnackBar(content: Text(error))`; if null `context.push('/reset-password?email=${Uri.encodeQueryComponent(email)}')`.

- [ ] **Step 1: Write failing widget tests**

Use a `GoRouter(initialLocation: '/forgot-password')` with real `ForgotPasswordScreen` at `/forgot-password`, a dummy `/reset-password` route rendering `Text('RESET ${state.uri.queryParameters['email']}')`, and dummy `/login` rendering `Text('LOGIN')`. Wrap in `ProviderScope(overrides: [authRepositoryProvider.overrideWithValue(repo)])` where `repo = _MockAuthRepository()`; no authService override needed (validators are pure). Tests:
  1. `renders heading, email field, send button, and back link`.
  2. `shows validation for empty and non-student emails` — tap Send Code empty → `Please enter your email`; enter `me@gmail.com` → tap → `Use your @s.unikl.edu.my email`.
  3. `requests a code and pushes reset screen with encoded email` — enter `student@s.unikl.edu.my`; stub `requestPasswordReset` → `Right(null)`; tap Send Code; pumpAndSettle; verify repo called with email; expect `RESET student@s.unikl.edu.my`.
  4. `shows mapped SnackBar and stays on failure` — stub `Left(AuthFailure('For security purposes, you can only request this after 42 seconds.'))`; expect `Too many attempts. Please wait a moment and try again.` and still on `Forgot Password?`.
  5. `disables send while request is in flight` — pending `Completer`; tap; pump; expect `Sending code…` visible; complete; settle.
  6. `Back to Sign In returns to login`.
  7. `does not overflow at 3x text scale` (wrap with `MediaQuery` textScaler 3.0; expect `tester.takeException()` null and heading visible).

- [ ] **Step 2: Run test file and confirm failure**

Run: `flutter test test/src/features/auth/presentation/screens/forgot_password_screen_test.dart`
Expected: compile failure (widget not found).

- [ ] **Step 3: Implement `ForgotPasswordScreen`** following login/signup screen layout conventions (`Scaffold` > `SafeArea` > `Center` > `SingleChildScrollView(padding: EdgeInsets.all(24))`, `Form`, `BrandMark(size: 84)`, `headlineLarge`, `PrimaryButton`, `TextButton` with `AppColors.primary`). Include disabled/loading guard via watched `state.sendingCode`; use `if (!mounted) return;` after awaits.

- [ ] **Step 4: Run test, format, analyze**

Run: `flutter test test/src/features/auth/presentation/screens/forgot_password_screen_test.dart && dart format --output=none --set-exit-if-changed . && flutter analyze`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add lib/src/features/auth/presentation/screens/forgot_password_screen.dart test/src/features/auth/presentation/screens/forgot_password_screen_test.dart
git commit -m "feat(auth): add forgot password screen"
```

---

### Task 5: ResetPasswordScreen

**Files:**
- Modify: `lib/src/core/constants/app_constants.dart` (add `static const int passwordResetCodeLength = 6;`)
- Create: `lib/src/features/auth/presentation/screens/reset_password_screen.dart`
- Create: `test/src/features/auth/presentation/screens/reset_password_screen_test.dart`

**Interfaces:**
- Consumes: `AppConstants`, `passwordResetControllerProvider` (`resetPassword`, `sendCode`, `cancel`), `PasswordStrengthBar`.
- Produces `ResetPasswordScreen({super.key, required String email})` with:
  - heading `Reset Password`, copy `Enter the 6-digit code sent to` + the email displayed
  - code field key `Key('reset-code-field')`: `TextInputType.number`, `FilteringTextInputFormatter.digitsOnly`, `maxLength: AppConstants.passwordResetCodeLength`, `counterText: ''`; validator empty → `Please enter the code from your email`, wrong length/non-6-digit → `Enter the 6-digit code from your email`
  - new password field key `Key('reset-password-field')` with visibility toggle, validator empty → `Please enter a new password`, `< 8` → `Password must be at least 8 characters`; `PasswordStrengthBar(password: ...)` updated on change
  - confirm field key `Key('reset-confirm-field')` with visibility toggle/check icon like signup, validator mismatch → `Passwords do not match`
  - `PrimaryButton` key `Key('reset-submit-button')`, label `Reset Password`, loading `Resetting…`, loading `state.resetting`, disabled while `state.sendingCode`
  - `TextButton` `Resend Code` → `controller.sendCode(widget.email)`, SnackBar with error or `Code sent. Check your inbox.`
  - `TextButton` `Back to Sign In` → `await controller.cancel(); if (mounted) context.go('/login')`
  - on submit: validate → `await controller.resetPassword(email: widget.email, code: code.trim(), newPassword: password)` → error SnackBar or `context.go('/login?reset=1')`
  - `PopScope(onPopInvokedWithResult: (didPop, _) { if (didPop) ref.read(passwordResetControllerProvider.notifier).cancel(); }, child: Scaffold(...))`

- [ ] **Step 1: Write failing widget tests**

Router: initial `/reset-password?email=student%40s.unikl.edu.my` with real `ResetPasswordScreen(email: 'student@s.unikl.edu.my')` and dummy `/login` displaying `LOGIN reset=${state.uri.queryParameters['reset']}`. Overrides: `authRepositoryProvider` mock, `authServiceProvider` mock (`currentUser` → `null`), `logbookReminderSchedulerProvider` fake scheduler, stub `repo.signOut()` → `Right(null)` where sign-out occurs. Tests:
  1. `renders email, code, password fields and actions`.
  2. `validates code length, password length, and mismatch` — tap submit empty → three validation messages; enter `123` → `Enter the 6-digit code from your email`; enter `123456`, `short`, mismatch → `Password must be at least 8 characters` and `Passwords do not match`.
  3. `resets password and returns to login with reset marker` — enter code `123456`, password `newPass123` + confirm; stub verify/update `Right(null)`; tap submit; pumpAndSettle; expect `LOGIN reset=1`, verify called with `student@s.unikl.edu.my`/`123456`, update called with `newPass123`, `repo.signOut()` called.
  4. `shows invalid-code message and stays` — verify returns `Left(AuthFailure('Token has expired or is invalid'))`; expect SnackBar `That code is invalid or has expired. Request a new code and try again.` and reset screen still visible, update not called.
  5. `allows retry after password update rejection without new code` — verify `Right(null)` once; update first `Left(AuthFailure('Password is known to be weak...'))` then `Right(null)`; submit twice; first shows mapped weak message and stays, second reaches `LOGIN reset=1`; verify called once.
  6. `Resend Code requests a new code` — tap `Resend Code`; verify `requestPasswordReset(email: 'student@s.unikl.edu.my')`; expect SnackBar `Code sent. Check your inbox.` (or error SnackBar on failure).
  7. `Back to Sign In cancels active recovery session` — verify success + update failure leaves recovery active; tap `Back to Sign In`; pumpAndSettle; expect `LOGIN reset=null` and `repo.signOut()` called.
  8. `does not overflow at 3x text scale`.

- [ ] **Step 2: Run test file and confirm failure**

Run: `flutter test test/src/features/auth/presentation/screens/reset_password_screen_test.dart`
Expected: compile failure.

- [ ] **Step 3: Implement constant and `ResetPasswordScreen`**

Follow auth screen layout conventions; reuse `PasswordStrengthBar`. Ensure await-then-`mounted` checks before using `context`/`ScaffoldMessenger`.

- [ ] **Step 4: Run test, format, analyze**

Run: `flutter test test/src/features/auth/presentation/screens/reset_password_screen_test.dart && dart format --output=none --set-exit-if-changed . && flutter analyze`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add lib/src/core/constants/app_constants.dart lib/src/features/auth/presentation/screens/reset_password_screen.dart test/src/features/auth/presentation/screens/reset_password_screen_test.dart
git commit -m "feat(auth): add reset password screen"
```

---

### Task 6: Login link, routes, and recovery-aware redirect

**Files:**
- Modify: `lib/src/features/auth/presentation/screens/login_screen.dart`
- Modify: `lib/src/app/router.dart`
- Create: `test/src/features/auth/presentation/screens/login_screen_test.dart`
- Create: `test/src/app/password_recovery_routing_test.dart`

**Interfaces:**
- Consumes: `ForgotPasswordScreen`, `ResetPasswordScreen`, `passwordResetControllerProvider`.
- Produces:
  - `LoginScreen({super.key, bool resetSuccess = false})`: adds `TextButton` `Forgot password?` under the password field (before Sign In) which calls `ref.read(passwordResetControllerProvider.notifier).clear()` then `context.push('/forgot-password')`; when `resetSuccess` is true, shows a SnackBar once after first frame: `Password updated. Sign in with your new password.`
  - Router routes: `/forgot-password` → `ForgotPasswordScreen`; `/reset-password` → route-level redirect to `/forgot-password` when `state.uri.queryParameters['email']?.trim().isEmpty ?? true`, otherwise `ResetPasswordScreen(email: state.uri.queryParameters['email']!)`; `/login` builder passes `resetSuccess: state.uri.queryParameters['reset'] == '1'`.
  - Auth-page set adds `/forgot-password` and `/reset-password`.
  - Redirect logic:
    ```dart
    final recovering = ref.read(passwordResetControllerProvider).recoveryActive;
    if (!isLoggedIn && !isOnAuthPage) return '/login';
    if (isLoggedIn && isOnAuthPage && !recovering) return '/dashboard';
    return null;
    ```
    Use `ref.read` (not `watch`) so the router instance is not recreated during recovery.

- [ ] **Step 1: Write failing login widget tests**

Use custom `GoRouter` with `/login` (real `LoginScreen`), `/forgot-password` dummy (`Text('FORGOT')`). Overrides: mock `AuthService` (`currentUser` → `null`); mock `AuthRepository`; `logbookReminderSchedulerProvider` fake. Tests:
  - `shows Forgot password link and pushes forgot screen` — tap `Forgot password?`; pumpAndSettle; expect `FORGOT`.
  - `shows reset success SnackBar when resetSuccess is true` — pump `LoginScreen(resetSuccess: true)` inside `MaterialApp` + ProviderScope overrides; `pump()` then `pump(Duration(milliseconds: 500))`; expect `Password updated. Sign in with your new password.`
  - `does not show reset SnackBar by default`.

- [ ] **Step 2: Write failing routing tests in `password_recovery_routing_test.dart`**

Helper builds mock `AuthService` (`authStateChanges` → `const Stream<AuthState>.empty()`, `currentUser` configurable). Tests:
  - `logged-out users can open forgot and reset routes` — currentUser null; container read `appRouterProvider`; navigate (either via attaching `MaterialApp.router` with `IntraBuddyApp` or `router.go` + configuration assertion — attach widget when asserting rendered screen text): expect `Forgot Password?` heading, and for `/reset-password?email=student%40s.unikl.edu.my` expect `Key('reset-code-field')`. Add `logbookReminderSchedulerProvider` + `authRepositoryProvider` overrides as needed by screens.
  - `reset route without email redirects to forgot screen`.
  - `logged-in user without recovery is redirected away from forgot screen to /dashboard` — assert router resolves `/forgot-password` to `/dashboard` (assert router state path without needing to render dashboard network providers).
  - `active recovery keeps reset screen instead of redirecting to dashboard` — currentUser returns non-null mock `User`; stub `repo.verifyRecoveryCode` returning a pending `Completer.future`; initialise controller and call `resetPassword(email: 'student@s.unikl.edu.my', code: '123456', newPassword: 'newPass123')` unawaited so `recoveryActive` is true before verify completes; navigate to `/reset-password?email=student%40s.unikl.edu.my`; pump; expect `Key('reset-code-field')` visible and not dashboard.

- [ ] **Step 3: Run both test files and confirm failure**

Run: `flutter test test/src/features/auth/presentation/screens/login_screen_test.dart test/src/app/password_recovery_routing_test.dart`
Expected: fail because routes/link/param don't exist.

- [ ] **Step 4: Implement login changes and router changes** per Interfaces. Keep `appRouterProvider` router-instance stability for auth-state changes (existing `router_test.dart` must stay green). Import the new screens and controller.

- [ ] **Step 5: Run new tests plus existing router/auth tests, format, analyze**

Run: `flutter test test/src/app test/src/features/auth && dart format --output=none --set-exit-if-changed . && flutter analyze`
Expected: all pass (including existing `router_test.dart`).

- [ ] **Step 6: Commit**

```bash
git add lib/src/features/auth/presentation/screens/login_screen.dart lib/src/app/router.dart test/src/features/auth/presentation/screens/login_screen_test.dart test/src/app/password_recovery_routing_test.dart
git commit -m "feat(auth): wire password recovery navigation"
```

---

### Task 7: Documentation

**Files:**
- Modify: `README.md`
- Modify: `docs/CONTEXT.md`
- Modify: `supabase/README.md`

- [ ] **Step 1: Update `README.md`** Auth feature bullet to mention 6-digit email code password recovery.

- [ ] **Step 2: Update `docs/CONTEXT.md`**
  - Section 8 auth flow table: add password recovery rows (`resetPasswordForEmail`, `verifyOTP(type: recovery)`, `updateUser(password)`), plus a subsection describing the forgot/reset screens, generic send response, recovery-session sign-out, and that the shared Supabase "Reset Password" template must include `{{ .Token }}` alongside the existing `{{ .ConfirmationURL }}` link; note code length must be 6 and production SMTP still tracked in `todolist.md`.
  - Section 9 routing table: add `/forgot-password` and `/reset-password` (public; `/reset-password` requires `email` query param).
  - Section 11 provider inventory: add `passwordResetControllerProvider` row with state/actions.
  - Section 14 Implementation Status: update Auth row with password recovery; Known Issues note template/SMTP dependency.
  - Section 10 feature deep dive: add a short "10.0 Auth & password recovery" subsection or extend auth notes.

- [ ] **Step 3: Update `supabase/README.md`**
  - Add a `## Password recovery email template` section with the exact template body from the design doc (token code + existing link for the web dashboard), stating: Dashboard → Authentication → Email Templates → Reset Password; keep `{{ .ConfirmationURL }}` for web; OTP length must be 6; mail depends on production SMTP (`todolist.md` #1); fresh environments need the same template.

- [ ] **Step 4: Run final gates**

Run: `flutter analyze && dart format --output=none --set-exit-if-changed . && flutter test`
Expected: no issues, no format changes, all tests pass (previous 423 + new tests).

- [ ] **Step 5: Commit**

```bash
git add README.md docs/CONTEXT.md supabase/README.md
git commit -m "docs(auth): document password recovery and email template"
```

---

## Self-Review Notes

- Spec coverage: data layer (Task 1), error copy (Task 2), controller/retry/cancel (Task 3), forgot screen generic copy (Task 4), reset screen validation/retry/resend/back (Task 5), login link + routing/recovery redirect (Task 6), docs/template (Task 7). Non-goals unchanged.
- Types consistent: `AuthService`/datasource/repository names, `PasswordResetState` flags, provider method signatures match across tasks.
- Review Focus items map to pinned tests: (1) Tasks 3/5 invalid-code + resend; (2) Task 6 active recovery router; (3) Task 3 retry + Task 5 retry widget; (4) Task 3 cancel + Task 5 back-to-sign-in; (5) Task 2 mapping + Task 3/4 rate-limit/error tests.
- Manual follow-up outside code: update the Supabase Reset Password email template in the dashboard (documented in Task 7) and verify a live code on a device.

---

## Post-review amendments (2026-12-21)

Applied after whole-branch review:

- Task 3/5/6 ruling: `PasswordResetState` adds `passwordUpdated`; `cancel()`
  returns `Future<String?>` and keeps `recoveryActive` until sign-out is
  confirmed; `resetPassword` uses an operation generation counter and tracks
  the active reset future so cancellation during verification skips
  `updatePassword` and signs out a late session; system back is blocked while
  resetting; code field and Resend lock once verified and `sendCode` refuses
  to resend. Covered by new controller and widget tests.
- Live-config fix (2026-12-21): the project had the default link-only Reset
  Password template pointing at `http://localhost:3000` and
  `auth.email.otp_length = 8`. Applied a code-only template
  (`supabase/templates/recovery.html` with `{{ .Token }}`) and set OTP length
  to 6 via the Management API. Web login has no reset handler, so the link was
  removed; re-add `{{ .ConfirmationURL }}` + a real Site URL if web adds link
  recovery later. Task 7 docs updated accordingly.
