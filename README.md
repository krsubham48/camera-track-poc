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
| Sketch | Pinch thumb and index, or point with one finger (others curled), to draw. Make a fist to lift the pen. Hold an open palm to clear. |
| 3D Shapes | Pinch or point in empty space and draw: circle → ball, square → box, triangle → cone, line → rod, other outline → prism. Do the same on a solid to grab it, and open your hand to throw; add the other hand to resize and turn it. Two fingers poke, a fist bats. Gravity: Earth, Moon, Zero-G. |
| Guitar | Touch a chord with one hand, sweep a fingertip across the strings with the other. |
| Drums | Strike down onto a pad with an index finger. |
| Theremin | Left–right is pitch, height is volume, a fist is silent. |
| Air Piano | Tap any fingertip down onto a key (C4 to E5); lift to play it again. |
| Pop! | A 45-second round: pop rising bubbles with your fingertips. Bombs cost 5 points. |

Any one finger can be the pen (index, middle, ring or little; not the thumb), one per hand. A pinch or point has to be held for a quarter of a second before it starts drawing, so nothing is drawn while the hand is changing shape.

A pointing hand draws only if the point started away from a button; a point that starts on a button just selects it.

The mouse works as a stand-in fingertip (button held = pinch).

## Saving and recording

- **Sketch → Save** writes a PNG to `Pictures/CameraTrack`.
- **Record** (in Guitar, Drums, Theremin and Air Piano) captures what the app plays, not the microphone, to an `.m4a` in `Music/CameraTrack`. It stops when you press Stop, leave the instruments or quit.
- The **Saved files** menu under the video opens either folder.

## Tuning

The **Tuning** button adjusts pinch distance (it shows your current gap), pointer responsiveness, drum strike speed and drum prediction. Settings are remembered.

## Limits

- One webcam has no true depth. Depth while holding a solid is estimated from how large your hand looks.
- Camera and processing add a short delay. Drums predict the strike (40 ms ahead by default) to offset part of it.
- Good, even light and a plain background track best.

## Layout

- `HandCore/`: gesture, shape, instrument and synth logic, with tests (`cd HandCore && swift test`)
- `App/`: camera and Vision tracking, activities, 3D physics (RealityKit), audio, UI
- `Tools/make_icon.swift`: draws the app icon (`swift Tools/make_icon.swift`)
- Default tuning values: `App/Tuning.swift`
