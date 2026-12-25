import { NextRequest, NextResponse } from "next/server";
import { isConfigured, supabaseServer } from "../../../lib/supabase/server";

export const dynamic = "force-dynamic";
const products = new Set(["headquarters", "magic", "shopspace"]);
const rpcNames = {
  begin: "suite_begin_link",
  status: "suite_link_status",
  revoke: "suite_revoke_link",
} as const;
function response(body: object, status = 200) {
  return NextResponse.json(body, { status, headers: { "Cache-Control": "no-store" } });
}

export async function POST(request: NextRequest) {
  if (!isConfigured()) return response({ error: "Service not configured." }, 503);
  try {
    if (Number(request.headers.get("content-length") || 0) > 2048) {
      return response({ error: "Invalid request." }, 400);
    }
    const raw = await request.text();
    if (raw.length > 2048) return response({ error: "Invalid request." }, 400);
    const body = JSON.parse(raw);
    if (!body || typeof body !== "object" || typeof body.app !== "string" ||
        !products.has(body.app) || typeof body.proof !== "string" ||
        !/^[A-Za-z0-9_-]{43}$/.test(body.proof) ||
        !["begin", "status", "revoke"].includes(body.action)) {
      return response({ error: "Invalid request." }, 400);
    }
    const db = await supabaseServer();
    const { data, error } = await db.rpc(rpcNames[body.action as keyof typeof rpcNames], {
      p_app: body.app, p_proof: body.proof,
    });
    if (error || !data || typeof data !== "object") {
      return response({ error: "Connection service unavailable." }, 503);
    }
    return response(data);
  } catch {
    return response({ error: "Connection service unavailable." }, 503);
  }
}
