# Manual

## Set up

You need a Mac with Xcode, signed in to your Apple account, and [xcodegen](https://github.com/yonaskolb/XcodeGen). The iPhone needs iOS 26. To build it yourself, change the team and bundle IDs in `project.yml`.

1. `tools/install.sh` builds the app and installs it. The iPhone has to be plugged in or on the same Wi-Fi.
2. Open it, and allow Apple Health, notifications and the camera.
3. In Settings, enter what your phone weighs, with its case and anything else on it. A kitchen scale is best.

## Weigh yourself

- Hold the phone upright and point it at the display. A red outline shows what it's reading.
- It saves when the number has held for a second, then goes to the main screen. **Undo** takes it back.
- Pinch to zoom, from 2× to 10×. It remembers.
- The cross skips to the main screen. The keyboard is for typing a weight, and nothing comes off that one.
- More than 2 kg from your latest average, it asks first.
- The camera button on the main screen weighs you again. That replaces today's weight, if this app saved it.

## The chart and the log

- Swipe the chart to move in time. Tap a day to see its numbers, and again to let go.
- **Average:** follows your weight and where it's heading, so it doesn't lag behind. Each day is then evened out with the three weeks after it, so recent days still move a little as new weights come in.
- **kg/week:** how much the average moved over the last 14 days, halved.
- The fill is between the average and where it stood at the left edge of the chart.
- With several weights in a day, the latest counts.
- Tap a weight in the log to correct or delete it. Apple Health only allows that for the ones this app saved.

## Limits

- It reads three digits, the last one after the decimal point: up to 99.9 kg on the display.
- Reminders are planned 30 days ahead, so they stop if you don't open the app for a month.
- A weight saved by another app cancels the day's reminder only once you open this one.

## Change it

- `tools/test.sh` tests the logic, reading the display, and saving to Apple Health in a simulator.
- `tools/pictures.sh` runs through a morning with made-up weights and a drawn scale, and leaves the pictures in `build/pictures`.
- Where the digits are on the display is in `Layout`, in `Core/Sources/ScaleCore/Reader.swift`.
