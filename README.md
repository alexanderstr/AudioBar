# AudioBar

A native Swift macOS menu bar visualizer for system audio, including music playing in Spotify or YouTube. Audio is processed locally; the app does not save recordings or transmit audio.

## Features

- Two stacked stereo level meters, with 36 segments per channel.
- A 16-column menu bar spectrum analyzer.
- A larger 32-column spectrum popover with segmented green-to-red gradients, fading trails, and a subtle reflection.
- Left-click opens the popover. Right-click opens settings and the View submenu: both visualizers, stereo levels, or spectrum.
- Adjustable sensitivity and a remembered menu bar view.

## Requirements

macOS 13 or later and Apple's Command Line Tools (Swift compiler and macOS SDK). The app has been built locally on Apple Silicon; Intel builds are not yet verified.

## Build and run

```sh
./build.sh
open build/AudioBar.app
```

Move the app into your Applications folder before granting permissions if you plan to keep using it there.

On first launch, allow AudioBar under **System Settings → Privacy & Security → Screen & System Audio Recording**, then quit and reopen the app. ScreenCaptureKit is used for audio capture; the app does not register a video output or use the microphone.

The build script uses an ad-hoc local signature. Rebuilding changes its identity and can invalidate a saved permission entry even when the switch remains enabled. If necessary, remove AudioBar from that list, add the newly built app again, enable it, and relaunch. Distribution signing and notarization are not configured.

## Tests

```sh
./test.sh
```

The tests cover level scaling, envelope timing, stereo isolation, frequency-band mapping, FFT amplitude normalization, and silence. They do not test live macOS audio permissions or UI interaction.

## Signal processing

The stereo meters use independent mean-square envelopes with 10 ms attack and 300 ms release time constants, mapped to a −48 to 0 dB scale. Peak indicators hold for 0.7 seconds. These meters are not certified VU or PPM instruments.

The spectrum uses an 8192-sample Hann-windowed FFT with 50% overlap and 32 logarithmic bands from 40 Hz to 16 kHz. Each band uses its strongest FFT bin. The stronger value from the two channels is retained per band to avoid phase cancellation. Adjacent bands combine for the 16-column menu bar view. Display range is −66 to 0 dB before the sensitivity offset.

System audio levels may be captured before the hardware output-volume control, so reducing speaker volume does not necessarily reduce the displayed level.
