<p align="center">
  <img src="assets/hero.png" alt="Using a DualShock 4 for predictive typing on macOS" width="400">
</p>

<h1 align="center">DS4Predictive</h1>

<p align="center">Use your DualShock 4 as a predictive keyboard and trackpad on macOS.</p>

<p align="center">
  <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white" alt="Swift 5.9+">
  <img src="https://img.shields.io/badge/macOS-13%2B-000000?logo=apple" alt="macOS 13+">
  <img src="https://img.shields.io/badge/dependencies-zero-brightgreen" alt="Zero third-party dependencies">
</p>

DS4Predictive is a native macOS menu bar application that combines adaptive controller-based text input with the multitouch trackpad functionality of [DS4Trackpad](https://github.com/scrntprcrz/DS4Trackpad).

Its local statistical language engine predicts characters and words from the current text context. No cloud services, external dependencies, or LLMs are required.

## Features

- Adaptive character mapping across the D-pad and face buttons
- Up to eight contextual word suggestions
- Prefix trie, bigrams, trigrams and character-level prediction
- Spanish word completion using macOS spelling dictionaries
- Custom UTF-8 corpus import and optional personal vocabulary learning
- Floating keyboard overlay that does not steal editor focus
- Cursor movement, clicking, dragging and configurable multitouch gestures
- USB and Bluetooth HID support
- Native menu bar application with fully local processing

## Getting started

Requires macOS 13 or later, Swift 5.9 or later, Xcode or Xcode Command Line Tools, and a Sony DualShock 4.

```sh
git clone https://github.com/scrntprcrz/DS4Predictive.git
cd DS4Predictive
./scripts/build-app.sh
open dist/DS4Predictive.app
```

Connect your controller via USB or Bluetooth. Grant Accessibility permission in System Settings and Input Monitoring if requested. Enable the predictive keyboard from the menu bar; it starts disabled by default. Close DS4Trackpad if it is already running to avoid duplicate mouse events.

For Bluetooth pairing, hold SHARE and PS until the controller light flashes, then select it in macOS Bluetooth settings.

The application is signed locally with an ad hoc signature and is not notarized. macOS may require permissions to be granted again after rebuilding.

## Controls

| Input | Action |
| --- | --- |
| D-pad | Select one of four predicted characters |
| △ ○ × □ | Select one of four predicted characters |
| R1 (hold) | Select from up to eight word suggestions |
| L1 | Backspace |
| L2 / R2 | Space |
| Left stick | Arrow-key navigation |
| L3 / R3 | Character pagination |
| Touchpad (one finger) | Move cursor |
| Tap / physical click | Left click |
| Press and move | Drag |
| Two-finger gestures | Configurable scroll, zoom and rotation |
| OPTIONS (hold) | Right click |

## Prediction engine

The engine ranks characters and words using the current prefix and up to two preceding words. A weighted trie supports prefix completion, while bigrams and trigrams provide contextual scoring. A character-level backoff model supports unfamiliar prefixes.

The initial corpus is a small Spanish demonstration dataset. Additional vocabulary comes from installed macOS spelling dictionaries and optional user-imported UTF-8 text files (approximately 2 MB total limit).

The application uses Accessibility to read the focused text field and native keyboard events to insert text. Word suggestions are disabled when the text context cannot be read reliably.

## Architecture

| Component | Responsibility |
| --- | --- |
| `PredictiveCore/LanguageEngine.swift` | Word prediction and adaptive character ranking |
| `PredictiveCore/DS4Report.swift` | USB/Bluetooth HID decoding and input routing |
| `DS4Predictive/SystemInput.swift` | Accessibility and keyboard events |
| `DS4Predictive/AccessoryApp.swift` | Menu bar, overlay and application coordination |
| `DS4Predictive/OriginalTrackpad/` | Trackpad, gestures, HID service and settings |

The predictive keyboard and trackpad share a single HID input service. The original gesture and pointer logic is retained.

## Testing

```sh
swift test
./scripts/test-trackpad.sh
```

## Privacy

Predictions and corpus processing take place locally. Personal vocabulary learning is disabled by default. If enabled, learned words and context are stored in UserDefaults, which is not encrypted. Avoid enabling it when entering sensitive information.

Accessibility fields identified as secure are not read. The application does not install a global keylogger.

## Project status

Experimental. The existing project documentation reports tests of the prediction engine, synthetic HID reports and trackpad logic. Physical controller behavior, editor compatibility, typing speed and latency have not been independently verified here. Native zoom and rotation depend on the active application. DualSense is not supported.

## Related project

Trackpad functionality is based on [DS4Trackpad](https://github.com/scrntprcrz/DS4Trackpad). See [UPSTREAM.md](UPSTREAM.md) for the source provenance and integration details.
