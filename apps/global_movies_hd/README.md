# 全球影视 HD

Android-first Flutter app for discovering current films and TV, searching metadata, and opening verified official/legal watch providers.

## Current MVP
- Chinese-language dark streaming-style interface.
- TMDB-powered trending, now-playing, upcoming, TV-on-air and search catalogs.
- API key is entered by the user in Settings and stored locally on the device.
- Movie/TV detail pages with TMDB watch-provider links where available.
- Provider links open the provider's official destination; this app does not scrape, proxy, or redistribute unauthorized streams.
- Video player dependency is included for future direct-play sources that are explicitly licensed and supplied as direct media URLs.

## Configure metadata
Create a TMDB account and obtain an API Read Access Token or v3 API key, then enter it in Settings. The app never embeds a private API key in source control.

## Build
GitHub Actions workflow: `.github/workflows/global-movies-hd-android.yml`.
The workflow generates the Android Gradle scaffold, builds a release APK, and uploads it as an artifact.

## Important
TMDB provides metadata and availability links, not a universal direct video feed. HD/4K playback is only shown when a source actually provides a compatible, authorized stream. Availability depends on country and provider.
