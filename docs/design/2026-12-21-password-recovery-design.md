# Password Recovery (Email OTP) — Design

Date: 2026-12-21
Status: Awaiting approval

## Problem

The app is email/password only, with no way to recover a forgotten password.
A locked-out student has to ask a coordinator to intervene. Production needs a
self-service path.

## Goal

A student who forgot their password can request a 6-digit code by email,
enter it in the app with a new password, and sign in again.

## Non-goals

- Deep links / password-reset links inside the app.
- Changing signup email confirmation or SMTP setup (tracked in `todolist.md` #1).
- Changing the web dashboard's reset flow.
- SMS recovery, passkeys, account deletion.

## Approach chosen

**In-app email OTP code.** Login gets a "Forgot password?" action. The student
enters their email, receives a 6-digit code and enters it with the new
password. No native deep-link config, works on Android and iOS, and works when
the email is opened on another device.

Rejected: deep-link recovery — needs new plugin, Android intent filters, iOS
URL types/associated domains, Supabase redirect allowlist, cold-start handling,
and breaks if the email is opened on a laptop.

## Supabase configuration (manual dashboard step)

The project is shared with the web dashboard. The web login has only a
placeholder "Forgot password?" button with no handler, so the recovery template
is **code-only** for the mobile app (no reset link):

```html
<h2>Reset Your Password</h2>
<p>Your INTRA Buddy password reset code is:</p>
<p style="font-size: 28px; font-weight: 700; letter-spacing: 6px;">{{ .Token }}</p>
<p>Enter this code in the INTRA Buddy app to choose a new password. It expires in 1 hour.</p>
<p>If you didn't request a password reset, you can ignore this email.</p>
```

- The code must be 6 digits (Supabase `auth.email.otp_length`). Applied live on
  2026-12-21 (was 8) together with the template; a fresh environment must apply
  both. If the web app later adds link-based recovery, re-add
  `{{ .ConfirmationURL }}` and configure a real Auth Site URL (currently
  `http://localhost:3000`).
- Uses the same mailer as auth emails; production sendability depends on the
  production SMTP work in `todolist.md` #1.
- Document the template in `supabase/README.md` so a fresh environment is
  reproducible.

## User flow

1. **Login** (`/login`) — add a "Forgot password?" TextButton that pushes
   `/forgot-password`.
2. **Forgot password** (`/forgot-password`, public) — email field validated
   with the existing `isValidStudentEmail` rule (`@s.unikl.edu.my`),
   "Send code" button. On success, push `/reset-password?email=<email>` with
   generic copy ("If an account exists for … we sent a 6-digit code") so the
   screen cannot be used to discover registered emails. Mapped errors are
   shown the same way as login (SnackBar, or inline helper where clearer).
3. **Reset password** (`/reset-password?email=…`, public) —
   - redirects to `/forgot-password` if `email` query param is missing;
   - shows the email, a 6-digit numeric code field, new password (min 8 chars,
     reuse `PasswordStrengthBar`) and confirm password;
   - "Reset Password" verifies the code, updates the password, then signs out
     and returns to `/login?reset=1`, where Login shows "Password updated.
     Sign in with your new password.";
   - "Resend code" re-requests a code for the email;
   - "Back to sign in" cancels and signs out any recovery session.

## Code changes

### Core / auth layers

- `AuthService`: add
  - `requestPasswordReset(String email)` → `resetPasswordForEmail(email)`
  - `verifyRecoveryCode({email, code})` → `verifyOTP(type: OtpType.recovery, ...)`
  - `updatePassword(String password)` → `updateUser(UserAttributes(password: ...))`
- `AuthRemoteDataSource`: thin pass-throughs for the three calls.
- `AuthRepository` / `AuthRepositoryImpl`:
  - `requestPasswordReset(email)` → `Result<void>`
  - `verifyRecoveryCode(email, code)` → `Result<void>` (creates recovery session)
  - `updatePassword(newPassword)` → `Result<void>`
  - `AuthException` → `AuthFailure`; anything else → `ServerFailure`, matching existing methods.
- Split verify vs update on purpose: once the code is consumed, a rejected
  new password (e.g. leaked-password check) can be retried using the recovery
  session without asking for another code.

### Controller & state

- New `passwordResetControllerProvider` (`Notifier`/`AsyncNotifier`) owning:
  email, busy flags, `codeVerified`, and `recoveryActive`.
  Actions: `sendCode(email)`, `verifyCode(code)`, `setNewPassword(password)`,
  `resendCode()`, `cancel()` (signs out recovery session), `reset()`.
- On password update success: sign out (best effort, same as existing
  `AuthController.signOut`), clear state, return success to the screen.
- Extend `AuthController.mapAuthError` with recovery cases:
  - invalid/expired code → "That code is invalid or has expired. Request a new code and try again."
  - new password same as old → "Choose a password that's different from your current one."
  - existing network/rate-limit/weak-password/captcha messages reused.

### Router

- Add public routes `/forgot-password` and `/reset-password`.
- Treat them as auth pages (logged-out users are not bounced to `/login`).
- While a recovery session exists (after OTP verify, before sign-out), the
  redirect must keep `/reset-password` rather than sending the user to
  `/dashboard` when `authStateChanges` fires. Watch the recovery controller's
  active flag in the router redirect; clear it on success/cancel.

### UI

- New `ForgotPasswordScreen` and `ResetPasswordScreen` following the existing
  auth layout (SafeArea, centered scroll, `BrandMark`, `PrimaryButton`,
  `AppColors`, `Theme.of`), with keys/semantics for tests.
- `LoginScreen`: "Forgot password?" button; handle `?reset=1` success message.
- Code input: numeric keyboard, digits-only, max length 6
  (`AppConstants.passwordResetCodeLength = 6`).

## Tests

- Unit: `AuthService`/datasource/repository recovery calls (success,
  `AuthException` mapping, unexpected error); controller transitions including
  verified-code retry, resend, cancel/sign-out, and error state; error mapper
  additions.
- Widget: email validation, code validation, password length/match validation,
  loading states, error SnackBars, navigation to reset screen and back to login
  with success message.
- Router: public routes reachable when logged out; recovery session stays on
  `/reset-password` and does not jump to dashboard.
- Gates: `flutter analyze`, `dart format --set-exit-if-changed`, `flutter test`.

## Documentation

- Update `docs/CONTEXT.md` (auth flow, routing table, providers inventory,
  known issues), `README.md` feature bullet, and `supabase/README.md` template
  section.
- Manual verification note: with the dashboard template in place, request a
  code for a UAT account and complete the flow on a device (depends on the
  project mailer working).

## Post-review amendments (2026-12-21)

Applied after whole-branch review:

- `PasswordResetState` adds `passwordUpdated` so a failed sign-out after a
  successful password update can be retried without calling `updatePassword`
  again; `cancel()` returns `Future<String?>` (`null` on success, user-facing
  message on sign-out failure) and keeps `recoveryActive` until local sign-out
  is confirmed.
- `PasswordResetController` uses an operation generation counter and tracks
  the active reset future: cancelling during verification prevents
  `updatePassword` and signs out any late-created recovery session; system
  back is blocked while a reset request is in flight.
- Once `codeVerified` or `passwordUpdated` is true, the code field and Resend
  are locked, and `sendCode` refuses to resend.
