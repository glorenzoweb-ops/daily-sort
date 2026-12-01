# Share card previews

Shows the share pictures the way friends see them: in a WhatsApp chat, an
iMessage chat and an Instagram story, at an iPhone 15's size. The chat
chrome is a rough generic stand-in, good enough to judge size and cropping.

```sh
SHARE_OUT=build/share flutter test tool/share_previews/render_test.dart
node tool/share_previews/mockups.mjs build/share        # build/share/mockup-N.png
```

- `chat-N.png` (1080x1350, 4:5) is what Share sends. WhatsApp and iMessage
  show 4:5 whole; taller pictures get cropped or turn into a long bubble.
- `story-N.png` (1080x1920, 9:16) is what Story sends, and the video's
  frames. Keep text between y 250 and y 1670: the story's header and reply
  bar cover the rest.
- `og.png` is the link preview. After changing it, copy it to `web/og.png`.
- Needs Playwright (`npm i -g playwright`), already there in cloud sessions.
