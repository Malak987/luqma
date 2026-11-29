# Account / Profile & In-App Password Reset — Backend Contract

Everything below was **verified live** against `https://luqma-api.runasp.net`
(swagger at `/swagger/v1/swagger.json`) on 2026-11-28, using one throwaway
account registered on a reserved non-deliverable domain (`example.invalid`) and
one disposable-inbox account. No production user data was read or modified.

## 1. Endpoints involved

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| GET | `/api/Account/GetProfile` | **Bearer required** | Current user's profile |
| PUT | `/api/Account/UpdateProfile` | **Bearer required** | Replace editable profile fields |
| POST | `/api/Account/ForgotPassword` | anonymous | **Initial password-reset OTP request** (and the resend) |
| POST | `/api/Account/ResetPassword` | anonymous | Consume OTP + set a new password |
| POST | `/api/Account/ResendOtp` | anonymous | **Email-confirmation OTP only — NOT password reset** |
| POST | `/api/Account/ConfirmEmail` | anonymous | Confirm a registration email |

## 2. `GET /api/Account/GetProfile`

Verified response (HTTP 200):

```json
{
  "message": "تم جلب الملف الشخصي بنجاح",
  "data": {
    "id": "794d908f-8939-4c37-a568-4377294cf60b",
    "name": "luqma_probe_120986",
    "email": "someone@example.test",
    "phoneNumber": "+20349378080",
    "address": "1 Probe Street",
    "role": "User",
    "emailConfirmed": true,
    "isArchived": false,
    "createAt": "2026-11-28T15:56:05.416757Z",
    "updateAt": "0001-01-01T00:00:00"
  },
  "isSucceeded": true,
  "timestamp": "2026-11-28T15:57:29.2481322Z"
}
```

Notes that matter to the implementation:

* Every field of `data` is a **string** except `emailConfirmed` and
  `isArchived`, which are **booleans**.
* `updateAt` is `"0001-01-01T00:00:00"` while the profile has never been
  updated. It is a real ISO-8601 timestamp afterwards. It is therefore parsed
  and mapped to `null` when it carries that sentinel value.
* `name` maps to `userName` in the update request (see §3).
* `role` is a display string (`"User"` observed). The register endpoint instead
  accepts `UserRole` as an integer enum `0|1|2`, so the two representations
  differ; the app never writes `role`.
* No token: the response contains only profile data.
* **401** with an empty body when the `Authorization` header is missing or the
  token is invalid.

## 3. `PUT /api/Account/UpdateProfile`

Request body (swagger `UpdateProfileRequest`, `additionalProperties: false`):

```json
{ "userName": "string", "email": "string", "phoneNumber": "string", "address": "string" }
```

Verified behaviour:

1. **A bearer token is required.** Without one the API answers `401` (empty
   body). This request therefore goes out with
   `requiresAuthentication: true`.
2. **Success is always `HTTP 200` with `data: ""`:**
   `{"message":"تم تحديث الملف الشخصي بنجاح","data":"","isSucceeded":true,...}`
3. **Omitted fields are CLEARED, not preserved.** Sending only
   `{"userName": "..."}` set `phoneNumber` and `address` to `""` on the server.
   Sending `{}` set **all three** of `name`, `phoneNumber` and `address` to
   `""`. The client must therefore always send **all four** fields, using the
   currently stored value for anything the user did not change.
4. **`email` is silently IGNORED.** Sending a different valid address, a
   malformed address, or an address that already belongs to another account all
   returned the same success message, and a follow-up `GetProfile` showed the
   original address unchanged, with `emailConfirmed` still `true`.
   Consequences for the app:
   * The email is effectively **server-managed**: the app must not claim that a
     changed email was saved.
   * `emailConfirmed` never changes as a side effect of `UpdateProfile`, so an
     email edit must never be presented as a re-verification trigger.
   * After saving, the app re-reads the profile and compares the submitted
     address with the stored one. When they differ it says so explicitly
     instead of showing an unqualified success.
5. **There is no server-side validation of the editable fields.** A malformed
   phone number (`"abc"`) and an empty username were both accepted with
   `HTTP 200`. Client-side validation is therefore the only guard, and the
   server stays authoritative for anything it does choose to reject later.
6. Extra properties are ignored (no strict-binding rejection despite
   `additionalProperties: false` in swagger). The client still sends exactly
   the four documented keys.

## 4. `POST /api/Account/ForgotPassword` — the password-reset OTP endpoint

Body: `{"email": "..."}`. Anonymous.

Verified for an existing, confirmed account:

```json
{ "message": "تم إرسال رمز إعادة تعيين كلمة المرور إلى بريدك الإلكتروني",
  "data": "", "isSucceeded": true, "timestamp": "..." }
```

The delivered email has the subject `تطبيق Luqma - إعادة تعيين كلمة المرور`
("Luqma — password reset") and a **6-digit code valid for 10 minutes**.

For an unknown address the API answers `HTTP 400` with
`{"message":"البريد الإلكتروني غير موجود","data":null,"isSucceeded":false,...}`.

**There is no dedicated resend endpoint.** A repeat call to `ForgotPassword`
with the same address is the resend, which is what the existing
`ForgotPasswordUseCase` / `PasswordResetCubit.resendCode` already do.

## 5. `POST /api/Account/ResetPassword`

Body: `{"email": "...", "otp": "...", "newPassword": "..."}`. Anonymous.

Verified:

* Wrong OTP → `HTTP 400`,
  `{"message":"رمز التحقق غير صحيح أو منتهي الصلاحية", ...}`.
* Correct OTP + strong password → `HTTP 200`,
  `{"message":"تم إعادة تعيين كلمة المرور بنجاح","data":"","isSucceeded":true,...}`.
* The OTP is **single-use**: replaying a consumed code returns the same
  invalid/expired message.
* `newPassword` sent as a JSON **number** is rejected by model binding with an
  ASP.NET `ProblemDetails` body whose error key is `$.newPassword` — the same
  shape `PasswordResetFailureParser` already handles.
* A missing field yields `ProblemDetails` with a PascalCase `request` key.

The success body was previously undocumented; it is now confirmed to be
`data: ""`, exactly like `ForgotPassword`, so
`PasswordResetResponseModel.fromEnvelope` needs no change.

## 6. `POST /api/Account/ResendOtp` is NOT for password reset

Decisive evidence, obtained on the same probe account:

* `ResendOtp` delivered an email with the subject
  `تطبيق Luqma - تأكيد البريد الإلكتروني` ("Luqma — email confirmation"),
  i.e. the **registration** verification code.
* `ForgotPassword` delivered an email with the subject
  `تطبيق Luqma - إعادة تعيين كلمة المرور` ("Luqma — password reset").
* Swagger groups `ResendOtp` with `ConfirmEmail` (its request model is a
  sibling of `ConfirmEmailRequest`), and no password-reset resend endpoint
  exists.

`ResendOtp` is therefore used only by the existing email-verification feature.
The in-app password reset uses `ForgotPassword`, reusing
`ForgotPasswordUseCase` unchanged.

## 7. Remaining uncertainties

* **`GetProfile` for a user with a null/absent optional field.** The probe
  account always had a value for every field. The parser defaults missing
  strings to `""` and missing booleans to `false` rather than failing, but no
  live case with a genuinely absent field was observed.
* **Whether the backend will ever honour `email` in `UpdateProfile`.** It is
  ignored today. The app keeps sending it (the documented contract includes it)
  and reconciles against the server's answer, so a future change needs no
  client change. **The edit screen therefore shows the address read-only**: a
  field that accepts input the server discards would promise a change it cannot
  deliver. If the backend starts honouring the field, making the row editable is
  the only change needed.
* **Password strength rules on `ResetPassword`.** A weak-password rejection was
  never observed cleanly (the OTP was consumed by an earlier attempt), so the
  client-side `Validators.strongPassword` policy remains the user-facing rule
  and the server stays authoritative.
* **Server-side throttling.** `ForgotPassword` accepted back-to-back calls with
  no rate limiting, so the 60-second client cooldown in `PasswordResetCubit`
  is the only spam protection. It is deliberately preserved.
* **Whether the existing token survives a password change.** `ResetPassword`
  answers `{"data": ""}` and returns **no token**, and nothing in the documented
  contract says whether the bearer token issued at login is invalidated by a
  password change. The app therefore does neither: it does not log the user out
  and does not claim they are still signed in. If the token has been revoked
  server-side, the next authenticated call answers `401` and the session is
  cleared at that point. This is an unresolved backend uncertainty, not a
  verified behaviour.
