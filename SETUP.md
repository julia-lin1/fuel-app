# Setup from your iPhone

You do these steps once, about 30 to 45 minutes total. After that, every code change builds in the cloud and shows up in TestFlight by itself.

Use Safari for the websites. Where a page is cramped, tap **aA → Request Desktop Website**.

---

## 1. Join the Apple Developer Program ($99/year)

1. Install **Apple Developer** from the App Store.
2. Open it → **Account** → sign in with your Apple ID → **Enroll Now**, then pay.
3. Approval is usually quick but can take up to 48 hours. Wait for the "Welcome" email before step 2.

## 2. Copy your Team ID

1. In Safari, go to **developer.apple.com/account** → **Membership details**.
2. Copy **Team ID** (10 characters, like `A1B2C3D4E5`) into a note. You'll paste it in step 6.

## 3. Register the app's ID

1. Go to **developer.apple.com/account/resources/identifiers** → **+**.
2. Choose **App IDs** → **App** → Continue.
3. Description: `Fuel`. Bundle ID: **Explicit**, `com.julialin.fuel` (or any reverse-domain name; it must be unique across Apple). Copy it into your note.
4. Under Capabilities, tick **HealthKit** → Continue → Register.

## 4. Create the app in App Store Connect

This makes a private listing so TestFlight has somewhere to put your builds. Nothing goes public.

1. Go to **appstoreconnect.apple.com** → **Apps** → **+** → **New App**.
2. Platform **iOS**. Name: something unique, like `Fuel by J`. App names have to be unique across Apple even if never published.
3. Primary language English, Bundle ID: the one from step 3, SKU: `fuel-personal`. User Access: Full Access → Create.

## 5. Make an API key for GitHub

This lets GitHub sign and upload builds for you.

1. App Store Connect → **Users and Access** → **Integrations** → **App Store Connect API** → **Team Keys** → **+** (or **Generate API Key**).
2. Name: `GitHub`. Access: **Admin**. GitHub needs Admin to create the signing certificate for you.
3. Copy the **Issuer ID** (top of the page) and the key's **Key ID** into your note.
4. Tap **Download**. You can only download it once. It saves `AuthKey_XXXX.p8` to the Files app → Downloads.
5. To copy its text, open **Files** → Downloads, long-press the file → **Rename**, and change `.p8` to `.txt`. Open it, Select All, then Copy. It starts with `-----BEGIN PRIVATE KEY-----`.

## 6. Give GitHub the keys

1. Go to **github.com/julia-lin1/fuel-app** → **Settings** → **Secrets and variables** → **Actions**.
2. On the **Secrets** tab, tap **New repository secret** three times:

| Name | Value |
|---|---|
| `ASC_KEY_ID` | Key ID from step 5 |
| `ASC_ISSUER_ID` | Issuer ID from step 5 |
| `ASC_KEY_P8` | The whole text of the .p8 file, including the BEGIN and END lines |

3. On the **Variables** tab, tap **New repository variable** twice:

| Name | Value |
|---|---|
| `TEAM_ID` | Team ID from step 2 |
| `BUNDLE_ID` | Bundle ID from step 3 |

4. Delete the `.txt` copy of the key from Files.

## 7. Build it

1. In the repo, go to **Actions** → **Build and ship to TestFlight** → **Run workflow** → **Run workflow**.
2. It takes about 10 to 15 minutes. A green check means it uploaded.
3. Apple then processes the build for another 5 to 30 minutes.

## 8. Install with TestFlight

1. App Store Connect → your app → **TestFlight** → **Internal Testing** → **+** → group name `Me`, and turn on **Enable automatic distribution**.
2. Add yourself as a tester.
3. Install **TestFlight** from the App Store and sign in with the same Apple ID. Fuel appears there → **Install**.

From now on, new builds land in TestFlight automatically, and GitHub rebuilds every two months so the 90-day TestFlight limit never runs out.

## 9. Connect Oura

1. Go to **developer.ouraring.com** (or cloud.ouraring.com → **API Applications**) → **New Application**.
2. Fill in a name (`Fuel`), your email, and any website and privacy URL. Your GitHub profile URL works, since this is just for you.
3. Redirect URI: `fuelapp://oura`
4. Scopes: **personal**, **daily**, **workout**. Save, then copy the **Client ID**. Fuel doesn't need the client secret.
5. In Fuel → **Goals** → **Oura**, paste the Client ID → **Connect Oura** → approve.

Oura API access needs an active Oura Membership. The sign-in lasts about 30 days; when it expires, tap **Reconnect Oura**.

If Oura won't accept `fuelapp://oura` as a redirect URI, tell Claude. The fix is a tiny redirect page, and the app already has an Advanced field for a different redirect URI.

## 10. Optional: AI meal estimates and coach

1. Go to **console.anthropic.com** → **API Keys** → **Create Key**, and add a little credit.
2. In Fuel → **Goals** → **AI estimates and coach**, paste it → **Save key**. It's stored in your phone's Keychain.

Without a key, you type calories yourself and the Coach tab stays off.

---

## Good to know

- **Your data stays on your phone.** Food and workouts are in the app; food also goes to Apple Health. Deleting the app deletes its log.
- **GitHub minutes.** Private repos on GitHub Free get 2,000 Actions minutes a month, and Mac builds count 10×, so about 15 builds a month. That's plenty, but don't run builds in a loop.
- **Apple Health.** The first launch asks for permission. To change it later: **Settings → Health → Data Access & Devices → Fuel**.
