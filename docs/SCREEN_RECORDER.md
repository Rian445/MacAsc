# 🎥 Screen Recorder User Manual

Welcome to the **Screen Recorder** user guide for Mac ASC. This module allows you to record your screen directly from the menu bar with custom configurations, zero third-party dependencies, and 100% local processing.

---

## 🔍 Key Capabilities

1. **Native Screen Recording Engine**:
   - Built on Apple's **ScreenCaptureKit** with hardware-accelerated **HEVC (H.265)** video, saved as `.mov`.

2. **Configurable Preferences**:
   - **Resolution Presets**: Record in native monitor resolution, standard **1080p**, or lightweight **720p**.
   - **Capture Area**: Record the **Full Screen** you are working on, or a **Selection** you draw with the red frame, on any display.
   - **Frame Rate (FPS)**: Choose between **30 FPS** or ultra-smooth **60 FPS** recordings.
   - **Quality**: `Low`, `Medium`, `Balanced` (recommended), `High` or `Ultra`. `Balanced` looks almost the same as `High` but makes smaller files. Each level keeps its picture quality constant, so file size depends on how much moves on screen. Full-screen video or games at `Ultra` make large files. For the smallest files, also choose `1080p`: a native Retina recording can have over four times as many pixels.
   - **Microphone Input**: Toggle voice commentary recording on or off.
   - **Save Location**: Customize where recordings are saved using a native macOS directory picker.

3. **Window Auto-Hiding Workflow**:
   - **Immediate Auto-Hide**: The Mac ASC dropdown window automatically collapses when recording starts or resumes, ensuring it is never captured in your video.
   - **Pause Auto-Restore**: Pausing the recording automatically reveals the utility window, allowing you to easily click resume or stop.

4. **In-App Recent Recordings**:
   - Lists the 5 most recent screen recordings from your designated folder.
   - Includes full scroll support when your recordings grow.
   - Click the **Play Button** (`play.fill`) to open the recording directly in Apple QuickTime Player.
   - Click the **Compress Button** (two arrows pointing inwards) on a recording larger than 1080p to make a small 1080p copy for sharing. It is saved next to the original as `..._1080p.mov`, and the original is kept. Compressing waits while you record.
   - Click the **Folder Button** (`folder`) to immediately reveal and highlight the video file in Finder.

---

## ⚙️ Under-the-Hood Mechanics

1. **Capture**:
   - **ScreenCaptureKit** (`SCStream`) delivers only the frames that changed, already in the encoder's own pixel format. Mac ASC's own windows are left out.

2. **Compression**:
   - **HEVC** runs on the Mac's hardware encoder with constant quality instead of a fixed bitrate. Still screens take almost no space, and scrolling text stays sharp.
   - The encoder's slower, more careful mode makes smaller and sharper files. Mac ASC measures the Mac's encoder first and only uses that mode when it can keep up, so no frames are dropped.
   - A complete picture is stored only every 30 seconds, and just the changes in between, which saves a lot on screens full of text.

3. **Sound and Picture Sync**:
   - Both use timestamps from the same system clock and are shifted equally after a pause. Gaps in the sound are filled with silence, and differences in the microphone's clock are corrected continuously, so long recordings don't drift.
   - The microphone is recorded as 48 kHz AAC: 64 kbps, or 128 kbps at `High` and `Ultra`.

4. **Resolution**:
   - `Native` records every physical pixel of a Retina screen. `1080p` and `720p` scale down to that height, never up.

5. **Safety**:
   - The file is saved every 10 seconds while recording, so a crash doesn't lose it. Quitting the app or unplugging the display also saves what was recorded.

---

## 🛠️ Step-by-Step Usage & Examples

### Example 1: Recording Full Screen with Microphone Audio
1. Switch to the **Screen Recorder** tab (`⌘5`).
2. Set your Preferences:
   - **Resolution**: `Native` or `1080p`
   - **Capture Area**: `Full Screen`
   - **Frame Rate**: `60 FPS`
   - **Quality**: `Balanced` (recommended: sharp picture, small files)
   - **Microphone**: Toggle to **On** (Mac ASC asks for microphone access the first time).
3. Click the blue **Start Recording** button.
4. The Mac ASC window collapses immediately, and recording begins.
5. Press the menu bar icon (or click pause) to bring the controls back.
6. The control card displays **Pause/Resume** and **Stop** buttons with a live duration timer (`00:00:00`).
7. To finish, click **Stop**. The video is saved directly to your chosen directory and listed under **Recent Recordings**.

### Example 2: Changing Your Recording Save Directory
1. In the Screen Recorder panel, find the **Save to** row under Preferences.
2. Click the **Browse** button.
3. Choose a custom folder (e.g. `~/Downloads` or an external drive) from the native macOS panel.
4. Click **Select Save Directory**. All future recordings will go to this folder, and the recent recording list will update to show videos from it.

---

## 🔒 Security & Backup Guarantees

- **No Remote Telemetry**: Videos are saved purely locally on your hard drive. No clips are ever uploaded to cloud servers.
- **Backup Profile Inclusion**: Only your recording **preferences** (resolution, capture mode, FPS, quality, mic toggle, and save path) are included in the JSON backup file exported in Settings. The video files themselves are not backed up.
