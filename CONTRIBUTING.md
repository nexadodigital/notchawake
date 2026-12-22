# Contributing

Thanks for helping. NotchAwake is meant to stay small: it does one job, uses little memory and has no dependencies. For anything bigger than a bug fix, please open an issue before you write code, so you don't spend time on something that won't be merged.

## Build and test

    ./build.sh

This compiles the app, runs its self-test and installs it to `~/Applications`. Quit any running copy first.

| File | What's in it |
|---|---|
| `Sources/Awake.swift` | Keep-awake, lid-closed mode, end time, battery and heat stops |
| `Sources/Notch.swift` | The notch, the panel and Settings |
| `Sources/Light.swift` | Styles, colors and the glow |
| `Sources/main.swift` | App start and the self-test |

If you change a rule about when to stop or how time is shown, add a check to `selfTest()`.

## Check by hand

The self-test can't cover macOS itself. Before you open a pull request, check the parts you touched:

- `pmset -g assertions` lists NotchAwake while keep-awake is on, and not after.
- With lid-closed mode on, `pmset -g` shows `SleepDisabled 1`. It must go back to `0` after you turn keep-awake off, quit, or run `kill -9` on the app.
- The panel reads well in light and dark mode, and VoiceOver names every control.
- For lid changes: on battery with no monitor connected, the Mac runs with the lid shut and goes to sleep at the end time.

Say in the pull request what you tested, on which Mac and macOS version.

## Ground rules

- No polling. Use system notifications, or a timer set for the moment something changes.
- No network code.
- Never leave system sleep disabled. Every way out of the app has to restore it.

By contributing, you agree that your work is released under the [MIT license](LICENSE).
