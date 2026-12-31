export type ServiceToken = { origin: string; id: string; secret: string };

export function accessOrigin(server: unknown): string | null {
  if (typeof server !== "string" || !/^https:\/\/[^\/\\@%?#\s\x00-\x1f\x7f]+\/?$/i.test(server)) {
    return null;
  }
  try {
    return new URL(server).origin;
  } catch {
    return null;
  }
}

export function validToken(value: unknown, origin: string): value is ServiceToken {
  const t = value as Partial<ServiceToken> | null;
  return t?.origin === origin && [t.id, t.secret].every(
    (part) => typeof part === "string" && /^[\x21-\x7e]{1,4096}$/.test(part),
  );
}

export function requestOrigin(raw: string): string | null {
  try {
    const url = new URL(raw);
    if (url.username || url.password) {
      return null;
    }
    if (url.protocol === "wss:") {
      url.protocol = "https:";
    }
    return url.protocol === "https:" ? url.origin : null;
  } catch {
    return null;
  }
}

// Always strip previously applied values, including Chromium's redirect copies.
export function accessHeaders(
  headers: Record<string, string>, url: string, token?: ServiceToken,
): Record<string, string> {
  const result = { ...headers };
  for (const name of Object.keys(result)) {
    if (/^cf-access-client-(id|secret)$/i.test(name)) {
      delete result[name];
    }
  }
  if (token && requestOrigin(url) === token.origin && validToken(token, token.origin)) {
    result["CF-Access-Client-Id"] = token.id;
    result["CF-Access-Client-Secret"] = token.secret;
  }
  return result;
}
