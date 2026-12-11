/**
 * Supabase Edge Function (Deno runtime).
 *
 * Editor note: if TypeScript isn’t configured for Deno in your IDE, `Deno` may be
 * reported as undefined. This lightweight declaration is for type-checking only
 * and does not affect runtime behavior.
 */
declare const Deno: {
  env: { get(name: string): string | undefined };
  serve: (
    handler: (req: Request) => Response | Promise<Response>,
  ) => void;
};

import { corsHeaders, jsonResponse } from "../_shared/cors.ts";
import {
  escapeHtml,
  HttpError,
  requireString,
  validateEmail,
  validateOtp,
} from "../_shared/validate.ts";

type SendOtpRequest = {
  email?: unknown;
  otp?: unknown;
  userName?: unknown;
  timestamp?: unknown;
};

type ResendError = {
  message?: string;
  name?: string;
  statusCode?: number;
};

async function sendViaResend(params: {
  apiKey: string;
  from: string;
  to: string;
  subject: string;
  html: string;
}): Promise<{ id: string | null }> {
  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      "Authorization": `Bearer ${params.apiKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      from: params.from,
      to: [params.to],
      subject: params.subject,
      html: params.html,
    }),
  });

  const text = await res.text();
  let json: unknown = null;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    // keep as text
  }

  if (!res.ok) {
    const err = (typeof json === "object" && json)
      ? (json as { error?: ResendError }).error ?? json
      : { message: text || `HTTP ${res.status}` };
    throw new HttpError(
      502,
      `Resend error: ${
        typeof err === "string" ? err : (err as ResendError).message ?? "unknown"
      }`,
    );
  }

  const id = (typeof json === "object" && json && "id" in json)
    ? String((json as { id?: unknown }).id ?? "")
    : "";

  return { id: id.length ? id : null };
}

function buildOtpHtml(params: {
  appName: string;
  userName: string;
  otp: string;
  ttlMinutes: number;
  supportEmail?: string;
}): string {
  const { appName, userName, otp, ttlMinutes, supportEmail } = params;
  const safeName = escapeHtml(userName || "there");
  const safeOtp = escapeHtml(otp);

  return `<!doctype html>
<html>
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>${escapeHtml(appName)} - OTP</title>
  </head>
  <body style="margin:0;background:#f6f8fb;font-family:Arial,Helvetica,sans-serif;">
    <div style="max-width:560px;margin:0 auto;padding:24px;">
      <div style="background:#ffffff;border-radius:14px;overflow:hidden;border:1px solid #e9eef5;">
        <div style="padding:20px 22px;background:linear-gradient(135deg,#1f6feb,#6f42c1);color:#fff;">
          <div style="font-size:16px;font-weight:700;letter-spacing:0.2px;">${escapeHtml(appName)}</div>
          <div style="font-size:13px;opacity:0.9;margin-top:4px;">Password reset verification</div>
        </div>

        <div style="padding:22px;">
          <p style="margin:0 0 12px 0;font-size:14px;color:#111827;">Hello ${safeName},</p>
          <p style="margin:0 0 16px 0;font-size:14px;color:#374151;line-height:1.6;">
            Use the following one-time password (OTP) to reset your password. This code expires in <b>${ttlMinutes} minutes</b>.
          </p>

          <div style="text-align:center;margin:18px 0 18px 0;">
            <div style="display:inline-block;padding:14px 18px;border-radius:12px;background:#f3f4f6;border:1px solid #e5e7eb;font-size:26px;letter-spacing:6px;font-weight:700;color:#111827;">
              ${safeOtp}
            </div>
          </div>

          <p style="margin:0 0 10px 0;font-size:13px;color:#6b7280;line-height:1.6;">
            If you didn’t request a password reset, you can safely ignore this email.
          </p>

          ${
            supportEmail
              ? `<p style="margin:0;font-size:13px;color:#6b7280;line-height:1.6;">Need help? Contact <a href="mailto:${escapeHtml(
                  supportEmail,
                )}" style="color:#1f6feb;text-decoration:none;">${escapeHtml(
                  supportEmail,
                )}</a>.</p>`
              : ""
          }
        </div>

        <div style="padding:14px 22px;border-top:1px solid #eef2f7;font-size:12px;color:#9ca3af;">
          © ${new Date().getFullYear()} ${escapeHtml(appName)}. All rights reserved.
        </div>
      </div>
    </div>
  </body>
</html>`;
}

function getEnv(name: string): string | undefined {
  const v = Deno.env.get(name);
  return v && v.trim().length ? v.trim() : undefined;
}

Deno.serve(async (req) => {
  try {
    if (req.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: corsHeaders });
    }

    if (req.method !== "POST") {
      throw new HttpError(405, "Method not allowed");
    }

    const resendApiKey = getEnv("RESEND_API_KEY");
    if (!resendApiKey) {
      throw new HttpError(
        500,
        "Email provider is not configured (missing RESEND_API_KEY)",
        false,
      );
    }

    const from = getEnv("RESEND_FROM") ?? "MTI ClassTrack <noreply@mti.edu.eg>";
    const appName = getEnv("APP_NAME") ?? "MTI ClassTrack";
    const subject =
      getEnv("OTP_EMAIL_SUBJECT") ?? "Password Reset OTP - MTI ClassTrack";
    const supportEmail = getEnv("SUPPORT_EMAIL");
    const ttlMinutes = Number(getEnv("OTP_TTL_MINUTES") ?? "10") || 10;

    let payload: SendOtpRequest;
    try {
      payload = (await req.json()) as SendOtpRequest;
    } catch {
      throw new HttpError(400, "Invalid JSON body");
    }

    const email = requireString(payload.email, "email", { maxLen: 254 });
    const otp = requireString(payload.otp, "otp", { maxLen: 12 });
    const userName = requireString(payload.userName ?? "there", "userName", {
      maxLen: 80,
    });

    validateEmail(email);
    validateOtp(otp);

    const html = buildOtpHtml({
      appName,
      userName,
      otp,
      ttlMinutes,
      supportEmail,
    });

    const { id } = await sendViaResend({
      apiKey: resendApiKey,
      from,
      to: email,
      subject,
      html,
    });

    return jsonResponse({
      success: true,
      provider: "resend",
      id,
    });
  } catch (e) {
    if (e instanceof HttpError) {
      return jsonResponse(
        { success: false, error: e.message },
        { status: e.status },
      );
    }

    const msg = e instanceof Error ? e.message : String(e);
    return jsonResponse(
      {
        success: false,
        error: "Unexpected error",
        details: msg,
      },
      { status: 500 },
    );
  }
});

