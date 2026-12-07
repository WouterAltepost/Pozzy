# Deploying Pozzy to Railway

Two services from the one GitHub repo (WouterAltepost/Pozzy), Railway project `pozzy`.
This is what was actually done on 2026-09-14. Repeat it for a fresh environment.

Live URLs:
- api: https://api-production-c9d96.up.railway.app (health: `/api/health`)
- web: https://web-production-e418d.up.railway.app

## Prerequisites

- Supabase project with Auth (email + password) and the single user created.
- Railway account linked to GitHub with access to the repo. Railway CLI installed and logged in (`railway whoami`).
- Alembic migration applied to the Supabase database from your machine. Railway has no release step:

```
cd api && source .venv/bin/activate
flask --app app db upgrade
python seeds.py
```

## 1. Create the services (dashboard clicks)

1. Railway dashboard > project `pozzy` > **+ New** (top right) > **GitHub Repo** > `WouterAltepost/Pozzy`.
   If the repo is not listed, click **Configure GitHub App** and grant access first.
2. Click the new service card > **Settings** > rename to `api`.
3. **Settings > Source > Add Root Directory** > `api`. Branch `main`.
4. **Settings > Networking > Public Networking > Generate Domain**. Note the URL.
5. Repeat 1 to 4 for a second service named `web`, root directory `web`.

Build and start need no dashboard config, the repo carries them:
- `api/.python-version` (3.12), `api/requirements.txt`, `api/Procfile`
  (`gunicorn "app:create_app()" --bind 0.0.0.0:$PORT --workers 1 --threads 4`), `api/railway.json` (healthcheck `/api/health`).
- `api/railpack.json`: apt packages for the runtime image. Pango, HarfBuzz subset and DejaVu fonts for WeasyPrint (weekly report PDF, plan 0c). Debian 13 package names; `"..."` keeps Railpack's own list. Locally WeasyPrint needs `brew install pango`.
- Weekly report email: `RESEND_API_KEY`, `REPORT_EMAIL_FROM`, `REPORT_EMAIL_TO` on the api service. Check the pipeline inside the deployed image with `railway ssh --service api python scripts/report_email_smoke.py --send` (a sample PDF) or `... --live --send` (last week's real report, one Claude call, nothing stored). Both emails are marked "(test)". The report model is `CLAUDE_MODEL_REPORT` (unset means `claude-opus-5-5`).
- `web/railway.json`: build `npm run build` only, start `npm start` (`serve -s dist -l $PORT`). Railpack already runs `npm install` from the lockfile in its own install step and mounts a cache inside `node_modules`; a `npm ci` in the build command deletes that mount and fails with `EBUSY rmdir node_modules/.vite` on every build.

The first deploy of each service fails or crashes because the variables are not set yet. That is expected:
`api` exits with `Missing required environment variables: ...` by design.

## 2. Set variables (CLI, from the local .env)

From the repo root, with `.env` filled in:

```
railway link -p pozzy -e production -s api
set -a && source .env && set +a
railway variables -s api --skip-deploys \
  --set "DATABASE_URL=$DATABASE_URL" \
  --set "SUPABASE_URL=$SUPABASE_URL" \
  --set "SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY" \
  --set "SUPABASE_JWT_SECRET=$SUPABASE_JWT_SECRET" \
  --set "SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_urlsafe(48))')" \
  --set "TZ=$TZ" \
  --set "FLASK_ENV=production" \
  --set "WEB_ORIGIN=https://<web domain>" \
  --set "ANTHROPIC_API_KEY=$ANTHROPIC_API_KEY" \
  --set "CLAUDE_MODEL_FAST=$CLAUDE_MODEL_FAST" \
  --set "CLAUDE_MODEL_SMART=$CLAUDE_MODEL_SMART" \
  --set "ICLOUD_USERNAME=$ICLOUD_USERNAME" \
  --set "ICLOUD_APP_PASSWORD=$ICLOUD_APP_PASSWORD" \
  --set "MAIL_ACCOUNTS_JSON=$MAIL_ACCOUNTS_JSON" \
  --set "RUN_SCHEDULER=1"
railway variables -s web --skip-deploys \
  --set "VITE_SUPABASE_URL=$SUPABASE_URL" \
  --set "VITE_SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY" \
  --set "VITE_API_BASE=https://<api domain>"
railway redeploy -s api -y
railway redeploy -s web -y
```

`MAIL_ACCOUNTS_JSON` contains quotes and spaces; `set -a && source .env` mangles it. Set that one from Python instead so the value never passes through a shell:

```
python3 -c "import subprocess; v=[l.split('=',1)[1].rstrip('\n') for l in open('.env') if l.startswith('MAIL_ACCOUNTS_JSON=')][0]; subprocess.run(['railway','variables','-s','api','--skip-deploys','--set','MAIL_ACCOUNTS_JSON='+v])"
```

`PORT` and `RAILWAY_ENVIRONMENT` are injected by Railway. `FLASK_ENV=production` or `RAILWAY_ENVIRONMENT` stops the API from loading a `.env` file.
Dashboard alternative: service > **Variables** > **Raw Editor**, paste the same `KEY=value` lines.

## 3. Verify

```
curl https://<api domain>/api/health      # {"data":{"status":"ok","db":true,...},"error":null}
curl -i https://<api domain>/api/me       # 401 envelope
railway deployment list -s api            # latest SUCCESS
```

Open the web URL, log in with the Supabase user. Home shows your email, health `connected`, four areas.
Devtools > Network: requests go to the api domain with `Authorization: Bearer` and return 200.

## Gotchas

- `DATABASE_URL` must be the **Transaction pooler** string from Supabase > Connect (host `aws-1-eu-west-1.pooler.supabase.com`, port 6543, user `postgres.<ref>`). The direct host `db.<ref>.supabase.co` is IPv6 only and not reliable from Railway.
- `WEB_ORIGIN` must match the browser origin exactly: scheme + host, no path, no trailing slash. Wrong value shows as CORS errors in the browser while curl still works.
- `VITE_*` values are baked in at build time. Changing them needs a redeploy of `web`.
- Changing the root directory in the dashboard triggers a deploy. The `npm error EBUSY ... node_modules/.vite` failure is not a race; it is `npm ci` colliding with Railpack's cache mount (see above).
- Commits that only touch files outside `api/` or `web/` (docs) do not trigger deploys, because of the root directory setting.
- The CLI link is stored per directory. `railway status` shows which project the folder points at; relink with `railway link -p pozzy`.

## 4. iOS app (TestFlight)

The iPhone app in `ios/` is not on Railway; it ships through TestFlight (plan section 0b). Commits under `ios/` trigger no Railway deploy.

One time, in this order:
1. Xcode > Settings > Accounts: sign in with the developer Apple ID (team `9752MHU3V4`). Or create an App Store Connect API key (Users and Access > Integrations, role Admin) and export `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_PATH`; keep the `.p8` outside the repo.
2. `UPLOAD=0 ios/scripts/testflight.sh` once: archives, registers the bundle id `com.wouteraltepost.pozzy` and creates the profiles.
3. App Store Connect > Apps > + > New App: iOS, any free name (the home screen shows "Pozzy" from the build either way), English, bundle id `com.wouteraltepost.pozzy`, SKU `pozzy`.
4. TestFlight tab: create an internal group, add yourself. Install the TestFlight app on the iPhone.

Every build: `ios/scripts/testflight.sh`. It archives with a fresh build number (`yyyymmddHHMM`) and uploads; the build shows in TestFlight after processing. Builds are internal only (no App Review) and expire after 90 days.

`ios/Config/Secrets.xcconfig` (gitignored) holds the API base, Supabase URL and anon key; copy `Secrets.example.xcconfig`. `//` starts a comment in xcconfig, so URLs are written `https:/$()/host`.
