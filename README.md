# VcCut — CapCut Clone for iOS

**VcCut** is a full-featured mobile video editor built with **SwiftUI**, **AVFoundation**, **CoreImage**, and **PhotosUI**, structured for automated `.ipa` builds via **GitHub Actions**.

## Features
- **Multi-Track Timeline**: Video filmstrip track, Audio track, and Text Overlay track with pinch-to-zoom, playhead scrubbing, and clip selection.
- **Core Editing Tools**: Split at playhead, Trim start/end, Delete, Duplicate, Reorder, and Undo/Redo stack.
- **Speed & Audio**: Playback speed (`0.2x` to `4.0x`), per-clip volume control, mute, and background music/voiceover import.
- **Filters & Color Adjustments**: CoreImage presets (Vivid, Cinematic, B&W, Warm, Cool, Vintage) + Brightness, Contrast, and Saturation sliders.
- **Text & Stickers**: Draggable, scalable text overlays with custom colors, fonts, and background pills.
- **Canvas & Aspect Ratios**: `9:16` (TikTok/Reels), `16:9` (YouTube), `1:1` (Instagram), `4:5`, and `Original`.
- **Export Engine**: Real `AVMutableComposition` + `AVAssetExportSession` rendering to `720p`, `1080p`, or `4K` MP4 with Photo Library saving and iOS Share Sheet.

## How to Build the `.ipa` on GitHub Actions
1. Create a new repository on GitHub and push all files in this folder (`git init && git add . && git commit -m "Initial VcCut" && git push`).
2. Go to the **Actions** tab in your GitHub repository.
3. Click **Build VcCut IPA** (it runs automatically on push to `main`/`master`, or you can click **Run workflow**).
4. Once finished, download **VcCut-iOS-IPA** (`VcCut.ipa`) from the **Artifacts** section.
5. Install on your iPhone using **AltStore**, **Sideloadly**, **SideStore**, or **TrollStore**.
