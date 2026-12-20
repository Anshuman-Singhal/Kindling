# Ember

A small, free, offline dictation app that lives in your Mac's menu bar, with a little flame for company.

Hold **Fn + left Control** and talk, or double-tap them to start and tap again to stop. Ember turns your speech into clean, punctuated text on your own Mac and types it wherever your cursor is. Nothing leaves your computer.

> Work in progress. See the roadmap below.

## Roadmap

- [x] Menu bar shell with Ember's flame
- [ ] Hotkey: hold to talk, double-tap to toggle
- [ ] Microphone recording, only while active
- [ ] On-device speech to text (Parakeet, English)
- [ ] Cleanup: remove ums, ahs and stutters
- [ ] Paste at the cursor and restore the clipboard
- [ ] Press Escape to cancel a recording
- [ ] Personal word list: names and terms spelled your way
- [ ] Ember's animations
- [ ] Pet room: customize Ember with colors, accessories and trinkets
- [ ] Battery, size and accuracy check
- [ ] Optional: smarter cleanup with Apple's built-in on-device model (macOS 26, no download)
- [ ] Optional: edit selected text by voice

## Build

Needs macOS 14+ on Apple silicon and a Swift toolchain.

```
swift test
scripts/bundle.sh   # makes dist/Ember.app
```

Or download `Ember.zip` from the latest CI run. The app is not notarized yet, so the first time, right-click Ember.app and choose Open.

## License

MIT
