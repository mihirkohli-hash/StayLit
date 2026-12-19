# StayLit

StayLit is a small menu bar utility for macOS 12 and newer. It keeps your Mac from going to sleep for a set time, or until you turn it off. On a MacBook that is plugged in, it can also keep the Mac awake with the lid closed.

## Installation

There are no prebuilt releases yet. Build the app from source with Xcode.

To build the Direct app and install it on your own Mac, run `make install-local`. It copies `StayLit.app` to `/Applications`, signs it ad hoc for local use and starts it. This build turns off library validation so macOS accepts the embedded Sparkle framework. Do not share a build made this way. A shareable build needs signing with an Apple Developer ID.

## How does it work?

The app is a small wrapper around Apple's `caffeinate` command line utility. All current versions of macOS ship with this tool by default. You can read the manual page [here](https://web.archive.org/web/20140604153141/https://developer.apple.com/library/mac/documentation/Darwin/Reference/ManPages/man8/caffeinate.8.html).

### Does it work on a MacBook with a closed lid?

Yes, if you turn on **Stay awake when the lid is closed** in the Advanced settings.

* **How:** `caffeinate -s` keeps the Mac awake with the lid closed only on power and with an external display connected. For every other case, StayLit turns on the hidden `SleepDisabled` power setting with `pmset`. That needs administrator rights. The first time you activate StayLit with this setting on, it asks for your administrator password once. It then adds a rule in `/etc/sudoers.d/staylit-<your user name>` (dots in the name become underscores) that lets your user run only `pmset -a disablesleep 0` and `pmset -a disablesleep 1` without a password.
* **Turning it off again:** a small watchdog process turns `SleepDisabled` off when you deactivate StayLit, when the timer ends, when StayLit quits, and when StayLit crashes. If a logout stops the watchdog, StayLit turns the setting off the next time it starts. You can always run `sudo pmset -a disablesleep 0` yourself.
* **Removing the permission:** run `sudo rm /etc/sudoers.d/staylit-<your user name>`. Older versions used `/etc/sudoers.d/staylit`, which you can remove the same way.
* **Without the permission:** the session still runs, but a closed lid can put the Mac to sleep. StayLit shows a notification once per launch when this happens, unless the Mac is on power with an external display, where `caffeinate -s` is enough.
* **Changing the setting:** a running session restarts with the new setting and keeps its end time.
* **Build limits:** `SleepDisabled` only works in the Direct build, which does not use the App Sandbox. A sandboxed build cannot run `sudo`, so it stays on `caffeinate -s` and needs power and an external display.
* **Built-in display:** with `SleepDisabled` on, the built-in display can stay lit under the lid, for example after you connect or remove the charger. StayLit turns it off a few seconds after the lid closes and after each charger change, using `pmset displaysleepnow`. It leaves the display alone while an external display is connected. If your Mac locks when the display turns off, it asks for your password when you open the lid.
* **Risks:** a closed Mac that stays awake gets hot and drains its battery. Do not leave it in a bag or other enclosed space.
* **Safety cut-offs:** StayLit turns itself off, and lets the Mac sleep, when the Mac gets too hot or the battery runs low. Set both in Settings › Battery:
  * **Temperature:** on by default. macOS reports heat as a level (Warm, Hot or Very Hot), not in degrees, and StayLit stops at the level you pick. The default is Hot, where macOS already slows the Mac down to cool it.
  * **Battery level:** any whole percent from 5 % to 95 %. It applies only on battery power, and also when you start StayLit below that level.
  * StayLit does not start while either limit is already reached, and a notification says why.

## Releasing

GitHub Actions tests the app on every push to `main` and builds a disk image when the tests pass. Download it from the run's artifacts. Every release gets the disk image as a download, together with a `.sha256` checksum file.

1. While you work, add each user-visible change under `### Unreleased` in `CHANGELOG.md`.
2. Run `make prepare-release VERSION=1.7.0`. It turns the unreleased notes into the notes of that version, adds a fresh `### Unreleased` section and sets the version number. It does not run git.
3. Review the changes, commit them and push to `main`.
4. Start the release in one of two ways:
   * Run `git tag v1.7.0 && git push origin v1.7.0`. The workflow creates the release with the notes of that version from the changelog.
   * Or publish a release for that tag in GitHub. It keeps the notes you wrote, and the workflow adds the files to it.

Either way the workflow checks that the tag matches the app version before it publishes anything.

The image is signed ad hoc and not notarized, so macOS asks for confirmation the first time the app opens. A shareable release needs signing with an Apple Developer ID.

## Is this dangerous?

This utility will not harm your Mac because it is based on an official command line tool by Apple. **BUT** there is no guarantee of any kind, so use this tool **AT YOUR OWN RISK**.

## Contribution Guidelines

If you plan to contribute to the project, please read the [Contribution Guidelines](./CONTRIBUTING.md) first.

## License

StayLit is licensed under the [MIT license](./LICENSE). Parts of it come from other MIT-licensed software. Their copyright notices are in [NOTICE](./NOTICE).
