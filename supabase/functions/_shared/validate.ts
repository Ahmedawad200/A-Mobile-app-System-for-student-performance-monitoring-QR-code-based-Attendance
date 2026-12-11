export class HttpError extends Error {
  readonly status: number;
  readonly expose: boolean;
  constructor(status: number, message: string, expose = true) {
    super(message);
    this.status = status;
    this.expose = expose;
  }
}

export function requireString(
  value: unknown,
  fieldName: string,
  opts: { minLen?: number; maxLen?: number } = {},
): string {
  if (typeof value !== "string") {
    throw new HttpError(400, `Missing or invalid '${fieldName}'`);
  }
  const s = value.trim();
  if (opts.minLen != null && s.length < opts.minLen) {
    throw new HttpError(400, `'${fieldName}' is too short`);
  }
  if (opts.maxLen != null && s.length > opts.maxLen) {
    throw new HttpError(400, `'${fieldName}' is too long`);
  }
  return s;
}

export function validateEmail(email: string): void {
  // Intentionally simple; avoids rejecting valid-but-rare addresses.
  if (!email.includes("@") || email.length < 6) {
    throw new HttpError(400, "Invalid email address");
  }
}

export function validateOtp(otp: string): void {
  if (!/^\d{6}$/.test(otp)) {
    throw new HttpError(400, "Invalid OTP (expected 6 digits)");
  }
}

export function escapeHtml(input: string): string {
  return input
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

