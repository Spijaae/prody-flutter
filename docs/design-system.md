# Prody design system (v5)

Source of truth for code: `lib/core/theme/tokens.dart`. This page explains the intent.

Feel: calm and refreshing. Sky by day, night sky for focus. Navy + sky blue, soft 3D clouds, a sun/moon, tactile buttons, colour-coded cards. Inspired by Forest, Structured, Opal, Tide (not copied).

## Colour

| Token | Hex | Use |
|---|---|---|
| `navy` | #1E3A8A | Primary buttons, selected states, headings on sky |
| `navyD` | #10245E | Tactile button "edge" (hard shadow), pressed |
| `ink` | #1F2633 | Primary text |
| `body` | #484848 | Body text |
| `sub` | #6B7280 | Secondary text, P4 |
| `line` | #D6E1EA | Hairlines, input borders |
| `bg` | #F6F7F9 | App background under the sky |
| `card` | #FFFFFF | Cards and sheets |
| `red` | #A51D1D | P1, destructive, now-line |
| `green` | #2BA51D | Done, success |
| `yellow` | #FBBC05 | Points |
| `orange` | #E58344 | P2 |
| `blue` | #32AAFF | P3, links on night |
| `sun` | #EDDC21 | Sun |
| `moon` | #F5DE9A | Moon |

Pastel fills (chips, badges, card tints): `pBlue #DCE8FB`, `pGreen #E3F4E1`, `pOrange #FBE9DC`, `pTeal #D7EFEC`, `pYellow #FFF4D1`, `pRed #F8E1E1`.

Gradients:
- Sky (day): `#A0C4FF → #E9F1FF` top to bottom
- Night: `#0B1A45 → #16307A → #1E3A8A`
- Sunset: `#A0C4FF → #F4C9AC → #F9E3C8`
- Twilight (break): between sky and night: `#5B7FD1 → #A7B9E8` (interpolated; check C4 node 3540:3472)

Text on night uses white at 100% (primary) / 72% (secondary).

## Type

| Style | Font | Size/line | Weight |
|---|---|---|---|
| `display` (timer) | Lato | 64/72 | Light (300) |
| `title1` (screen title) | Lato | 32/39 | Black (900) |
| `title2` | Lato | 24/29 | Bold (700) |
| `headline` | Lato | 18/22 | Bold (700) |
| `body` | Lato | 16/21 | Regular (400) |
| `bodyStrong` | Lato | 16/21 | SemiBold (600) |
| `caption` | Lato | 14/17 | Regular (400) |
| `micro` | Lato | 12/15 | SemiBold (600) |
| `flux` (Flux speech) | DM Serif Text | 18/24 | Regular |

Sizes are taken from the Figma screens (e.g. "Tasks" 39 px line, timer 76 px frame). Confirm against nodes with `get_design_context` when building each screen.

## Shape and space

- Radii: `r12` chips/inputs, `r16` cards, `r24` big cards/session card, `r32` sheets (top corners), pills full.
- Spacing: 4-pt grid; screen side padding 20; card padding 16; section gap 24.
- Frame: 390×844 phone. On Windows the window defaults to 420×880 and the layout stays a centred phone column up to 480 px wide; wider windows show the sky behind it.

## Elevation

- **Tactile button**: 56 px high, full-width, `r16`, fill `navy`, and two shadows: a hard edge `navyD` offset (0, 4) blur 0, and a soft `navy @16%` offset (0, 10) blur 20. On press: translate down 3 px and the hard edge shrinks to 1 px (100 ms).
- Secondary button: white fill, `line` border, ink text, the same height, with no hard edge.
- Cards: white, `r16`, soft shadow `navy @8%` (0, 6) blur 16. No borders on cards.
- Glass (night controls, nav pill): white @ 16% on night, white @ 72% on sky, blur 20, 1 px white @ 24% border.

## Components

| Component | Figma reference | Notes |
|---|---|---|
| `NavPill` | `3536:3185` | Floating glass pill, 358×64, 16 px from the sides and bottom; 5 tabs Today · Tasks · Focus · Insights · Me; selected tab = navy pill with icon + label, others icon only with tooltip |
| `PrimaryButton` | `3537:3229` | Tactile, above |
| `SessionCard` | `3536:3144` | Blue "Up next" card, `r24`, with play button |
| `TimelineBlock` | `3536:3158` | Colour bar + title + time, hour rail on the left |
| `TaskCard` | `3536:3240` | Colour bar, P chip, title, meta, play button if focusable |
| `QuickAdd` | `3536:3233` | Input that opens the B3 sheet |
| `FluxAvatar` | component set `3513:1435`, growth set `3513:1485` | Stage × mood; export PNG/SVG to `assets/flux` |
| `FluxBubble` | `3537:3213` | Speech bubble, DM Serif |
| `ProgressRing` | `3536:3348` | 280 px, Flux inside the orb |
| `GlassChip` | `3536:3361` | "Blocked · Work apps" |
| `ConfirmTypedSheet` | `3541:3833` / `3541:3702` | Typed phrase confirmation (red for delete) |
| `SegmentedToggle` | `3536:3223` | List / Calendar, Week / Month |
| Icons | Iconly (free set) | `PIcon(PIcons.x)` draws Iconly Light (Bold for the selected nav tab) from the bundled fonts in `assets/fonts/iconly` (MIT, via flutter_iconly). The five glyphs Iconly's free set lacks (sun, moon, pause, coffee, flag) fall back to the Figma SVGs in `assets/icons`. |

## Motion

- Durations: 100 ms (press), 200 ms (state), 350 ms (sheet), 600 ms (phase change sky crossfade).
- Easing: `Curves.easeOutCubic` in, `Curves.easeInCubic` out.
- Clouds drift slowly (60 s loop) only on the sky; off when reduced motion is on.
- Flux idle bob ±4 px, 3 s; off with reduced motion.
- Only animate transform and opacity.
