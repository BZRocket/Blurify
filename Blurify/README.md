# Blurify

A tiny macOS app that does one thing: open a photo, drag rectangles over anything sensitive, and save the photo with those areas blurred.

- Native SwiftUI, no dependencies
- Universal binary: runs on Intel and Apple silicon Macs
- Exports in the **same format** as the original wherever macOS can write it
- Blur strength adjustable in Settings

## Using it

1. Open a photo with **⌘O**, drag it onto the window, or right-click an image in Finder and choose **Open With → Blurify**.
2. Click and drag over the photo. Each rectangle is blurred right away.
3. Undo the last rectangle with **⌘Z**, or use **Clear All** in the toolbar.
4. When you're done, choose one of:
   - **Overwrite Original** (**⌘S**): replaces the file after a confirmation prompt.
   - **Save as New Image…** (**⇧⌘S**): suggests `name-blurred.ext` next to the original.

Both export options become available once at least one rectangle has been drawn.

### Settings (⌘,)

- **Blur strength**: 0.5 % to 5 % of the photo's longer side (default 1.5 %). It's relative to image size, so a small screenshot and a 48 MP camera photo get a comparable result.
- **Remove location (GPS) data when exporting**: off by default.

## Supported formats

Blurify reads anything macOS's ImageIO can decode and writes the result back in the original format when possible.

| | Formats |
|---|---|
| Read and write back in the same format | JPEG, PNG, HEIC/HEIF, TIFF, GIF (single frame), BMP, JPEG 2000, and others macOS can encode |
| Read only (exports as PNG, Overwrite disabled) | Camera RAW, WebP, multi-frame files (animated GIF, multi-page TIFF), and anything else macOS can't encode |

The app tells you in the status bar when a file falls into the second group.

Other things worth knowing:

- JPEG and HEIC are re-encoded (quality 0.95), so pixels outside the blurred areas are not byte-identical to the original.
- EXIF orientation is applied to the pixels and the orientation tag is reset, so rotated photos stay the right way up.
- Metadata (camera info, dates, color profile) is preserved. Thumbnails embedded in the original file are **not** copied over, so no unblurred preview survives inside the exported file.
- A Gaussian blur at the default strength makes text unreadable, but it is not a cryptographic guarantee. For highly sensitive content (passwords, account numbers), use a heavier setting or cover the area with a solid fill in another tool.

## Requirements

- macOS 14 (Sonoma) or later
- To build: Xcode 16 or later

## Building from source

1. Clone the repo and create the Xcode project at the repo root if it isn't there yet: **File → New → Project → macOS → App**, product name `Blurify`, interface **SwiftUI**, language **Swift**. Delete the template's `ContentView.swift` and app file, then add the files in `Blurify/` to the target.
2. **Deployment target:** macOS 14.0.
3. **Signing & Capabilities → App Sandbox:** if the sandbox is enabled, set **User Selected File** to **Read/Write**. (Without it, Overwrite and Save As fail.)
4. **Build Settings:**
   - **Architectures:** Standard Architectures (Apple Silicon, Intel).
   - **Build Active Architecture Only:** No for Release.
5. **Open With support:** select the target, go to the **Info** tab, and add a Document Type:
   - **Name:** Image
   - **Types:** `public.image`
   - **Role:** Editor
   - **Handler rank:** Alternate (so Blurify appears in Open With without taking over Preview's default)

   Equivalent raw Info.plist entry:

   ```xml
   <key>CFBundleDocumentTypes</key>
   <array>
     <dict>
       <key>CFBundleTypeName</key>
       <string>Image</string>
       <key>CFBundleTypeRole</key>
       <string>Editor</string>
       <key>LSHandlerRank</key>
       <string>Alternate</string>
       <key>LSItemContentTypes</key>
       <array>
         <string>public.image</string>
       </array>
     </dict>
   </array>
   ```
6. Build and run (⌘R). To confirm a Release build is universal:

   ```sh
   lipo -archs Blurify.app/Contents/MacOS/Blurify
   # x86_64 arm64
   ```

### Open With doesn't list Blurify?

Move the built app into `/Applications` and launch it once. Finder registers apps when it first sees them, and it can take a moment. Running `killall Finder` afterwards also helps.

## Project layout

```
Blurify.xcodeproj
Blurify/
  BlurifyApp.swift     App entry point, menu commands, Open With handling
  ContentView.swift    Main window, toolbar, and the drag-to-draw canvas
  PhotoDocument.swift  Loading, rectangles, export/overwrite logic
  BlurRenderer.swift   Core Image blur applied to the rectangles
  SettingsView.swift   Settings window
```

## Distributing

An unsigned build will trigger Gatekeeper warnings for anyone who downloads it. For public releases, sign with a Developer ID certificate and notarize the app (**Product → Archive → Distribute App → Direct Distribution**), or tell users to build from source.

## License

Blurify is free software, released under the [GNU General Public License, version 3](LICENSE).

Copyright (C) 2026 YOUR NAME

This program is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, version 3 of the License.

This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.
