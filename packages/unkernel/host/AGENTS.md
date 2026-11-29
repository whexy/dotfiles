## Design rules (Frost)

This project uses Frost, the design language of www.whexy.com. Values
come from the wxstack Frost assets imported by `site/styles.css`; modes,
components and blocks are described by the `frost` skill, which also
holds the page, component and review procedures. Load it for any UI
work. TabOS is a dashboard-mode screen with a full-width workspace for
terminal and Wayland panes. Its terminal uses the always-dark
`terminal` surface and the shared dotfiles terminal font.

- Decide each screen's mode first: content (posts, docs, profile; the blog) or dashboard (data, admin, tools, monitoring). Ask when a screen mixes both. Each mode has its own blocks, motion and limits, and borrowing across them is how a calm page turns busy or a dashboard turns cramped.
- Take every color, radius, shadow and font from `tokens.css`, and never write a hex code, px value or arbitrary `[...]` class outside it. A stray value is how a design drifts one screen at a time.
- Write semantic tokens (`text-ink-muted`, `bg-canvas`, `border-line`, `outline-accent`), not primitives (`text-neutral-500`). Names that say what a value is for survive a palette change and a theme switch.
- Make every screen work in light and dark through tokens alone: never write `dark:` or `prefers-color-scheme`, and set `data-theme` only on `<html>`. A page that decides its own dark values drifts from every other page; if a value must differ by theme and no token does, ask.
- Use only the `neutral` grays. Warm or cool grays fight the colored glow behind the glass.
- Reach for a Frost class (`glass-card`, `panel`, `paper`, `btn-glass`, `segmented`, `badge`, `data-table`, …) before writing utilities, and promote a pattern into `components.css` once it repeats three times. One definition keeps every instance identical.
- Put long-form text, data and forms on opaque surfaces (`paper`, `dialog`, `drawer`, `popover`), never on glass. Blurred, tinted backgrounds cost legibility.
- Use `accent` (the dusty rose) only for link highlighting, focus rings, text selection and a selected chart range. A single functional color stays meaningful only if it is never decoration.
- Use `ok`, `warn` and `danger` only for the state of something (healthy, near a limit, failed), only in dashboard mode, and only through `badge`, `chip`, `notice`, `meter`, `error-text` or `btn-danger`. Color that marks state cannot also mark identity or decoration.
- Keep decoration behind glass: tints and blobs at low opacity, `-z-10`, with content in `relative z-10`; content cards use the pastel recipe, dashboard cards the mid-tone one, and `canvas-glow` is for dashboards only. Text and controls stay neutral so the page reads calm.
- In charts, color means identity only: give each entity a `series-N` slot in order and keep it across the page, draw totals in `series-total`, and never color text. A hue that also meant size, rank or good/bad could no longer say which entity it is.
- Draw charts on `paper`, never on glass, following `references/charts.md` in the `frost` skill, and color SVG marks through CSS variables so a theme switch needs no redraw. Thin lines lose legibility over a blurred background.
- Give depth with light, not lines: hairline `line` borders and `shadow-sm shadow-black/5`, never heavy borders or dark shadows. Heavy edges break the frosted look.
- Keep content pages in the single `max-w-content` (720px) column; dashboards use the full-width Dashboard shell. One column is the site's reading rhythm, and data needs the room.
- Make page-level surfaces square and edge to edge below `sm`, and step the radius down when nesting (3xl > 2xl > xl > lg). Phone screens are too narrow to spend on gutters, and nested equal radii look misaligned.
- Use `text-sm` as the UI size, `font-title` (Lato) for headings and controls, and `font-article` (Fira Sans) for reading text. Two families with fixed jobs keep chrome and content distinct.
- Animate with `duration-150` for color and `duration-200` for everything else, never lift past `scale-[1.02]`, and let the base layer's reduced-motion rule stand. Calm motion is part of the look.
- While a dashboard loads, keep the old content dimmed (`aria-busy` on the shell, `busy-fade`, `busy-spin`), never a blank page or skeletons. Readers keep their place, and the page stays readable between answers.
- Give every interactive element a visible focus: the accent ring comes from the base layer; never remove it. Keyboard users need to see where they are.
- Build only states and variants that exist in the component reference. An agent that sees a documented-but-unbuilt variant will keep reaching for it.
- When a decision is listed in the open questions, ask the user before choosing. Reasonable guesses quietly become the design.
