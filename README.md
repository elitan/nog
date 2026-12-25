<img src="docs/icon.png" width="96" alt="">

# Nog

*Nog* is Swedish for "enough". It's a small macOS menu bar app for people who have trouble leaving their computer.

Click the moon, say when you'll be back, and your screen locks until then. Your agents and other running work aren't stopped, as long as the Mac stays awake.

<img src="docs/leave.png" width="480" alt="The leave card: 2 hours, a plan and what to resume with">

![The lock screen, showing the plan you wrote](docs/locked.png)

## How it works

- **Leave:** type `45m`, `2h`, `18:30`, `tomorrow 9`, `mon` or `3 jan 9:00`, up to 14 days ahead. You get 10 seconds to undo.
- **Plan:** what you'll do instead becomes the headline on the lock screen.
- **Resume with:** your next step is saved and shown when you're back.
- **Daily schedule (optional):** lock at the same time every day. It can't be changed from 2 hours before you stop.

## If you really need to unlock

Click **Emergency**. Nog spends 45 seconds reminding you why you left. Then you say what you need to do and pick how long: 5, 15, 30 or 60 minutes. The time left shows in the menu bar, and then it locks again.

![Reminder during the wait](docs/emergency.png)
![Saying what you need to do, and for how long](docs/unlock.png)

Nog adds friction. It isn't a security lock, and someone determined can get around it.

## Install

You need macOS 14 or later and Apple's command line tools (`xcode-select --install`).

```sh
git clone https://github.com/elitan/nog.git
cd nog
./install.sh
```

This builds Nog, puts it in `~/Applications` and starts it at login. If it's force-quit, it starts again.

**Before your first long break**, try a `10m` one, including Undo and Emergency.

To remove it, along with its settings:

```sh
./uninstall.sh
```

If the lock ever gets stuck, run `uninstall.sh` over SSH from another device.

## Privacy

Nog makes no network requests. Your plans and unlock reasons stay in the app's preferences on your Mac.

## Development

`./build.sh` builds `Nog.app`. This runs the checks and renders every screen to a folder without locking anything:

```sh
mkdir -p shots && Nog.app/Contents/MacOS/Nog --selftest shots
```

To redraw the icon:

```sh
swift tools/icon.swift Nog.iconset && iconutil -c icns Nog.iconset
```
