# Changelog

All notable changes to Wise Flyer are documented here.

## [1.7.0] — 2026-06-10 (build 1.0.42)

### Changed
- **Game and HUD scale by window, not device.** The scene's 2× iPad scale
  and the Attack-mode HUD's `DeviceScale.factor` were keyed off the device
  idiom, so a small resizable iPadOS window still rendered everything at 2×
  and overflowed. The scene now derives its scale from the scene size
  (≥700pt min dimension → 2×, else the iPhone-tuned 1×; Mac stays 3×) and
  the SwiftUI HUD keys off the horizontal size class (compact windows → 1×).
  The iMessage extension's `forcePhoneScale` override still works and is now
  mostly redundant.
