// Reading requests and writing JSON answers, shared by the HTTP routes.

export const MAX_BODY = 32 * 1024;

export class BadRequest extends Error {}

export async function readJson(request: Request): Promise<Record<string, unknown>> {
  const length = Number(request.headers.get("Content-Length") ?? 0);
  if (length > MAX_BODY) throw new BadRequest("body too large");
  const text = await request.text();
  if (text.length > MAX_BODY) throw new BadRequest("body too large");
  try {
    const body = JSON.parse(text);
    if (body && typeof body === "object") return body as Record<string, unknown>;
  } catch {
    // Falls through.
  }
  throw new BadRequest("expected a JSON object");
}

export function string(body: Record<string, unknown>, key: string, max = MAX_BODY): string {
  const value = body[key];
  if (typeof value !== "string" || value.length === 0 || value.length > max) throw new BadRequest(`missing ${key}`);
  return value;
}

export function json(body: unknown, headers: Record<string, string> = {}, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...headers },
  });
}
