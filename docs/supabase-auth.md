# Caracal Technologies shared authentication

The operational parent is **Caracal Technologies Inc.** The products MyFounderHQ,
MAGIC Business Suite, and ShopSpace.ai share the Caracal Supabase project
`aiuklhpftgqdgnwvmryz` (Canada Central). They retain independent desktop
release channels.

Vercel configuration:
- `NEXT_PUBLIC_SUPABASE_URL`: the Caracal project URL
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`: the Caracal project publishable key, never a service-role or secret key
- `NEXT_PUBLIC_SITE_URL`: `https://myfounderhq.com`

In the Caracal project set Authentication → URL Configuration's Site URL to
`https://myfounderhq.com` and allow `https://myfounderhq.com/auth/callback`.
Create or sign into the Caracal account; accounts in the old separate Supabase
project are not automatically migrated.

## Connected applications

On either Profile or Connected Apps inside each desktop app, choose
**Connect MyFounderHQ account**. The desktop creates a cryptographically random
scoped link proof. Only its hash and product identifier appear in the browser
approval URL. The browser authenticates with Supabase, displays the signed-in
account and verification code, and requires an explicit authorization.
The desktop checks the result and persists its per-installation credential
outside the app bundle. The credential can only check or revoke this connection;
it is not a Supabase session, refresh token, or password.

All three apps can authorize the same account regardless of any future
app-specific login email. Installation status is checked locally; account-link
status is checked against Caracal's backend. Each installation can be
disconnected independently from the desktop or from
`https://myfounderhq.com/connect`.

The private database schema uses hashed link proofs, explicit role grants,
RLS denying direct table access, owner-controlled approval and revocation,
and ten-minute approval requests. The schema snapshot is in
`supabase/suite_account_connections.sql`. The shared Flutter package is
`packages/core_desktop`.

This connection layer does not migrate or synchronize product workspace data.
Future data-sharing APIs must separately authorize and scope applicable access.
