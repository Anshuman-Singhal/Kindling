# Kindling

A small, free, offline dictation app that lives in your Mac's menu bar, with a little flame called Ember for company. Your words are its kindling.

Hold **Fn + left Control** and talk, or double-tap them to start and tap again to stop. Kindling turns your speech into clean, punctuated text on your own Mac and types it wherever your cursor is. Nothing leaves your computer.

> Work in progress. See the roadmap below.

## Roadmap

- [x] Menu bar shell with Ember's flame
- [x] Hotkey: hold to talk, double-tap to toggle
- [x] Microphone recording, only while active
- [x] On-device speech to text (Parakeet, English)
- [x] Cleanup: remove ums, ahs and stutters; "scratch that"; "new line"
- [ ] Paste at the cursor and restore the clipboard
- [ ] Press Escape to cancel a recording
- [ ] Personal word list: names and terms spelled your way
- [ ] Ember's animations
- [ ] Pet room: customize Ember with colors, accessories and trinkets
- [ ] Battery, size and accuracy check
- [ ] Smart cleanup with an on-device AI model: tidies wording and follows spoken corrections like "scratch that" or "actually, make it Tuesday"
- [ ] Quick fallback for "scratch that" and "delete that" when the AI model is off
- [ ] Optional: edit selected text by voice

## Build

Needs macOS 14+ on Apple silicon and a Swift toolchain.

```
swift test
scripts/bundle.sh   # makes dist/Kindling.app
```

Or download `Kindling.zip` from the latest CI run. The app is not notarized yet, so the first time, right-click Kindling.app and choose Open.

## License

MIT
