# AudioBar build prompt

This is a consolidated reconstruction of the final requirements developed during the project, not a verbatim original prompt.

---

Build AudioBar, a lightweight native macOS menu bar app in Swift that visualizes the audio output of the Mac, including Spotify and YouTube. Use Apple's native frameworks and support macOS 13 or later. No separate IDE should be required to build it: provide command-line build and test scripts.

## Audio and privacy

Capture system audio directly, rather than using the microphone. Process audio locally without saving recordings or transmitting data. Request the macOS permission needed for audio capture, provide access to the relevant System Settings page, and show useful capture status and retry controls.

## Menu bar display

Provide three display modes, selected through a right-click contextual menu:

1. Both stereo level meters and a small spectrum analyzer.
2. Stereo level meters only.
3. Spectrum analyzer only.

Remember the selected mode and resize the menu bar item to fit. Mark the active mode in the menu. Left-click must open or close an expanded spectrum popover, not cycle through modes.

The stereo level meters should be two stacked horizontal bars, left channel above right channel, each with 36 narrow segments. They fill from right to left as the signal grows. Use a smooth green-to-yellow-to-orange-to-red progression, faint unlit segments, and subtle glow. Preserve independent channel levels.

Use defined signal processing rather than arbitrary animation sensitivity: independent mean-square envelopes, a 10 ms attack time constant, a 300 ms release time constant, a fixed −48 to 0 dB display scale, and a peak marker held for 0.7 seconds before falling. These are practical digital meters; do not claim certified VU or PPM compliance. Provide sensitivity offsets of −6, 0, +6, and +12 dB.

The small spectrum should use 16 vertical frequency columns, bass on the left and treble on the right, with a bottom-to-top green-to-red gradient.

## Expanded spectrum popover

On left-click, open a roughly 480 × 300 pixel panel underneath the menu bar item. Close it when clicked again or when clicking outside. Start with a spectrum-only panel.

Match the appearance of a classic segmented audio spectrum display:

- Black background.
- 32 logarithmically spaced frequency columns from approximately 40 Hz to 16 kHz.
- Narrow horizontal segments within each column.
- Green at the bottom, passing through yellow and orange to red at the top.
- Bright live columns with fast rise and smoother fall.
- Dim colored afterglow left above each column when it falls. Fade those segments independently and more slowly than the live level; this must be an area of lingering shade, not just a single peak line.
- A subtle vertically compressed mirrored reflection below the columns, fading into black.
- Minimal title and frequency labels.

Use an 8192-sample Hann-windowed FFT with 50% overlap. Analyze stereo channels independently and combine their band strengths without phase cancellation. Use the strongest FFT-bin amplitude in each band, normalized for the window. Combine adjacent bands for the 16-column menu bar display. Map the spectrum to a fixed −66 to 0 dB range before the sensitivity offset. Base animation timing on elapsed time, not frame count, and avoid unnecessary drawing when the popover is hidden.

## Controls and delivery

The contextual menu should include View, Pause/Resume, Sensitivity, Retry audio capture, Audio permission settings, and Quit.

Package the code as a clean repository with Swift sources, an app Info.plist, build and test scripts, and a README explaining installation, permissions, signal processing, and limitations. Exclude build caches, app binaries, secrets, and unrelated files. Document that locally ad-hoc-signed rebuilds can invalidate saved capture permissions, and that production distribution needs a stable signing identity and notarization.

Test dB mapping, gain offsets, envelope timing independent of buffer sizes, stereo separation, frequency-band mapping, FFT amplitude normalization, and silence. Clearly distinguish automated processing tests from live permission and UI checks.
