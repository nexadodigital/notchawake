# Security

## Report a problem

Please don't open a public issue. Use [private vulnerability reporting](https://github.com/nexadodigital/notchawake/security/advisories/new) on GitHub, and include the macOS version and the steps to reproduce it.

Only the latest version gets fixes.

## What to look at

The sensitive part is lid-closed mode, in `Sources/Awake.swift`. After one administrator prompt it installs `/etc/sudoers.d/notchawake`:

    #<your user ID> ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1

- The rule names full paths and exact arguments, with no wildcards. It lets any program running as your user turn system sleep on or off, and gives no other root access.
- The file is checked with `visudo -c` before it is moved into place. It is owned by root with mode `0440`.
- Nothing the user types becomes part of the commands run as root.

To remove the rule, run `sudo rm /etc/sudoers.d/notchawake`.
