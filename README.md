# MouseFlip

A tiny menu bar app to replace LinearMouse for two things:

- **Reverse mouse scrolling**: only the vertical axis, and only for wheel mice (discrete scroll events). Trackpad and Magic Mouse keep natural scrolling.
- **Universal back/forward**: the side buttons (3/4) become navigation swipes in apps that ignore them (Apple apps, Firefox, Opera, ForkLift). Every other app gets the raw button event.

Menu: Enabled, the two features, Launch at login (turned on at first launch), Quit. The event tap only listens to the event types that are switched on; with everything off there is no tap at all.

Permission: only Accessibility (needed for an active event tap). Signing with a Developer ID keeps the grant across rebuilds.

```sh
make install   # build, sign, copy to /Applications, launch
```
