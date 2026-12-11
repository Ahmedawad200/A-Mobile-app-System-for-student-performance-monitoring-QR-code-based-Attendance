# How to Send Real OTP Emails

The app can send password-reset OTP emails in three ways:

1. **Supabase Edge Function** (recommended if you use Supabase)
2. **SendGrid** from the app (no backend needed)
3. **Simulation** (default when nothing is configured; no real email)

---

## Option A: SendGrid (easiest – no server)

### 1. Get a SendGrid API key

1. Sign up at [sendgrid.com](https://sendgrid.com).
2. Go to **Settings → API Keys → Create API Key**.
3. Name it (e.g. “ClassTrack OTP”), choose **Restricted Access**, enable **Mail Send → Full Access**.
4. Copy the key (starts with `SG.`). You won’t see it again.

### 2. Configure the app

Open **`lib/services/email/otp_email_config.dart`** and set:

```dart
const String sendGridApiKey = 'SG.your_actual_key_here';
const String sendGridFromEmail = 'noreply@yourdomain.com';  // verified sender in SendGrid
const String sendGridFromName = 'MTI ClassTrack';
```

**Important:** Do not commit real API keys. For production, use environment variables or `--dart-define` and read them in code instead of hardcoding.

### 3. Verify sender in SendGrid

In SendGrid: **Settings → Sender Authentication**. Verify the email/domain you use in `sendGridFromEmail`, or use Single Sender Verification.

### 4. Run the app

On startup, the app reads `otp_email_config.dart`. If `sendGridApiKey` is not empty, it sets `OTPEmailSender.httpConfig` and OTP emails are sent via SendGrid. No Supabase function needed.

---

## Option B: Supabase Edge Function

Use this if you prefer to send email from your Supabase project (e.g. with Resend, Mailgun, or SMTP).

### 0. Good news: functions are already included in this repo

This repository already includes:

- `supabase/functions/send-otp-email/index.ts` (used by the Flutter app)
- `supabase/functions/send-email/index.ts` (used by `EmailSender.sendCustomEmail`)

So you mainly need to **set secrets** and **deploy**.

### 1. Create the function

In your Supabase project:

```bash
supabase functions new send-otp-email
```

> If you already have the repo function code, you can skip `functions new` and just deploy.

### 2. Implement the handler

Edit `supabase/functions/send-otp-email/index.ts` (or the path your project uses). Example using **Resend**:

```ts
import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { Resend } from "https://esm.sh/resend@2.0.0";

const resend = new Resend(Deno.env.get("RESEND_API_KEY"));

serve(async (req) => {
  try {
    const { email, otp, userName } = await req.json();
    const { data, error } = await resend.emails.send({
      from: "MTI ClassTrack <noreply@yourdomain.com>",
      to: [email],
      subject: "Password Reset OTP - MTI ClassTrack",
      html: `Hello ${userName}, your OTP is <strong>${otp}</strong>. It expires in 10 minutes.`,
    });
    if (error) return new Response(JSON.stringify({ error }), { status: 400 });
    return new Response(JSON.stringify({ success: true }), {
      headers: { "Content-Type": "application/json" },
      status: 200,
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: String(e) }), { status: 500 });
  }
});
```

Set the `RESEND_API_KEY` secret in Supabase (Dashboard → Edge Functions → Secrets). Deploy the function. The Flutter app already calls `send-otp-email`; if the function returns 200, the email is considered sent.

### 2.5. Secrets you must set (recommended)

In Supabase Dashboard → **Edge Functions → Secrets**, set:

- `RESEND_API_KEY`: your Resend API key
- `RESEND_FROM`: e.g. `MTI ClassTrack <noreply@yourdomain.com>`
- `APP_NAME`: e.g. `MTI ClassTrack` (optional)
- `SUPPORT_EMAIL`: e.g. `support@yourdomain.com` (optional)
- `OTP_TTL_MINUTES`: e.g. `10` (optional)

### 3. Optional: use the app’s HTML template

The Flutter app generates HTML in `EmailTemplateGenerator.generateOTPEmail(otp, userName)`. You can either:

- Send that HTML from the Edge Function (e.g. pass it in the request body), or  
- Build similar HTML in the function (as in the example above).

---

## Option C: Simulation (default)

If you do **not** set a SendGrid API key and do **not** deploy `send-otp-email`, the app uses the built-in simulation: it “sends” in code only and does not deliver a real email. Use this for local development.

---

## Summary

| Goal                    | Action |
|-------------------------|--------|
| Send real OTP with no backend | Option A: set `sendGridApiKey` in `otp_email_config.dart`. |
| Send from Supabase      | Option B: deploy `send-otp-email` and set Resend/Mailgun env. |
| Dev only, no real email | Option C: leave config empty; simulation is used. |

Config file: **`lib/services/email/otp_email_config.dart`**.  
OTP sender logic: **`lib/services/email/otp_email_sender.dart`**.
