# CameraTrack

A Mac app that tracks your hands through the camera and turns finger movements into live activities.
Video is processed on the Mac and is never saved or sent anywhere.

## Run

```sh
xcodegen generate
xcodebuild -project CameraTrack.xcodeproj -scheme CameraTrack -derivedDataPath build build
open build/Build/Products/Debug/CameraTrack.app
```

Or open `CameraTrack.xcodeproj` in Xcode and press Run. Allow camera access when asked.

## Controls

Switch activity or press a button by holding a fingertip over it, or by clicking it.

| Activity | How to play |
|----------|-------------|
| Sketch | Pinch thumb and index to draw. Hold an open palm to clear. |
| 3D Shapes | Pinch empty space and draw: circle → ball, square → box, triangle → cone, line → rod, other outline → prism. Pinch a solid to grab and throw it. Point to poke, fist to bat. Gravity: Earth, Moon, Zero-G. |
| Guitar | Touch a chord with one hand, sweep a fingertip across the strings with the other. |
| Drums | Strike down onto a pad with an index finger. |
| Theremin | Left–right is pitch, height is volume, a fist is silent. |

The mouse works as a stand-in fingertip (button held = pinch).

## Limits

- One webcam has no true depth. Depth while holding a solid is estimated from how large your hand looks.
- Camera and processing add a short delay. Drums predict the strike 40 ms ahead to offset part of it.
- Good, even light and a plain background track best.

## Layout

- `HandCore/`: gesture, shape, instrument and synth logic, with tests (`cd HandCore && swift test`)
- `App/`: camera and Vision tracking, activities, 3D physics (RealityKit), audio, UI
- `Tools/make_icon.swift`: draws the app icon (`swift Tools/make_icon.swift`)
- Tuning values: pinch thresholds in `Gestures.swift`, drum speed and prediction in `Instruments.swift`, smoothing in `Filters.swift`
