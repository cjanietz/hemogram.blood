![Hemogram. Structured logging for Blood.](media/hemogram-banner.webp)

# Hemogram visual identity

[Open the offline gallery](index.html) to try the logo on different backgrounds and save artwork. The file works on its own. **Type** shows a single checkout event as a console line and a JSON record. Switch between the [landscape](media/hemogram-identity.webp) and [portrait](media/hemogram-portrait.webp) boards under **Identity**.

## The mark

Two lines cut across a drop, like the spaces between entries in a log. The solid middle reads as an **H**. The smaller drop inside the A carries a detail from Albumin into the Hemogram wordmark.

Use **Hemogram** in prose and `hemogram` in code. The short description is **Structured logging for Blood.** For a technical introduction, use **Structured logging and channel routing for Blood.**

## Choose an asset

| Placement | Files |
| --- | --- |
| Documentation or package header | [Horizontal logo](svg/hemogram.svg) · [Transparent PNG](png/hemogram.png) |
| Sidebar or toolbar | [Mark](svg/hemogram-mark.svg) · [Wordmark](svg/hemogram-wordmark.svg) |
| Square layout | [Stacked logo](svg/hemogram-stacked.svg) · [Two colors on ink](svg/hemogram-stacked-duo.svg) |
| Large print or announcement | [Rough ink logo](svg/hemogram-press.svg) |
| Repository README | [WebP banner](media/hemogram-banner.webp) · [PNG banner](media/hemogram-banner.png) · 1600 × 610 |
| Repository preview | [Repository card](media/hemogram-repository.png) · 1280 × 640 |
| Link preview | [Social card](media/hemogram-social.png) · 1200 × 630 |
| Square avatar | [Blood](icons/avatar.png) · [Ink](icons/avatar-ink.png) · 1024 × 1024 |
| Browser tab | [SVG](icons/favicon.svg) · [ICO](icons/favicon.ico) · [16](icons/favicon-16.png), [32](icons/favicon-32.png) and [48](icons/favicon-48.png) px |
| Home screen | [Touch icon](icons/apple-touch-icon.png) · 180 × 180 |

The [SVG files](svg/) have editable outlines. The mark and letters are separate paths. The [PNG files](png/) use the same names and have transparent backgrounds. Use the SVGs for new layouts.

## Scale and spacing

The [construction drawing](art/hemogram-construction.svg) uses a 72 × 102 unit drop. The tip has a radius of 6 and the lower curve has a radius of 36. Each cut is 8 units high. The H occupies three 16-unit rows, with 20-unit openings above and below its crossbar. Leave at least one crossbar height of clear space around the logo.

Use the horizontal logo from 120 px wide, the isolated mark from 24 px high and the press edition from 320 px wide. The favicon has a wider silhouette and openings aligned to a 16 px grid. Keep the two cuts open at every size.

## Color and type

| Color | Hex | Role |
| --- | --- | --- |
| Blood | `#DC1F3A` | Primary logo and large emphasis |
| Ink | `#0A0A0A` | Dark ground, or lettering on paper and red |
| Paper | `#F4F0E8` | Light ground, or lettering on ink |

Use the red logo on ink or paper. Use the `-ink` artwork on red and the `-paper` artwork for a light logo on ink. For small text, pair ink with paper. In the console, reserve level colors for the log output. Keep JSON plain.

The logo uses custom lettering. Use **Anton** for short display lines, **OpenMono Kinky** for text and code, and **OpenMono Brand Bold** for emphasis. [hemogram.css](hemogram.css) declares the colors and font families without styling any elements. Keep [fonts/](fonts/) next to the CSS.

## Repository example

With this directory at `brand/`, place the following at the top of a README.

```html
<img src="brand/media/hemogram-banner.webp" width="100%" alt="Hemogram. Structured logging for Blood.">
```

For a compact header use `<img src="brand/svg/hemogram.svg" width="360" alt="Hemogram">`.

## Sources

[Blood](https://blood-lang.org/) and its [share card](https://blood-lang.org/card.png) informed the palette, dense lettering and printed emphasis. The A and M adapt the Albumin lettering. The [Albumin license](Albumin-LICENSE.txt) is included. The Hemogram halftone illustration uses the same three pieces as the flat symbol. The keycap is an AI-generated product mockup.

The [font files](https://github.com/anomalyco/blood/tree/dev/site/vendor/landing-base/public/fonts) come from Blood through Albumin. Keep the [OpenMono](fonts/OpenMono-OFL.txt) and [Anton](fonts/anton-OFL.txt) notices with the fonts.
