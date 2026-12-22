# Privacy policy

Last updated: December 22, 2026

NotchAwake is published by Nexado Digital LTD. It collects no data. It has no accounts, analytics, ads or crash reporting, and its code makes no network connections.

## What stays on your Mac

- **Your settings:** whether the screen stays on, whether lid-closed mode is on, and your style and color. There is also a marker that lid-closed mode was active, used to restore normal sleep after a crash. macOS keeps these in the app's preferences (`com.nexado.notchawake`).
- **The lid-closed rule**, if you approve it: the file `/etc/sudoers.d/notchawake`, which contains your numeric user ID and the two commands it allows.
- **A login item**, if you turn on Open at Login.

macOS also keeps its own system logs, which can show when NotchAwake kept the Mac awake or changed the sleep setting. The app doesn't read or send them.

## What it reads

To know when to stop, NotchAwake checks the battery level, power source, lid position, connected displays and the Mac's heat state. It uses these in the moment and doesn't save them.

## Your password

Lid-closed mode needs an administrator password once. macOS shows that prompt and handles the password. NotchAwake never receives it.

## Removing everything

The [uninstall steps](README.md#uninstall) delete the app, its settings and the rule.

## GitHub

The code and issue tracker are hosted on GitHub. If you visit or post there, [GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement) applies, and issues are public.

## Changes

Changes to this policy appear in this file, and its history shows every earlier version. Ask privacy questions in the [issue tracker](https://github.com/nexadodigital/notchawake/issues), and leave out anything personal, because issues are public.
