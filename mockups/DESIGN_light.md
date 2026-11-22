---
name: Pantheon Slate
colors:
  surface: '#f6fafe'
  surface-dim: '#d7dadf'
  surface-bright: '#f6fafe'
  surface-container-lowest: '#ffffff'
  surface-container-low: '#f1f4f8'
  surface-container: '#ebeef3'
  surface-container-high: '#e5e8ed'
  surface-container-highest: '#dfe3e7'
  on-surface: '#181c1f'
  on-surface-variant: '#414a38'
  inverse-surface: '#2d3134'
  inverse-on-surface: '#eef1f5'
  outline: '#717a66'
  outline-variant: '#c0cab3'
  surface-tint: '#356b00'
  primary: '#356b00'
  on-primary: '#ffffff'
  primary-container: '#68b723'
  on-primary-container: '#1f4200'
  inverse-primary: '#89db46'
  secondary: '#005fae'
  on-secondary: '#ffffff'
  secondary-container: '#53a0fe'
  on-secondary-container: '#003666'
  tertiary: '#286c00'
  on-tertiary: '#ffffff'
  tertiary-container: '#5fb833'
  on-tertiary-container: '#164300'
  error: '#ba1a1a'
  on-error: '#ffffff'
  error-container: '#ffdad6'
  on-error-container: '#93000a'
  primary-fixed: '#a4f960'
  primary-fixed-dim: '#89db46'
  on-primary-fixed: '#0c2000'
  on-primary-fixed-variant: '#275000'
  secondary-fixed: '#d4e3ff'
  secondary-fixed-dim: '#a5c8ff'
  on-secondary-fixed: '#001c3a'
  on-secondary-fixed-variant: '#004785'
  tertiary-fixed: '#9cfa6c'
  tertiary-fixed-dim: '#81dc53'
  on-tertiary-fixed: '#072100'
  on-tertiary-fixed-variant: '#1d5200'
  background: '#f6fafe'
  on-background: '#181c1f'
  surface-variant: '#dfe3e7'
typography:
  headline-lg:
    fontFamily: Inter
    fontSize: 26px
    fontWeight: '600'
    lineHeight: 32px
    letterSpacing: -0.015em
  headline-md:
    fontFamily: Inter
    fontSize: 20px
    fontWeight: '600'
    lineHeight: 26px
    letterSpacing: -0.01em
  headline-sm:
    fontFamily: Inter
    fontSize: 16px
    fontWeight: '600'
    lineHeight: 22px
    letterSpacing: -0.005em
  title-md:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '600'
    lineHeight: 20px
    letterSpacing: 0em
  title-sm:
    fontFamily: Inter
    fontSize: 13px
    fontWeight: '600'
    lineHeight: 18px
    letterSpacing: 0.005em
  body-lg:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
    letterSpacing: 0em
  body-md:
    fontFamily: Inter
    fontSize: 13px
    fontWeight: '400'
    lineHeight: 18px
    letterSpacing: 0em
  body-sm:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
    letterSpacing: 0.01em
  label-md:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '500'
    lineHeight: 16px
    letterSpacing: 0.015em
  label-sm:
    fontFamily: Inter
    fontSize: 11px
    fontWeight: '500'
    lineHeight: 14px
    letterSpacing: 0.02em
  code-sm:
    fontFamily: JetBrains Mono
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
    letterSpacing: 0em
rounded:
  sm: 0.25rem
  DEFAULT: 0.5rem
  md: 0.75rem
  lg: 1rem
  xl: 1.5rem
  full: 9999px
spacing:
  gutter: 12px
  margin: 18px
  space-xs: 4px
  space-sm: 6px
  space-md: 12px
  space-lg: 18px
  space-xl: 24px
---

## Brand & Style

This design system draws direct inspiration from the elementary OS human interface guidelines, Pantheon desktop shell, and Granite UI patterns. It prioritizes clarity, unobtrusive chrome, physical-like precision, and immediate affordances tailored for focused desktop communication.

### Design Aesthetic: GTK4 Native / Refined Desktop Minimalist
- **Honest Materiality:** Surfaces emulate soft, matte-finished aluminum and crisp, anti-aliased app canvases. Chrome yields entirely to user-generated conversations.
- **HeaderBar & Sheet Logic:** Views utilize the dual-pane Pantheon HeaderBar convention, employing subtle 1px dividers, recessed action wells, and centered mode switches.
- **Clarity Over Embellishment:** Expressiveness lives in message rhythm, typographic alignment, and focused status accents rather than heavy decorative geometry.

### Personality & Demographics
- **Target Audience:** Open-source artisans, privacy-conscious professionals, and power users who value desktop ergonomics, keyboard-driven navigation, and native system integration.
- **Emotional Stance:** Calm, deliberate, dependable, and lightweight. The UI remains whisper-quiet until an interaction demands explicit focus.

## Colors

The color palette stays true to the elementary OS Granite palette conventions:

- **Primary (`#68b723` - Lime 500):** Applied to active messaging triggers, current-thread indicators, focus rings, and outgoing message bubbles.
- **Secondary (`#3689e6` - Blueberry 500):** Exclusively reserved for status signaling, verified badges, active hyper-references, and delivered/read receipt checkmarks.
- **Tertiary (`#3a9104` - Lime 700):** Utilized for structural borders on primary nodes, pressed/active states, and hover feedback on interactive primary chips.
- **Neutral (`#717579` - Slate Neutral):** Anchor for secondary text, inactive window HeaderBar titles, structural panel separators, and recessed input boundaries.

### Background & Surface Hierarchy
- **Canvas Base (`#fafafa`):** Clean, neutral grey desktop backdrop that minimizes visual fatigue during prolonged sessions.
- **Sidebar Surface (`#f2f3f5`):** Soft, tinted neutral surface creating immediate spatial separation between channel lists and the chat viewport without harsh outlines.
- **Card & Bubble Inset (`#ffffff`):** Pure white container surfaces for incoming messages and elevated context popovers.

## Typography

The typography centers on system clarity and high legibility across disparate pixel densities.

- **Typeface Selection:** Inter is specified alongside fallback system-ui fonts (`system-ui`, `-apple-system`, `Cantarell`) to ensure genuine native desktop rendering. JetBrains Mono is assigned for inline technical payloads and code snippets.
- **Scale Strategy:** In alignment with Granite conventions, type sizes are disciplined, avoiding exaggerated hero scales. Message stream readability takes precedence, using tight x-height calibration and optical kerning.
- **Rhythm & Line Heights:** Set strictly on 2px and 4px proportional multiples to align neatly with GTK box layouts.

## Layout & Spacing

The layout is built around a standard desktop dual-pane architectural model, adhering to elementary OS desktop ergonomics.

### Layout Mechanics
- **Base Rhythm:** A strict 6px baseline metric governs element spacing, inner paddings, and bubble clustering.
- **Sidebar Paneling:** Fixed default width of 320px (resizable between 260px and 420px), containing search, thread lists, and workspace indicators.
- **Chat Canvas:** Flexible fluid viewport with a max content reading column width of 840px for single-stream dialogues.
- **Split HeaderBar:** Unbroken horizontal bar atop the window, divided into two coordinated chambers matching the panel boundary via a subtle `1px solid rgba(0, 0, 0, 0.08)` hairline separator.

### Breakpoint Adjustments
- **Compact Viewport (< 680px):** Sidebar collapses into an overlay drill-down; HeaderBar switches to a contextual back-button navigation mode.
- **Standard Desktop (≥ 680px):** Full dual-pane view with persistent visual hierarchy, inline search, and conversational thread inspection.

## Elevation & Depth

Visual hierarchy uses tactile GTK4 styling: low-contrast borders, fine inner highlights, and controlled ambient drop shadows.

- **Window Canvas & HeaderBar:** The window border uses an outer hairline outline (`1px rgba(0, 0, 0, 0.12)`) and an internal highlight inset (`inset 0 1px 0 rgba(255, 255, 255, 0.8)`).
- **Surface Elevation:**
  - **Flat Tier (Message Stream & Sidebar):** Defined purely by background color contrast (`#fafafa` vs `#f2f3f5`) and a vertical 1px divider.
  - **Incoming Message Bubble:** `#ffffff` surface, bounded by `1px solid rgba(0, 0, 0, 0.07)` with a soft drop of `0 1px 2px rgba(0, 0, 0, 0.04)`.
  - **Outgoing Message Bubble:** `#68b723` surface, bounded by `1px solid #3a9104` with a drop of `0 1px 2px rgba(58, 145, 4, 0.20)`.
  - **Overlays & Popovers (Granite Sheets/Context Menus):** `0 4px 12px rgba(0, 0, 0, 0.10)`, accompanied by a crisp `1px solid rgba(0, 0, 0, 0.08)` perimeter rim.

## Shapes

The design system implements a rounded aesthetic that matches Granite's modern widget library.

- **Standard Widgets (`rounded`, 8px):** Buttons, text fields, menu containers, search bars, and inline code blocks.
- **Structural Cards & Message Bubbles (`rounded-xl`, 12px):** All incoming and outgoing message bubbles, status cards, and media embeds share this uniform radius.
- **Asymmetric Bubble Grouping:** In clustered messages from the same sender, adjacent sibling bubbles tighten their connecting corner radius to `4px` to signal grouping continuity.
- **Avatars & Status Dots:** Clipped as full circles (`pill-shaped`, 9999px).

## Components

### HeaderBar
- Split into sidebar actions (window controls, compose icon button) and active conversation context (channel avatar, channel title, search, and action overflow).
- Subtle horizontal gradient from top highlight to base; height locked to 48px.

### Buttons & Linked Controls
- **Granite ModeSwitch / Linked Groups:** Segmented controls where buttons are fused together with shared interior 1px borders.
- **Primary Buttons:** Finished in `#68b723` with `#ffffff` text, an outline of `#3a9104`, and an active pressed state of `#3a9104`.
- **Flat Secondary Buttons:** Transparent background, gaining a soft `rgba(0, 0, 0, 0.05)` fill on hover and `rgba(0, 0, 0, 0.09)` on press.

### Message Bubbles
- **Incoming:** `#ffffff` background, `12px` border radius, `#212121` text, `1px solid rgba(0, 0, 0, 0.07)` perimeter.
- **Outgoing:** `#68b723` background, `12px` border radius, `#ffffff` text, `1px solid #3a9104` border.
- **Read Receipts:** Integrated within message metadata line; a paired-check glyph rendered in `#3689e6` for read status and `#9ea1a6` for sent/delivered status.

### Input Fields & Compose Bar
- Rounded 8px text input well with a neutral background (`#ffffff`), `1px solid rgba(0, 0, 0, 0.15)` border, and a subtle inner shadow (`inset 0 1px 1px rgba(0, 0, 0, 0.04)`).
- On focus: 2px ring using `#68b723` at 40% opacity with a sharp `#3a9104` border transition.

### Chips & Badges
- Notification count badges: Rounded pill shape, filled with `#68b723` (or `#3689e6` for direct mentions), with crisp white text.
- Filter chips: 6px vertical padding, 10px horizontal padding, 8px border radius, resting on a `#e8e9eb` neutral surface.