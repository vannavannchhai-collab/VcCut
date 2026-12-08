# VcCut — Full CapCut Clone for iOS

**VcCut** is a complete mobile video editor built with **SwiftUI**, **AVFoundation**, **CoreImage**, **Vision**, **Speech**, and **PhotosUI**, configured for both **GitHub Actions** and **Codemagic** `.ipa` builds.

## All CapCut Features Included
- **Videos & Photos Import**: Import videos and photos (auto-converted to MP4 clips).
- **Multi-Track Timeline**: Video filmstrip track with transition badges, Text Overlay track, and Audio/Voiceover track with pinch-to-zoom and playhead scrubbing.
- **Clip Editing**: Split, Trim In/Out, Freeze Frame, Move Left/Right, Duplicate, Delete, Rotate (`90°`), Mirror Flip, Speed (`0.25x–4.0x`), Mute, Opacity, and Undo/Redo.
- **AI Cutout (Remove Background)**: On-device `Vision` person segmentation (`VNGeneratePersonSegmentationRequest`) to remove video backgrounds in real time.
- **Auto Captions**: On-device `Speech` recognition (`SFSpeechRecognizer`) that automatically generates timed text overlays from video speech.
- **Video Effects & Transitions**: CoreImage Effects (Dreamy, Zoom Blur, Pixel, Comic, Halftone) + Transitions (Dissolve, Flash, Zoom).
- **Filters & Color Grading**: Presets (Vivid, Cinematic, B&W, Warm, Cool, Vintage) + Brightness, Contrast, Saturation, Exposure, Sharpen, Temp, and Vignette sliders.
- **Audio & Voiceover**: Per-clip volume, Fade In/Out, Music import (`.mp3`, `.m4a`, `.wav`), and built-in **Voiceover Recorder**.
- **Text & Stickers**: Font styles, colors, size, duration, drag-to-position, and pinch-to-scale.
- **Canvas & Export**: `9:16`, `16:9`, `1:1`, `4:5` with Black, White, or **Blurred Video Background**, plus `720p`/`1080p`/`4K` and `24`/`30`/`60 fps` MP4 export.
