---
name: Etoki — Ink & Seal
description: A native manga-reading system shaped by warm paper, dark ink, and restrained vermilion seals.
colors:
  paper: "#FBFAF8"
  paper-dark: "#141318"
  surface: "#FFFFFF"
  surface-dark: "#1D1C22"
  surface-recessed: "#F1EEE9"
  surface-recessed-dark: "#26242C"
  ink: "#17140F"
  ink-dark: "#F3F1EC"
  ink-secondary: "#6B655C"
  ink-secondary-dark: "#A6A199"
  ink-tertiary: "#756E64"
  ink-tertiary-dark: "#AAA49B"
  hairline: "#E5E0D7"
  hairline-dark: "#2E2C34"
  seal: "#B93624"
  seal-dark: "#FF6B55"
  seal-fill: "#B93624"
  seal-fill-dark: "#C8412E"
  seal-wash: "#FBE7E2"
  seal-wash-dark: "#3A1F1B"
typography:
  display:
    fontFamily: "New York, serif"
    fontWeight: 700
  body:
    fontFamily: "SF Pro, sans-serif"
    fontSize: "17pt"
    fontWeight: 400
  metadata:
    fontFamily: "SF Pro, sans-serif"
    fontWeight: 400
rounded:
  cover: "8pt"
  control: "9pt"
  action: "12pt"
spacing:
  chip: "8pt"
  rail: "14pt"
  page: "20pt"
  section: "30pt"
components:
  button-primary:
    backgroundColor: "{colors.seal-fill}"
    textColor: "#FFFFFF"
    rounded: "{rounded.action}"
  chip-active:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.paper}"
    typography: "{typography.metadata}"
    padding: "7pt 14pt"
---

# Design System: Etoki — Ink & Seal

## Overview

**Creative North Star: "Ink & Seal"**

Ink & Seal treats the app as a carefully printed reading companion rather than a generic media catalog. Warm paper and near-black ink form the quiet field; cover art supplies most of the color; a vermilion seal marks only meaningful status, selection, and action. The interface is comfortably sparse, cover-led, and unmistakably native.

The brand layer lives in serif titles, hairline-framed cover plates, screentone placeholders, and one standout element per screen. System navigation, controls, text styles, safe areas, zooming, and gestures retain iOS behavior. Accessibility adaptations must preserve this authored layer without freezing its measurements.

**Key Characteristics:**

- Warm paper and ink surfaces with a complete near-black dark appearance.
- A single, scarce vermilion accent inspired by a printer's seal.
- Serif titles paired with system body text and metadata.
- Cover-led composition, generous gutters, fine frames, and manga screentone texture.
- Native interaction structure with branded details rather than custom platform replacements.

### Version 1 refinement (owner decision, 2026-12-22)

Ink & Seal stays and is refined, not replaced. The aim is a balance: simple screens, with a few visual elements that leave a strong impression. This whole document is the target for the UI overhaul; the app does not follow it yet.

**The One Standout Rule.** Each screen gets at most one standout element, and everything around it stays plain. Home has the carousel, the title page has the cover and large title, Library has its wall of covers, and Settings has none.

- **Continue reading on Home:** a card at the top of Home resumes the last title. The owner is trying it for now.
- **Recommendations carousel on Home:** "For you" becomes a Cover Flow style carousel, sitting directly on the paper background with no dark band. The title and the reason for the recommendation sit under the center cover, and "See all" stays.
- **Rotating cover on the title page:** tapping the cover lifts it into a full-screen view as a thin book that the reader turns by dragging.
- **Volume covers:** where the Source supports it, the reader picks a volume's cover for a title from that same view.

## Colors

The palette is warm, restrained, and semantic: paper establishes atmosphere, ink establishes hierarchy, and the seal calls attention.

### Primary

- **Vermilion Seal:** The sole accent, for main buttons, links, the selected tab, progress, and new-chapter markers. Author names, genres, chapter numbers, and dates are ink or gray. The dark counterpart is brighter so red text stays readable on near-black.
- **Seal Fill:** The background behind white button text. In dark mode it is deeper than the red used for text, because white on the bright red is only 2.81:1.

### Neutral

- **Warm Paper:** The root light background; never pure clinical gray.
- **Night Ink:** The root dark background; near-black with a subtle plum warmth rather than absolute black.
- **Fresh Sheet:** Raised cards, bars, and sheets.
- **Recessed Paper:** Placeholders and secondary buttons.
- **Primary Ink:** Titles and essential content.
- **Secondary Ink:** Authors, descriptions, and supporting copy.
- **Tertiary Ink:** Low-priority metadata only; it must still meet the applicable contrast target.
- **Hairline:** Printed-plate frames, dividers, and quiet boundaries.

**The One Seal Rule.** Vermilion is the only brand accent. Do not introduce competing accent colors for categories or decoration. The one exception is a title's age rating, which is amber on the title page and nowhere else (owner decision, 2026-12-31).

**The Contrast Before Patina Rule.** Warmth and subtlety never justify unreadable text; strengthen a semantic role before sacrificing legibility.

## Typography

**Display Font:** New York through SwiftUI's serif system design

**Body Font:** San Francisco through semantic SwiftUI text styles

**Character:** Editorial serif titles make screens feel printed and collected; highly legible system text carries everything else. There is no monospaced voice.

### Hierarchy

- **Display:** Bold serif, used for page titles, manga titles, section titles, and quiet empty-state headings. It scales relative to the nearest semantic text style.
- **Headline:** Semibold system or serif text for compact hierarchy inside native rows and cards.
- **Body:** Semantic Body for descriptions and sustained reading; it remains the accessibility baseline.
- **Metadata:** Regular system text in secondary ink, in sentence case, for chapter numbers, dates, status, counts, and source names.

**The Editorial Moment Rule.** Serif belongs to identity-bearing titles, not every label or control.

**The Plain Metadata Rule.** No monospaced type, no uppercase labels, and no small label above a heading. A fact worth showing goes beside or below its title. Machine values such as an analytics ID are the one exception for monospaced type.

**The Text Style Rule.** Brand type must derive from Dynamic Type text styles; fixed point sizes are not part of the durable system.

## Layout

The base rhythm uses a generous page gutter, compact rail spacing, and visibly larger separation between major sections. Horizontal cover rails emphasize browsing; grids adapt their column count and cover size to available width and Dynamic Type instead of preserving a phone-shaped fixed count. At accessibility sizes, horizontal hero compositions become vertical and secondary metadata may wrap beneath the primary task.

iPhone and iPad share the visual language, not identical geometry. iPad surfaces use readable maximum widths, adaptive grids, and balanced negative space. In a regular-width window the title page puts the cover, title, and actions in a left column beside the chapters, and Settings puts its groups beside their contents. Narrow windows use the iPhone layout. Immersive reader layout derives from its container and safe-area geometry, never the global screen bounds.

## Elevation & Depth

Ink & Seal is flat by default. Tonal surface changes and one-point hairlines establish most hierarchy; short, soft shadows are reserved for cover plates and genuinely floating reader or action surfaces. Shadows are ambient, never glossy or dramatic.

**The Printed Surface Rule.** If a hairline or tonal step communicates containment, do not add a shadow.

**The Cover Plate Exception.** Covers may carry a small downward shadow because they are treated as physical printed objects above the page.

## Shapes

Corners are gently softened rather than pill-heavy: covers and compact controls use roughly eight to nine points, and prominent action or floating surfaces use about twelve points. Capsules are reserved for filter chips. Hairline outlines reinforce the printed-plate language.

## Components

### Buttons

- **Shape:** Native control behavior with gently rounded branded surfaces for prominent actions.
- **Primary:** Seal Fill with a white label; preserve at least a 44-point interaction region.
- **Secondary:** Recessed paper fill with an ink label.
- **Focus / State:** Use native pressed, focus, disabled, and accessibility semantics. Never rely on color alone to communicate selection.

### Chips

- **Style:** Compact capsules with a paper surface and hairline.
- **State:** The active chip is ink with paper text, plus selected semantics; inactive chips use primary ink.

### Cards / Containers

- **Corner Style:** Gently rounded cover plates and restrained content containers.
- **Background:** Paper or raised surface, with recessed paper for placeholders.
- **Shadow Strategy:** Cover art may use a short ambient shadow; ordinary containers remain tonal and framed.
- **Border:** One-point semantic hairlines.
- **Internal Padding:** Follow the shared page, rail, and section rhythm rather than one-off spacing.

### Inputs / Fields

- **Style:** Native search and input controls, recolored through semantic Ink & Seal roles.
- **Focus:** Preserve native focus, keyboard, clear, validation, and accessibility behavior.
- **Error / Disabled:** Pair semantic state with explanatory text and an adjacent recovery action when recovery exists.

### Navigation

Use native tab, navigation-stack, toolbar, sheet, and full-screen-cover structures. Top-level destinations may use large titles; detail screens use inline titles. Brand is expressed inside content and tint, never by replacing native navigation behavior.

### Section Header

A serif title with an optional trailing link such as "See all". There is no red tick and no label above it.

### Settings Rows

Settings is a short native grouped list: a small gray group name in sentence case, then rows showing the current value. Anything with more than one control gets its own page. Actions such as turning off or uninstalling a Source live on that Source's page, never as a row of links in a list.

### Reader Page Settings

"Page settings" in the reader's menu opens a small panel of the settings that change how a page looks and turns. It leaves the page in view and undimmed, so a change can be judged as it is made: a half-height sheet on an upright phone, a popover on its side and on iPad. It says the settings are for every title, and a setting with no effect on the open page says so in words under its row.

### Screentone Placeholder

A recessed paper field with restrained halftone dots stands in for unavailable or loading cover art. It is a signature manga texture, not a general-purpose background pattern.

### Cover Card

Cover art is the primary visual element, framed with a hairline and a soft physical shadow. A two-line serif title maintains rhythm, with one line of metadata beneath it. The unread count is a red pill at the cover's top left, because it is what a reader scans the Library for. It is the only mark on the art; a pin sits under the title.

### Continue Reading Card

A raised card at the top of Home with the cover, title, chapter and page, a progress bar, and one Continue button. It is absent when there is nothing to resume.

### Recommendations Carousel

The center cover faces forward and its neighbors turn away on each side. VoiceOver can operate it without swiping gestures on the art. Reduce Motion shows flat covers, and accessibility text sizes use a plain list of the first six titles with their reasons; "See all" has the rest.

### Rotating Cover

The cover becomes a manga volume on the ordinary paper background: a paper jacket folded round a card cover, a crease beside a slightly rounded spine, and layered pages. The spine and plain back take the prevailing color of the cover's edge beside the spine, with the title in dark or light ink, whichever reads better. The book is matte, looks the same in light and dark, and has a faint gray edge so that a black or white cover keeps its shape. Dragging turns it and it settles gently; a double-tap faces it forward. It has a visible close button. It never moves on its own under Reduce Motion, and VoiceOver gets a plain labelled image with the same actions. "Choose cover" appears opposite the close button, clear of the book, only when the Source offers more covers. It opens a grid with the usual cover first and the one in use marked in words; the choice belongs to the Work and is used wherever the app shows it.

### Title Page Header

The cover stands large in the center, with the title, author, and rounded labels centered under it. Year is neutral, status is vermilion, and age rating is amber. On a short screen the cover shrinks so the reading button stays in view. At accessibility text sizes everything aligns to the leading edge.

### Cover Reflection

A short, fading reflection under a cover that stands on the page: those in the recommendations carousel and on the title page. It is stronger in dark mode, where near-black paper swallows it. It fades when the cover lifts into the book. No other cover has one.

### Source Control

Plain text such as "From MangaDex" sits beside the chapter count, because the source decides which
chapters are listed. It names the source currently serving a title, and doubles as the control for
changing it. Its tappable region grows to the 44-point baseline. Selection inside its
menu is carried by a checkmark, never by colour alone. A pinned source is stated in words rather
than by a change of tint, because a pin is a fact a reader must be able to hear.

## Do's and Don'ts

### Do:

- **Do** let cover art provide the screen's visual variety while the surrounding interface stays calm.
- **Do** use semantic, appearance-aware colors and verify light, dark, increased-contrast, and differentiate-without-color states.
- **Do** derive branded typography and layout metrics from Dynamic Type and available container size.
- **Do** retain native controls, navigation, focus, gestures, and zoom physics.
- **Do** use screentone texture sparingly for manga-specific placeholders and loading surfaces.

### Don't:

- **Don't** add gradients, glass effects, competing accents, or decorative shadows.
- **Don't** use vermilion as ambient decoration or for low-priority metadata.
- **Don't** use uppercase or monospaced labels.
- **Don't** put badges on cover art. The Library's unread count is the one exception.
- **Don't** preserve a fixed phone composition on iPad or at accessibility text sizes.
- **Don't** hide a primary task behind a gesture without a visible and VoiceOver-operable route.
