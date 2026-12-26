# Supabase setup for Fit One: prompt for Claude in Chrome

Paste everything in the box below into Claude in Chrome (the browser
extension) while signed in to https://supabase.com in that browser. Claude
does the clicking; you stay in charge of passwords, payment and anything it
asks you to confirm.

You also need `supabase_schema.sql` from the project root open or copied, because
step 3 pastes it into the SQL editor.

---

```text
Help me set up a free Supabase backend for my Flutter fitness app "Fit One"
(Android package / iOS bundle id: com.fitone.app.fit_one). I'm signed in to
supabase.com in this browser. Work step by step, tell me what you are doing,
and stop and ask me before anything that costs money, needs a password I
haven't given you, or deletes something. Never paste secret keys
(service_role / secret keys, database password) into any page other than
where Supabase itself asks for them, and never show the service_role key to
me in chat.

1. Create the project
   - Dashboard > New project. Organization: my personal/free org.
   - Name: fit-one. Region: Mumbai (ap-south-1) if offered, else the nearest
     to India. Plan: Free.
   - Database password: let Supabase generate a strong one, and tell me to
     save it in my password manager myself (don't put it anywhere else).
   - Wait until the project finishes provisioning.

2. Note the API details (Project Settings > API Keys / Data API):
   - Project URL (https://<ref>.supabase.co)
   - Publishable key (starts with sb_publishable_). If the project only shows
     legacy keys, the "anon public" key instead.
   Show me these two values at the end. They are meant to be public in apps.
   Do NOT copy the secret / service_role key.

3. Database schema
   - SQL Editor > New query. I will paste the contents of my file
     supabase_schema.sql for you (ask me for it). Run it.
   - Confirm in Table Editor that tables "profiles" and "user_records" exist
     with RLS enabled (shield icon / "RLS enabled"), and in Storage that a
     private bucket "progress-photos" exists.
   - Database > Functions: confirm "delete_my_account" exists.
   - If any statement fails, show me the exact error and stop.

4. Authentication > Sign In / Providers
   - Email: enabled. "Confirm email": ON. Minimum password length: 8.
   - Phone: leave OFF (it needs a paid SMS provider such as Twilio; I'll
     decide later). Just tell me where it is.
   - Google: leave for step 6.

5. Authentication > URL Configuration
   - Site URL: leave the default (Supabase only accepts http(s) there; the
     app always sends its own redirect).
   - Redirect URLs: add com.fitone.app.fitone://login-callback
     (no underscore: URL schemes can't contain "_", so this is not the
     package id)
   (This lets the app reopen after email confirmation, password reset and
   Google sign-in.)

6. Google sign-in (optional; ask me first whether to do it now)
   - In Google Cloud Console (console.cloud.google.com), with my account:
     create or pick a project "Fit One", set up the OAuth consent screen
     (External, app name Fit One, my support email, only the default
     scopes email/profile/openid), then Credentials > Create OAuth client ID >
     type "Web application", name "Supabase". Authorized redirect URI: the
     callback URL shown on Supabase's Google provider page
     (https://<ref>.supabase.co/auth/v1/callback).
   - Back in Supabase > Authentication > Providers > Google: enable it and
     paste the Client ID and Client secret there (only there).
   - The consent screen can stay in "Testing" with my email as a test user
     for now; remind me that it must be published before a public release.

7. Email templates (Authentication > Emails), optional polish:
   - "Confirm signup" subject: Confirm your Fit One account
   - "Reset password" subject: Reset your Fit One password
   Keep the {{ .ConfirmationURL }} links as they are.
   - Tell me that the built-in email sender is limited (a few emails per
     hour) and that a custom SMTP (for example Resend or Brevo free tier) is
     needed before many people sign up. Don't set it up unless I ask.

8. Finish with a short summary:
   - Project URL and publishable key (to put in my local file)
   - Which sign-in methods are on
   - Anything that failed or that I need to do myself
```

---

## After Claude finishes

Create the private file the build script reads (outside the project, never
committed):

```bash+
.


mkdir -p ~/.config/fitone
cat > ~/.config/fitone/supabase.env <<'ENV'
SUPABASE_URL=https://YOUR-REF.supabase.co
SUPABASE_PUBLISHABLE_KEY=sb_publishable_YOUR_KEY
SUPABASE_GOOGLE_LOGIN=false
SUPABASE_PHONE_LOGIN=false
ENV
chmod 600 ~/.config/fitone/supabase.env
```

Set `SUPABASE_GOOGLE_LOGIN=true` once step 6 is done, and
`SUPABASE_PHONE_LOGIN=true` only after a paid SMS provider is connected in
Supabase. Then build as usual with `bash tool/package_apk.sh`; it prints
"Cloud backup: on (...)".

## Part 2: sign-in codes in the emails (for app v1.0.49+)

Supabase only lets you edit the email templates after a custom SMTP sender
is set up (Authentication > Emails > SMTP Settings, for example Brevo or
Resend). Until then the app uses the link in the email only. Once SMTP works
and the templates carry the code, add `SUPABASE_EMAIL_CODES=true` to
`~/.config/fitone/supabase.env` and rebuild: the popup then shows a code box
and the button becomes "Email me a code". Paste this into Claude in Chrome:

```text
In my Supabase project "fit-one" (supabase.com, I'm signed in), update the
email sign-in so emails carry a one-time code as well as the link. Stop and
ask me before anything that costs money or deletes something.

1. Authentication > Sign In / Providers > Email: make sure "Confirm email"
   stays ON. Set "Email OTP Length" to 6 and "Email OTP Expiration" to 3600
   seconds (1 hour) if those fields exist. Save.
2. Authentication > Emails > Templates > "Confirm signup": keep the existing
   link, and add this line under it, then save:
   <p>Or enter this code in the Fit One app: <strong>{{ .Token }}</strong></p>
   Subject: "Confirm your Fit One account"
3. Same page, "Magic Link" template: keep the link, add under it, then save:
   <p>Your Fit One sign-in code: <strong>{{ .Token }}</strong></p>
   Subject: "Your Fit One sign-in code"
4. Do not change the Site URL or the Redirect URLs.
5. Tell me what you changed, and the exact OTP length shown.
```

Phone sign-in: the app already has it, switched off. It needs an SMS
provider in Authentication > Sign In / Providers > Phone (Twilio, Twilio
Verify, MessageBird, Vonage or Textlocal), which is paid per SMS; sending to
Indian numbers also needs a DLT-registered sender ID and template. Once it
works in Supabase, set `SUPABASE_PHONE_LOGIN=true` in
`~/.config/fitone/supabase.env` and rebuild.

## Free plan limits worth knowing

- 500 MB database, 1 GB file storage (progress photos), 50,000 monthly
  active users, 5 GB egress.
- A free project pauses after 7 days with no activity; open the dashboard
  and press Restore. Upgrade (Pro) before a public launch.
- The built-in email service sends only a few emails an hour; add custom
  SMTP before launch.
