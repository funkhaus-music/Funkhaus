# Video Background Setup Guide

## How to Add a Video Background to the Timer

### Step 1: Add Your Video File to Xcode

1. **Prepare your video file**:
   - Format: `.mp4` (H.264 encoding recommended)
   - Name it: `timer-background.mp4` (or any name you prefer)
   - Keep file size reasonable for app bundle (under 50MB recommended)

2. **Add to Xcode**:
   - Drag your video file into the Xcode project navigator
   - Make sure "Copy items if needed" is checked
   - Ensure your app target is selected in "Add to targets"

### Step 2: Configure the Video Name

In `ContentView.swift`, find the `ActiveTimerView` and change this line:

```swift
let videoFileName: String? = "timer-background"
```

Change `"timer-background"` to match your video filename (without the `.mp4` extension).

### Step 3: Optional Customization

**To use orange background instead of video:**
```swift
let videoFileName: String? = nil
```

**To adjust the dark overlay opacity** (for text readability):
```swift
Color.black.opacity(0.2)  // Change 0.2 to any value from 0.0 to 1.0
```

**To remove the overlay entirely:**
Delete or comment out this line in the timerView:
```swift
// Color.black.opacity(0.2)
//     .ignoresSafeArea()
```

### Features:

✅ Video loops continuously during practice session
✅ Video plays at full screen (aspect fill)
✅ Falls back to orange background if video not found
✅ Video pauses when app goes to background (saves battery)
✅ Automatic cleanup when timer ends

### Video Tips:

- **Resolution**: 1080p or 1920x1080 works well for all devices
- **Frame Rate**: 30fps is sufficient (saves file size)
- **Duration**: 10-30 seconds is ideal (it will loop)
- **Content**: Use calming, non-distracting visuals
- **Compression**: Use H.264 codec with medium compression

### Example Video Ideas:

- Abstract flowing colors
- Slow-moving bokeh lights
- Calm nature scenes (clouds, water)
- Ambient geometric patterns
- Gradient animations
- Soft particle effects

---

## Troubleshooting

**Video doesn't play:**
- Check the filename matches exactly (case-sensitive)
- Ensure the file has `.mp4` extension
- Verify the file is added to your app target
- Check Xcode console for error messages

**Video is choppy:**
- Reduce video resolution or file size
- Use H.264 codec (not HEVC/H.265)
- Lower the frame rate to 24 or 30fps

**App bundle too large:**
- Compress the video more aggressively
- Reduce video duration (it loops anyway)
- Consider hosting video online and streaming (requires internet)
