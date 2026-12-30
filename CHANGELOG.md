# StayLit

## Changelog

### Unreleased

### v1.8.4 (2026-12-30)

- fixed "Do not pulse the menu bar icon while active" in Advanced settings ticking itself again when you unticked it, so the pulse could not be turned back on in 1.8.3

### v1.8.3 (2026-12-29)

- the menu bar icon no longer pulses by default, because the pulse used about 19 % CPU for as long as StayLit was active. Turn it on in Advanced settings. If you turned the pulse on yourself before, it stays on
- the pulse now changes 10 times a second instead of 20, which halves its CPU use. The fade is slightly less smooth
- for a static black icon, choose Menu Bar Icon Color › Dark in General settings and leave the pulse off

### v1.8.2 (2026-12-19)

- with "Stay awake when the lid is closed" on, StayLit now turns the built-in display off when the lid closes and when the charger is connected or removed with the lid closed. Before, the display could stay lit under the lid. It is left on while an external display is connected

### v1.8.1 (2026-12-19)

- fixed "Stay awake when the lid is closed" never asking for its permission when another app had added a password-free `sudo` rule. The Mac then still slept with the lid closed

### v1.8.0 (2026-12-01)

- added a temperature cut-off in the Battery settings, on by default. StayLit turns off when macOS reports the chosen heat level (Warm, Hot or Very Hot), and does not start while the Mac is that hot
- the battery cut-off now takes any whole percent from 5 % to 95 %, typed or on the slider. It applies only on battery power, and now also when StayLit starts below the level
- a notification says why StayLit turned off when the temperature or battery cut-off ends a session
- fixed the battery monitor reading power source data after it was released
- fixed "Stay awake when the lid is closed" not working on power without an external display. StayLit now asks for the one-time permission on power too, not only on battery
- StayLit now shows a notification when the lid setting is on but the Mac can still sleep with the lid closed, for example because the permission was declined
- changing the lid setting now applies to a running session at once, instead of at the next activation

### v1.7.1 (2026-11-17)

- fixed a second activation leaving the earlier `caffeinate` process running after StayLit was turned off
- fixed the timer state changing off the main thread, and a crash when a running timer was released
- fixed the `activate` URL and Shortcuts action leaving the icon inactive while the Mac was kept awake, and made it reject negative or non-numeric durations
- fixed switching back to a user session starting an indefinite session that nobody asked for
- fixed external display detection, which read uninitialized values and ended the session in clamshell mode with an external main display
- fixed the launch at login setting not reporting its change
- the battery-mode permission is now one file per user, `/etc/sudoers.d/staylit-<user name>`, so a second user no longer replaces the first user's rule
- the ad-hoc signed app no longer carries the library validation exception

### v1.7.0 (2026-11-15)

- added a "Stay awake when the lid is closed" advanced setting. On power it uses `caffeinate -s`. On battery it turns on `pmset disablesleep` after a one-time administrator permission, and a watchdog turns it off again when the session ends or the app crashes. Battery mode needs the non-sandboxed Direct build
- the menu bar and app icons are now a desktop computer
- added a "Menu Bar Icon Color" drop-down in the General settings with White (default), Dark and Follow System
- the screen of the menu bar icon pulses while StayLit is active, and the monitor body stays steady. A white icon pulses black and a dark icon pulses white. The fade changes 20 times a second at every speed, so it looks smooth, and it pauses while the displays sleep. The pulse stops when macOS Reduce Motion is on, and an Advanced setting turns it off. A custom icon fades as a whole instead
- added a "Pulse Duration" drop-down in the General settings with 0.5, 1, 2 (default), 3 and 5 seconds for one pulse cycle
