<h1 align="center">NotchAwake</h1>

<p align="center">Stops your MacBook from sleeping, even with the lid closed.<br>Click the notch to turn it on.</p>

<p align="center"><img src="docs/overview.png" width="890" alt="NotchAwake in light and dark mode: running for 2 hours, running until a chosen time, the Settings page, the three notch styles (light, coffee icon, icon and time left) and the five colors (orange, green, blue, pink, purple)"></p>

<p align="center"><a href="#install">Install</a> · <a href="#use">Use</a> · <a href="#how-lid-closed-mode-works">How it works</a> · <a href="#uninstall">Uninstall</a></p>

Close the lid and your Mac sleeps, which stops whatever it was doing. NotchAwake keeps it running until a time you pick, then lets it sleep again. It was made for leaving coding agents running while traveling, and works for any long job.

- Runs for 1 hour, 2 hours, until a set time, or until you turn it off.
- Works with the lid closed, on battery, with no external monitor.
- Shows a light, a coffee cup or the time left at the notch.
- Stops at 20% battery, or if the Mac runs hot with the lid closed.
- About 27 MB of memory. No network connections, no tracking.

Free and open source.

## Requirements

- A Mac with Apple silicon (M1 or later)
- macOS 26 or later
- Apple's free command line tools, version 26 or later. You don't need the full Xcode app.

So far it has been tested on one Mac: an M5 MacBook on macOS 27.2.1. If you run it on something else, please [open an issue](https://github.com/nexadodigital/notchawake/issues) and say how it went.

## Install

There is no ready-made download yet, so you build the app on your own Mac. It takes one command, and you don't need to know how to code.

1. Open **Terminal** (press Command-Space, type `Terminal`, press Return).
2. Install Apple's command line tools. If you already have them, this just says so.

       xcode-select --install

3. Once that has finished, download and build NotchAwake:

       git clone https://github.com/nexadodigital/notchawake.git
       cd notchawake
       ./build.sh

4. Open it:

       open ~/Applications/NotchAwake.app

The controls appear below the notch. There is no Dock icon or menu bar icon.

### Update

Quit NotchAwake first. Then, in the `notchawake` folder:

    git pull
    ./build.sh
    open ~/Applications/NotchAwake.app

If **Open at Login** stops working after an update, turn it off and on again.

## Use

Click the notch to open the controls, and click it again to close them. If no screen with a notch is active, open NotchAwake again from Spotlight.

| Control | What it does |
|---|---|
| **1 hr**, **2 hr**, **∞** | Turns keep-awake on for that long. ∞ means until you turn it off. |
| **Custom** | Lets you pick an end time. A time that has already passed means tomorrow. |
| **Keep Screen On** | Stops the screen turning off. Leave it off to save battery; your apps keep running either way. |
| **Run with Lid Closed** | Keeps the Mac running when you shut the lid. Asks for an administrator password the first time. |
| **Settings** | Style and color at the notch, and **Open at Login**. |

### Before you close the lid and go

- **Internet.** Anything that needs a connection still needs one, so join your phone's hotspot first.
- **Heat.** A working Mac gets warm. Give it some air; a tight bag is a bad place for it.
- **Prompts.** A coding agent that stops to ask for permission will wait until you're back.

## How lid-closed mode works

macOS ignores ordinary keep-awake requests when the lid closes. The way around that is a system setting that only an administrator can change:

    pmset -a disablesleep 1

NotchAwake turns this on while lid-closed mode is active and sets it back to `0` afterwards. So that it can do this without asking every time, your one-time password adds a small rule at `/etc/sudoers.d/notchawake`. The rule lets your user account run two exact commands without a password, `pmset -a disablesleep 0` and `pmset -a disablesleep 1`, and nothing else. Your password goes to macOS; the app never sees it.

If NotchAwake crashes or is force-quit, a small helper process puts normal sleep back. `disablesleep` isn't described in Apple's `pmset` manual, so a future macOS update could break this mode. Ordinary keep-awake doesn't depend on it.

## Troubleshooting

**The Mac won't sleep any more.** This can happen after a sudden power loss in lid-closed mode. Open NotchAwake once, or run:

    sudo pmset -a disablesleep 0

**Lid-closed mode won't turn on.** The rule covers only the user account that set it up. On a shared Mac, remove it with `sudo rm /etc/sudoers.d/notchawake`, then switch the option on again from your own account.

**A menu bar icon is hidden behind the coffee cup.** Choose **Coffee Icon** or **Light** in Settings. Both take less room.

**It clashes with another keep-awake app.** Use one lid-closed tool at a time, because they all change the same system setting.

## Uninstall

Turn off **Open at Login** in Settings and quit NotchAwake. Then run:

    sudo pmset -a disablesleep 0
    sudo rm -f /etc/sudoers.d/notchawake
    rm -r ~/Applications/NotchAwake.app
    defaults delete com.nexado.notchawake

## Contributing

Bug reports and small, focused changes are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md). Report security problems privately, as described in [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE). Copyright (c) 2026 Nexado Digital LTD.

Questions? Ask in the [issue tracker](https://github.com/nexadodigital/notchawake/issues).
