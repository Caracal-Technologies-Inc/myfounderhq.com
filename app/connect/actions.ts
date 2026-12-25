"use server";
import { redirect } from "next/navigation";
import { isConfigured, supabaseServer } from "../../lib/supabase/server";

function target(app: string, request: string, message?: string) {
  const params = new URLSearchParams({ app, request });
  if (message) params.set("message", message);
  return "/connect?" + params.toString();
}
function valid(app: string, request: string) {
  return ["headquarters", "magic", "shopspace"].includes(app) && /^[0-9a-f]{64}$/.test(request);
}
function values(form: FormData) {
  return { app: String(form.get("app") || ""), request: String(form.get("request") || "") };
}
export async function connectSignIn(form: FormData) {
  const { app, request } = values(form);
  if (!valid(app, request)) redirect("/connect");
  if (!isConfigured()) redirect(target(app, request, "unavailable"));
  const email = String(form.get("email") || "").trim();
  const password = String(form.get("password") || "");
  if (!email || !password) redirect(target(app, request, "signin"));
  const db = await supabaseServer();
  const { error } = await db.auth.signInWithPassword({ email, password });
  if (error) redirect(target(app, request, "signin"));
  redirect(target(app, request));
}
export async function approve(form: FormData) {
  const { app, request } = values(form);
  if (!valid(app, request)) redirect("/connect");
  const db = await supabaseServer();
  const { data: { user } } = await db.auth.getUser();
  if (!user) redirect(target(app, request, "signin"));
  const { data, error } = await db.rpc("suite_approve_link", { p_app: app, p_hash: request });
  if (error || data !== true) redirect(target(app, request, "expired"));
  redirect("/connect?approved=1");
}
export async function changeAccount(form: FormData) {
  const { app, request } = values(form);
  if (!valid(app, request)) redirect("/connect");
  const db = await supabaseServer();
  await db.auth.signOut({ scope: "local" });
  redirect(target(app, request));
}
export async function revoke(form: FormData) {
  const id = String(form.get("id") || "");
  if (!/^[0-9a-f]{64}$/.test(id)) redirect("/connect");
  const db = await supabaseServer();
  const { data: { user } } = await db.auth.getUser();
  if (!user) redirect("/login");
  const { data, error } = await db.rpc("suite_owner_revoke", { p_hash: id });
  redirect(error || data !== true ? "/connect?message=revoke" : "/connect");
}
