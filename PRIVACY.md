# desktopcloth Privacy Policy

Last updated: 3 December 2026

This policy covers desktopcloth, a macOS app by Semicolon Consulting.

## What desktopcloth collects

Nothing. desktopcloth doesn't collect, send, share or sell any data about you or your Mac. It has no analytics and no advertising. The only third-party code is [Sparkle](https://sparkle-project.org), the open-source updater in the copy from GitHub, set up as described below.

## Checking for updates

The copy of desktopcloth from the Mac App Store has no network access. The App Store updates it.

The copy downloaded from GitHub can update itself, using Sparkle. When you choose Check for Updates, and about once a week unless you turn off Check for Updates Automatically in the menu, in Settings or when Sparkle asks, it downloads a small list of the latest release (the appcast) from desktopcloth's GitHub releases. If you choose to install an update, it downloads the new version from there too. The requests say only which version of desktopcloth and of Sparkle you have; Sparkle's optional system profile is turned off. Like any web request, it reaches GitHub from your internet address; GitHub's own [privacy statement](https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement) covers that. desktopcloth sends nothing else.

## What stays on your Mac

- **Your settings:** the cloth style you chose, whether the desktop was covered when you quit, whether you've seen the welcome window, and, in the GitHub copy, Sparkle's update settings: when it last checked, any version you chose to skip, and whether to check and install automatically. They're stored in desktopcloth's own sandbox folder on your Mac. If you turn on Open at Login, macOS keeps that in its own list of login items.
- **Your time zone:** for wallpapers that change with the sun, desktopcloth works out where the sun is from your Mac's time zone. It doesn't use Location Services, and nothing is sent anywhere.
- **Wallpaper folder access:** if you allow desktopcloth to read the folder your wallpaper is in, it keeps a bookmark to that folder so it doesn't ask again. It reads the wallpaper only to draw it on your screen. The picture never leaves your Mac.

## Deleting your data

Quit desktopcloth, then move the app and the folder `~/Library/Containers/com.semicolonc.desktopcloth` to the Trash. That removes your settings and the wallpaper folder access.

## Changes

Changes to this policy are published in this file. Its history is on [GitHub](https://github.com/semicolonconsulting/desktopcloth/commits/main/PRIVACY.md).

## Contact

Questions about privacy: [open an issue](https://github.com/semicolonconsulting/desktopcloth/issues) on GitHub.
