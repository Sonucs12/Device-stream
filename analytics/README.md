# DeviceStream installation analytics

Optional Cloudflare Workers + D1 analytics. No Firebase, login, or new mobile SDK.
It measures **opted-in installations**, not people or verified downloads. Each
installation gets a random ID stored in application support, retained through
normal updates. Reinstalling or clearing app data can generate another ID.
Reports contain only ID, OS (Android/Windows), and build number. D1 stores a hash
of the ID, platform, last reported build, and first/last UTC report dates.
IP addresses are used transiently by Cloudflare for approximate abuse limiting;
the Worker does not store them in D1 or log report bodies. Cloudflare handles
normal network metadata. No device names, hardware IDs, shared files, screenshots
or clipboard contents are collected. Reports are attempted only on foreground
launch/resume or settings changes with consent; successful reports occur at most
once per UTC day, failed reports retry no more than hourly at those opportunities.
Disabling statistics stops future reports, not historical aggregate counts.

## One-time setup

1. In [Cloudflare](https://dash.cloudflare.com/), open **Workers & Pages** and
   create/enable a workers.dev subdomain if prompted. In **D1**, create a database
   named `devicestream-analytics`. Copy its database ID and your account ID.
2. Create a scoped Cloudflare API token with **Account / Workers Scripts / Edit**
   and **Account / D1 / Edit**, restricted to the intended account. Never use your
   global API key. Generate a separate random admin token (at least 32 characters).
3. In this GitHub repository, go to **Settings > Secrets and variables > Actions**.
   Under **Secrets**, add:
   - `CLOUDFLARE_API_TOKEN`
   - `ANALYTICS_ADMIN_TOKEN` (your private dashboard password)
   
   Under **Variables**, add:
   - `CLOUDFLARE_ACCOUNT_ID`
   - `CLOUDFLARE_D1_DATABASE_ID`
4. Open **Actions > DeviceStream analytics > Run workflow**, check deploy and run.
   It tests the Worker, applies D1 migrations, deploys it and sets the private
   dashboard token. Copy the HTTPS Worker URL printed by Wrangler.
5. Add one more repository **Variable**, `ANALYTICS_URL`, with the origin only
   (for example `https://devicestream-analytics.YOUR-SUBDOMAIN.workers.dev`).
   Do not include a path or token. Run **Build and Release** again to include
   the endpoint in the APK and Windows packages. Without this variable analytics
   is disabled and the privacy switch is hidden.
6. Install an updated build and turn on **Settings > Privacy > Share installation
   statistics**. Open the Worker URL in your browser and enter the admin token.
   The dashboard displays total opted-in installations, active today / 7 / 30 days,
   platform breakdown, and builds reported in the last 30 days. The dashboard
   never stores the token in browser storage or URLs.

The ingestion route is public by design; a secret bundled into a distributed
app would not be a secret. Rate limits and strict payload validation help reduce
abuse, but do not establish genuine app usage or prevent determined fake IDs.
Cloudflare quotas and costs still apply. Stats queries scan the installations
table; fetch only when you want to review it, not on a timer.

## Local development

Node 22+:
```sh
cd analytics
node --test test/*.test.mjs
```

You can also deploy manually with Wrangler after replacing the database ID
placeholder locally, logging in, applying migrations to DB with --remote, and
setting ADMIN_TOKEN using wrangler secret put. Never commit real secrets.
