# The motion graphic

`motion.html` is the animation at the top of the README. It is drawn from scratch in ViraMatn's colors, font and springs; it is not a recording of the app. The offline fixes it shows are what ViraMatn really makes of that sentence.

- **Watch it:** open `motion.html` in Chrome. It plays in a loop.
- **Check single moments:** `node scripts/demo/render.mjs 3.4 8.5` saves the frames at 3.4 s and 8.5 s in `build/motion/`.
- **Render it:** `node scripts/demo/render.mjs` writes `docs/assets/demo.gif` (30 fps) and `docs/assets/demo.mp4` (60 fps). It takes about half a minute and needs Google Chrome and ffmpeg.

Every frame depends only on its time, so a render has no dropped frames. The times of the beats are at the top of the `Beats` section. Keep the GIF under 8 MB.
