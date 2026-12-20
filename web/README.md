# Fuel web app (free, no Mac)

Live at **https://julia-lin1.github.io/fuel-app/**, published by `.github/workflows/pages.yml` whenever `web/` changes.

## Install on iPhone

1. Open the link in **Safari** → **Share** → **Add to Home Screen** → **Add**.
2. Open **Fuel** from your home screen. Do the rest of the setup there: the home-screen app keeps its own storage, separate from Safari.

## Connect Oura

1. Go to **developer.ouraring.com** (or cloud.ouraring.com → **API Applications**) → **New Application**.
2. Redirect URI: `https://julia-lin1.github.io/fuel-app/`, exactly as shown in Fuel → Settings.
3. Scopes: **personal**, **daily**, **workout**. Save and copy the **Client ID**. You don't need the secret.
4. In Fuel → **Settings**, paste the Client ID → **Connect Oura** → approve.
5. If Oura opens the sign-in in Safari instead of the app, you'll see a **Copy code** screen. Copy it, open Fuel from the home screen → Settings → **I have a code to paste**.

The sign-in lasts about 30 days. When it expires, tap **Reconnect Oura**. Oura API access needs an active Oura Membership.

## Optional: AI estimates and coach

Create a key at **console.anthropic.com**, then paste it in Settings. It's stored only on your phone and billed to your Anthropic account.

## Your data

Everything (food, workouts, goals, keys) is stored on your phone, in the home-screen app's storage. Nothing goes to GitHub. Use **Settings → Back up or move your log → Copy backup** now and then, and paste the backup into a note.
