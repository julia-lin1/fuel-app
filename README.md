# Fuel

**Use it now, free:** open **https://julia-lin1.github.io/fuel-app/** in Safari → Share → **Add to Home Screen**. Setup steps are in [web/README.md](web/README.md). The native iPhone app below needs the $99 Apple Developer Program.

A personal iPhone app: log food, sync recovery from Oura, compare calories eaten with calories burned, and get a plan for the rest of the day toward your goal. It's installed through TestFlight and never published to the App Store.

**First time? Follow [SETUP.md](SETUP.md).**

## What it does

- **Today:** calories left against your target, eaten vs. burned bars, deficit or surplus, Oura sleep score, readiness, stress and steps, and a 7-day view. Pull down to refresh.
- **Log:** describe a meal for an AI estimate, or type the calories yourself. Add workouts. Swipe left to delete. Food is also saved to Apple Health.
- **Coach:** 3 to 5 concrete steps for the rest of the day, based on intake, burn, sleep, readiness, stress and your goal.
- **Goals:** goal, pace and body stats give a calorie target (Mifflin-St Jeor × activity, never below 1,200) and a protein target. This tab also holds your Oura, Apple Health and AI connections.

## Where burned calories come from

1. Oura's `total_calories` (resting + active) if Oura has it for the day.
2. Otherwise Apple Health active + resting energy.
3. Otherwise estimated resting burn for the time of day, plus Oura active calories.

Workouts you add by hand are added on top. Oura-detected workouts are already in Oura's total.

## How it's built

- SwiftUI + SwiftData, iOS 17+. No server: data stays on the phone.
- Oura API v2 with the client-side OAuth flow (client ID only, ~30-day token kept in the Keychain).
- HealthKit reads active and basal energy, and writes dietary energy, protein, carbs and fat.
- Anthropic Messages API with your own key, kept in the Keychain (`claude-haiku-5-5` for estimates, `claude-sonnet-5-5` for the coach).
- `project.yml` → XcodeGen makes the Xcode project. There's no `.xcodeproj` in the repo.
- `.github/workflows/ios.yml` runs on GitHub's macOS 26 runners:
  1. compile check on every push, no Apple account needed;
  2. a signed archive and upload to TestFlight once the Apple secrets are set;
  3. a rebuild on the 1st of every other month, so the 90-day TestFlight limit never lapses.

```
Fuel/
  FuelApp.swift          app entry, tabs, refresh on open
  AppState.swift         selected day, goals, Oura sync, Health cache
  Core/                  Day helpers, SwiftData models, calorie math
  Services/              Oura, HealthKit, Anthropic, Keychain
  Views/                 Today, Log, Coach, Goals
```
