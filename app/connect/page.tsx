import Link from "next/link";
import { isConfigured, supabaseServer } from "../../lib/supabase/server";
import { approve, changeAccount, connectSignIn, revoke } from "./actions";

export const dynamic = "force-dynamic";
const names: Record<string, string> = {
  headquarters: "MyFounderHQ",
  magic: "MAGIC Business Suite",
  shopspace: "ShopSpace.ai",
};
const messages: Record<string, string> = {
  signin: "Sign-in failed. Check your email and password.",
  expired: "This connection request has expired or is no longer available. Start again in the desktop app.",
  unavailable: "The account service is temporarily unavailable.",
  revoke: "The connection could not be revoked.",
};
type ConnectedLink = { id: string; product: string; approved_at: string };
export default async function Connect({ searchParams }: {
  searchParams: Promise<{ app?: string; request?: string; message?: string; approved?: string }>;
}) {
  const params = await searchParams;
  const app = typeof params.app === "string" ? params.app : "";
  const request = typeof params.request === "string" ? params.request : "";
  const pending = Object.prototype.hasOwnProperty.call(names, app) && /^[0-9a-f]{64}$/.test(request);
  const message = typeof params.message === "string" ? messages[params.message] : undefined;
  const configured = isConfigured();
  const db = configured ? await supabaseServer() : null;
  const user = db ? (await db.auth.getUser()).data.user : null;
  const valid = pending && user && db
    ? (await db.rpc("suite_approval_info", { p_app: app, p_hash: request })).data === true
    : false;
  const linksResponse = !pending && user && db ? await db.rpc("suite_owner_links") : null;
  const links: ConnectedLink[] = Array.isArray(linksResponse?.data)
    ? linksResponse.data.filter((link: ConnectedLink) => Object.prototype.hasOwnProperty.call(names, link.product))
    : [];

  return <main className="auth-screen" style={{ padding: 24 }}>
    <section className="auth-card" style={{ maxWidth: 560, width: "100%" }}>
      <div className="auth-logo">CARACAL <span>TECHNOLOGIES</span></div>
      <p className="auth-kicker">CONNECTED APPLICATIONS</p>
      {message && <div role="status" className="auth-alert">{message}</div>}
      {!configured ? <><h1>Connection service unavailable</h1><p>Try again later.</p></>
      : pending ? <>
        <h1>Connect {names[app]}</h1>
        <p>Confirm this code matches the one shown in your desktop app.</p>
        <p style={{ fontSize: 25, fontWeight: 750, letterSpacing: 4 }}>{request.substring(0, 8).toUpperCase()}</p>
        {user ? valid ? <>
          <p>Authorize this installation to see your Caracal account and the other apps you have connected.</p>
          <p>Signed in as <strong>{user.email}</strong></p>
          <form action={approve}>
            <input type="hidden" name="app" value={app}/><input type="hidden" name="request" value={request}/>
            <button className="action" type="submit">Authorize {names[app]}</button>
          </form>
          <form action={changeAccount} style={{ marginTop: 10 }}>
            <input type="hidden" name="app" value={app}/><input type="hidden" name="request" value={request}/>
            <button className="action secondary" type="submit">Use another account</button>
          </form>
        </> : <p>This request is unavailable. Start a new connection from the desktop app.</p>
        : <>
          <p>Sign in to your Caracal account using your MyFounderHQ credentials.</p>
          <form action={connectSignIn}>
            <input type="hidden" name="app" value={app}/><input type="hidden" name="request" value={request}/>
            <label htmlFor="suite-email">Email address</label>
            <input id="suite-email" className="input" type="email" name="email" required autoComplete="email"/>
            <label htmlFor="suite-password">Password</label>
            <input id="suite-password" className="input" type="password" name="password" required autoComplete="current-password"/>
            <button className="action" type="submit">Sign in</button>
          </form>
          <p>New account? <Link href="/login" target="_blank">Create your account</Link>, then return and refresh this page.</p>
        </>}
      </> : <>
        <h1>{params.approved === "1" ? "Application authorized" : "Your connected applications"}</h1>
        {params.approved === "1" && <p>Return to the desktop app. It will finish connecting automatically.</p>}
        {user ? <>
          <p>Signed in as <strong>{user.email}</strong></p>
          {linksResponse?.error ? <p>Could not load connections.</p> :
            links.length === 0 ? <p>No activated connections yet.</p> :
            <div style={{ display: "grid", gap: 12 }}>
            {links.map(link => <div key={link.id} style={{ border: "1px solid #8885", padding: 12, borderRadius: 10, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
              <strong>{names[link.product]}</strong>
              <form action={revoke}><input name="id" type="hidden" value={link.id}/><button type="submit" className="action secondary">Disconnect</button></form>
            </div>)}
            </div>}
          <p><Link href="/">Return to MyFounderHQ</Link></p>
        </> : <Link href="/login">Sign in</Link>}
      </>}
    </section>
  </main>;
}
