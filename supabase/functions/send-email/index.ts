import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { Resend } from "https://esm.sh/resend@2.0.0";

import { corsHeaders, jsonResponse } from "../_shared/cors.ts";
import {
  escapeHtml,
  HttpError,
  requireString,
  validateEmail,
} from "../_shared/validate.ts";

type SendEmailRequest = {
  to?: unknown;
  subject?: unknown;
  body?: unknown;
  isHtml?: unknown;
};

function getEnv(name: string): string | undefined {
  const v = Deno.env.get(name);
  return v && v.trim().length ? v.trim() : undefined;
}

function wrapPlainTextAsHtml(appName: string, subject: string, body: string) {
  return `<!doctype html>
<html>
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>${escapeHtml(appName)}</title>
  </head>
  <body style="margin:0;background:#f6f8fb;font-family:Arial,Helvetica,sans-serif;">
    <div style="max-width:560px;margin:0 auto;padding:24px;">
      <div style="background:#ffffff;border-radius:14px;overflow:hidden;border:1px solid #e9eef5;">
        <div style="padding:18px 22px;background:#111827;color:#fff;">
          <div style="font-size:14px;font-weight:700;">${escapeHtml(appName)}</div>
        </div>
        <div style="padding:22px;">
          <div style="font-size:16px;font-weight:700;color:#111827;margin:0 0 10px 0;">${escapeHtml(
            subject,
          )}</div>
          <div style="font-size:14px;color:#374151;line-height:1.7;white-space:pre-wrap;">${escapeHtml(
            body,
          )}</div>
        </div>
      </div>
    </div>
  </body>
</html>`;
}

serve(async (req) => {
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

    let payload: SendEmailRequest;
    try {
      payload = (await req.json()) as SendEmailRequest;
    } catch {
      throw new HttpError(400, "Invalid JSON body");
    }

    const to = requireString(payload.to, "to", { maxLen: 254 });
    const subject = requireString(payload.subject, "subject", {
      minLen: 1,
      maxLen: 160,
    });
    const body = requireString(payload.body, "body", { minLen: 1, maxLen: 20000 });
    const isHtml = typeof payload.isHtml === "boolean"
      ? payload.isHtml
      : true;

    validateEmail(to);

    const html = isHtml ? body : wrapPlainTextAsHtml(appName, subject, body);

    const resend = new Resend(resendApiKey);
    const { data, error } = await resend.emails.send({
      from,
      to: [to],
      subject,
      html,
    });

    if (error) {
      return jsonResponse(
        { success: false, error: "Email send failed", details: error },
        { status: 502 },
      );
    }

    return jsonResponse({
      success: true,
      provider: "resend",
      id: data?.id ?? null,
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
      { success: false, error: "Unexpected error", details: msg },
      { status: 500 },
    );
  }
});

