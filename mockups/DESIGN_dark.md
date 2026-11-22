---
name: Granite Dark Iris
colors:
  surface: '#131313'
  surface-dim: '#131313'
  surface-bright: '#393939'
  surface-container-lowest: '#0e0e0e'
  surface-container-low: '#1b1c1c'
  surface-container: '#1f2020'
  surface-container-high: '#2a2a2a'
  surface-container-highest: '#353535'
  on-surface: '#e4e2e1'
  on-surface-variant: '#c0cab3'
  inverse-surface: '#e4e2e1'
  inverse-on-surface: '#303030'
  outline: '#8a947f'
  outline-variant: '#414a38'
  surface-tint: '#89db46'
  primary: '#89db46'
  on-primary: '#193800'
  primary-container: '#68b723'
  on-primary-container: '#1f4200'
  inverse-primary: '#356b00'
  secondary: '#a5c8ff'
  on-secondary: '#00315e'
  secondary-container: '#0170cc'
  on-secondary-container: '#f1f4ff'
  tertiary: '#c8c6c6'
  on-tertiary: '#303030'
  tertiary-container: '#a5a3a3'
  on-tertiary-container: '#3a3a3a'
  error: '#ffb4ab'
  on-error: '#690005'
  error-container: '#93000a'
  on-error-container: '#ffdad6'
  primary-fixed: '#a4f960'
  primary-fixed-dim: '#89db46'
  on-primary-fixed: '#0c2000'
  on-primary-fixed-variant: '#275000'
  secondary-fixed: '#d4e3ff'
  secondary-fixed-dim: '#a5c8ff'
  on-secondary-fixed: '#001c3a'
  on-secondary-fixed-variant: '#004785'
  tertiary-fixed: '#e4e2e1'
  tertiary-fixed-dim: '#c8c6c6'
  on-tertiary-fixed: '#1b1c1c'
  on-tertiary-fixed-variant: '#474747'
  background: '#131313'
  on-background: '#e4e2e1'
  surface-variant: '#353535'
typography:
  headline-lg:
    fontFamily: Inter
    fontSize: 26px
    fontWeight: '700'
    lineHeight: 32px
    letterSpacing: -0.02em
  headline-md:
    fontFamily: Inter
    fontSize: 20px
    fontWeight: '600'
    lineHeight: 26px
    letterSpacing: -0.015em
  headline-sm:
    fontFamily: Inter
    fontSize: 16px
    fontWeight: '600'
    lineHeight: 22px
    letterSpacing: -0.01em
  body-lg:
    fontFamily: Inter
    fontSize: 15px
    fontWeight: '400'
    lineHeight: 22px
  body-md:
    fontFamily: Inter
    fontSize: 13.5px
    fontWeight: '400'
    lineHeight: 19px
  body-sm:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
  label-md:
    fontFamily: Inter
    fontSize: 11.5px
    fontWeight: '600'
    lineHeight: 14px
    letterSpacing: 0.02em
  label-sm:
    fontFamily: Inter
    fontSize: 10.5px
    fontWeight: '500'
    lineHeight: 13px
  code-sm:
    fontFamily: JetBrains Mono
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
rounded:
  sm: 0.25rem
  DEFAULT: 0.5rem
  md: 0.75rem
  lg: 1rem
  xl: 1.5rem
  full: 9999px
spacing:
  gutter: 0.75rem
  margin: 1rem
  space-xs: 0.25rem
  space-sm: 0.5rem
  space-md: 0.75rem
  space-lg: 1rem
  space-xl: 1.5rem
---

## Brand & Style

This design system translates the thoughtful, human-centric visual language of elementary OS Granite and GTK4 into a refined, native-feeling messaging client. The interface evokes quiet focus, digital craftsmanship, and system-level coherence. 

Drawing from modern desktop minimalism combined with tactile GTK4 ergonomics, the UI employs distinct slate structural planes, crisp 1px hairpins, subtle inner highlights, and purposeful micro-interactions. The target audience values precision, open desktop aesthetics, and distraction-free communication. Visual weight is communicated through natural luminance stepping rather than heavy dropshadows, ensuring conversations feel grounded, legible, and distinctly integrated into an artisanal Unix-like desktop environment.

## Colors

The palette directly reflects the elementary OS Granite dark stylesheet specifications:

- **Primary (`#68b723` / Lime 500):** Reserved for outgoing message bubbles, primary interactive states, and confirmed actions. Ensures immediate sender recognition with vibrant, high-contrast clarity.
- **Secondary (`#3689e6` / Blueberry):** Used for informational accents, active input focus rings, hyperlink runs, and read receipts (double-check verification).
- **Tertiary (`#383838` / Slate Container):** The background for incoming chat bubbles, search fields, and contextual popovers.
- **Neutral (`#242424` / Granite Surface):** Base chrome for sidebars and headers, transitioning down to `#1a1a1a` for the conversation canvas.
- **Text & Borders:** High-clarity typography defaults to `#f0f0f0` for primary content and `#a0a0a0` for timestamps and metadata. Structural boundaries rely on crisp 1px dividers tinted at `rgba(255, 255, 255, 0.08)` or solid `#3a3a3a`.

## Typography

Typography prioritizes extreme desktop legibility, balanced metrics, and GTK-standard visual weight. Inter serves as the primary system UI and message copy font, selected for its neutral geometry and optical precision across dense lists. JetBrains Mono is utilized for inline technical identifiers, snippets, and encryption verification hashes.

- **Scale Usage:** `body-md` (13.5px) is the baseline standard for chat message bubbles and sidebar thread previews, adhering to standard GTK desktop scale. `headline-sm` governs chat header names and panel sections.
- **Hierarchy:** Strict contrast is maintained through font weight and color reduction rather than drastic size shifts, preserving a compact, utilitarian interface layout.

## Layout & Spacing

The layout follows a traditional desktop split-pane architecture:
- **Navigation & Thread List Sidebar:** Fixed-width column (280px–340px) or responsive slide-over on narrow viewports, anchored on `@bg_color` (`#242424`).
- **Active Thread Stage:** Fluid pane anchored on `@base_color` (`#1a1a1a`), containing message stream and input dock.
- **Contextual Inspector / Media Drawer:** Optional collapsible 300px panel for thread metadata, shared media, and encryption parameters.

The spacing rhythm is governed by a compact 4px/8px modular base. Elements sit tight yet breathable: conversation messages cluster with `space-xs` (4px) between sequential messages from the same sender, and `space-md` (12px) between distinct senders. Outer padding around the message viewport maintains a consistent `space-lg` (16px) margin.

## Elevation & Depth

Visual hierarchy uses GTK4-style tonal layering paired with crisp hairline borders rather than heavy, diffuse blurs.

- **Level 0 (Canvas Base):** `#1a1a1a` — The deepest surface, hosting the primary conversation scroll.
- **Level 1 (Sidebars & Toolbars):** `#242424` — Elevated structural panels separated from the canvas by a vertical 1px border (`rgba(255, 255, 255, 0.08)`).
- **Level 2 (Containers & Incoming Bubbles):** `#333333` to `#383838` — Surface-level modules with a subtle 1px top border highlight (`rgba(255, 255, 255, 0.05)`) creating a beveled desktop effect.
- **Level 3 (Floating Windows & Menus):** Popovers, context menus, and tooltips use `#2c2c2c` supported by an ambient drop shadow: `0 8px 20px rgba(0, 0, 0, 0.45)`, framed by a definitive 1px border of `rgba(255, 255, 255, 0.12)`.

## Shapes

The design system incorporates the iconic rounded geometry of elementary OS Granite widgets. Interactive surfaces balance modern curvature with functional density:

- Standard controls (text entries, flat buttons, and list rows) adopt `rounded` (8px / 0.5rem).
- Chat message bubbles use asymmetrical radius logic: a uniform 12px curvature on all corners except the terminal anchor corner (bottom-left for incoming, bottom-right for outgoing), which tightens to 4px.
- Avatars, unread counters, and micro-tags leverage full pill/circular treatments.

## Components

### Buttons & Window Controls
- **Standard Button:** Background `#383838`, 1px border `rgba(255,255,255,0.08)`, 8px border radius. Hover state lightens background to `#424242`; active press shifts to `#2c2c2c` with an inset shadow hint.
- **Primary / Suggested Action:** Solid Lime 500 (`#68b723`) fill with white text (`#ffffff`), font weight 600. Active state dims to `#5aa01e`.

### Message Bubbles
- **Incoming:** `#333333` fill, crisp `#f0f0f0` body text, 1px outline of `rgba(255, 255, 255, 0.05)`. Timestamps render in `#a0a0a0`. Max-width spans 70% of conversation canvas width.
- **Outgoing:** `#68b723` (Lime 500) fill, pure `#ffffff` text. Timestamps set in `rgba(255, 255, 255, 0.75)`. Read receipts display double ticks colored in Blueberry (`#3689e6`) against outgoing bubbles or embedded metadata bars.

### Input Fields & Search Bars
- Recessed surface styling (`#1e1e1e`), 1px outline of `#3a3a3a`, inner padding `8px 12px`.
- Focus triggers a 2px outer ring in Blueberry (`#3689e6`) with no offset, transitioning smoothly over 150ms.

### Thread List & Sidebar Rows
- Interactive list rows have an 8px radius with a 4px horizontal margin within the sidebar.
- Selected state adopts an elementary OS Granite active row treatment: background `#383838`, with a 3px vertical accent bar in Lime 500 (`#68b723`) along the leading edge. Unread indicator dots use Lime 500.

### Checkboxes & Radio Buttons
- 16px square (checkbox) or circle (radio), 1px border `#4a4a4a`, background `#2c2c2c`.
- Checked state transitions to `#68b723` fill with a crisp white tick or center pip.