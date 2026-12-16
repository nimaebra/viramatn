# Vazirmatn Font Directory

Place the open-source (SIL OFL 1.1) **Vazirmatn** `.ttf` font files (e.g., `Vazirmatn-Regular.ttf`, `Vazirmatn-Medium.ttf`, `Vazirmatn-SemiBold.ttf`, `Vazirmatn-Bold.ttf`) in this directory before bundling, or run:

```bash
bash scripts/fetch-fonts.sh
```

At runtime, ViraMatn automatically registers any `.ttf` or `.otf` fonts found here and falls back gracefully to system-installed `Vazir`, `SF Arabic`, or `Geeza Pro` if none are bundled.
