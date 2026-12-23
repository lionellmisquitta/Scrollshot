# Scrollshot

[Open the browser app](https://lionellmisquitta.github.io/Scrollshot/) or open index.html in desktop Chrome or Edge. Image processing stays on the device.

![Scrollshot demo](scrollshot-demo.gif)


## Capture a page

1. Start at the top and share the tab. Sharing a screen or window can include notifications, bookmarks and other private information.
2. Wait for the high tone. Scroll down with the wheel in small steps. A low tone means the app lost overlap. Scroll back toward the last matched position. Check the tab title for status.
3. Pause at the bottom before stopping sharing. Inspect the first and last lines and check the join markers. Trim private details before exporting.
4. Save a PNG or download all parts as a ZIP. Parts split at 32 megapixels or 32,000 rows. The total working limit is 120 megapixels. Continue with another capture if necessary.

The image matcher needs visible overlap. A completely blank screen or a jump by an exact multiple of identical rows can look stationary. Repeated patterns, animations, sticky elements, large jumps and multiple independently scrolling panes can cause wrong joins. Pause videos, dismiss floating controls and review the result. Slow scrolling is more reliable than Page Down. The app cannot recover pixels that were never visible.

## Optional Windows beta

Scrollshot-Windows.ps1 is an unsigned Windows PowerShell 5.1 helper. Review it before running. It compiles the included C# code, sends wheel input and captures visible window pixels. For managed machines, obtain IT clearance and use your organization's signing process. If policy blocks script startup, the script cannot display an error. Use the manual app instead. No security settings need to change.

Choose Yes to start at the top or No to continue from your current position. Switch windows within seven seconds. Park the pointer on an empty margin of the intended scrolling area. Avoid controls that change values. Keep the window unobstructed on one monitor. Move the mouse to stop. Esc can also reach the application.

The helper estimates the end from three stationary samples. It stops after 360 steps per direction or 96 MB of compressed input. Long, animated or photo-heavy pages may need several passes. A single-use local preview opens on a random loopback port. Review the suggested trim and save before closing. Reloading cannot reconstruct the capture. The browser may suppress leave prompts until the first interaction.

## Development

Edit index.html for the shared UI and matcher. Edit src/helper.cs for Windows capture. Run the following from the repository root with Python 3.10 or later.

```sh
python build.py
python -m pip install playwright Pillow
python -m playwright install chromium
python tests/browser.py
python tests/preview.py
```

Set CHROME to a Chromium executable to use an existing build. The browser tests use synthetic pages and video tracks. The preview test reconstructs the local HTML from the generated PowerShell script and compares exported pixels. The optional tests/live.py needs a Chrome build supporting tab capture in an isolated automated session. It shares only its synthetic test page.

Before Windows rollout, test with desktop Chrome and Edge at 100% and 150% scaling, including background capture, a sticky-header form, both helper start positions, animation, an obscured window, interruption, a restricted desktop and export of all parts. Check cursor visibility and compare first and last lines against the original.
