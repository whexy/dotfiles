---
name: design
description: Wenxuan's rules for user interfaces and documentation. Use when designing or building a UI, or writing, restructuring, or reviewing docs such as a README, guide, or runbook.
---

# Personal Design

Use these rules for my personal projects and whenever I explicitly ask you to
design or write something.

If you are modifying an existing project with an established design language
or documentation structure, follow that project's conventions instead unless I
explicitly ask otherwise. Still apply the wording rules below.

A project that should look like www.whexy.com takes its visual design from
the `frost` skill; these rules still apply.

When you brief a subagent to do this work, pass these rules on.

## The shared rule: everything earns its place

I am a knowledgeable reader with little time. Every piece of text, every
section and every element must give me information I need. If removing it does
not make the interface harder to use or the document harder to follow, remove
it. Whitespace is better than meaningless prose; a link is better than a
repeated explanation.

## Interfaces

### Pattern 0 — No useless text

Text must provide useful information.

Delete persistent text that only:

- explains an obvious UI
- decorates empty space
- adds mood or fake branding
- repeats information already conveyed visually
- teaches something the user only needs to learn once

Never invent copy just to complete a layout.

Avoid unnecessary secondary labels and descriptions. Let the layout do the
explaining: grouping, order, alignment, and emphasis already show what belongs
together and what matters most.

Avoid AI-style decorative copy such as:

- "Your X, made simple."
- "A familiar face. A new story."
- "People. In motion."
- uppercase eyebrow text with no information
- unnecessary title + subtitle + description stacks
- a hint beside a button that restates the button
- a disabled button labelled with an instruction ("Select items to import")
  instead of its action

Write for the user, not for the brief. Copy must not hand my instructions, the
stack, or the data model back to the user:

- the brief or the architecture: "Self-hosted on your cluster", "Processed
  client-side"
- field names turned into labels: "Save as known people" for `relation: known`
- the system's state instead of the user's: "Your upload is in the queue"

The test is whether reading it changes what the user does. "Files never leave
your browser" passes on a public file tool and fails on an internal utility.

If instructions are only occasionally useful, use:

- first-use hints
- tooltips
- hover hints
- `?` / info controls
- contextual help

Persistent text should normally communicate actual:

- state
- data
- identity
- navigation
- actions
- constraints
- warnings
- consequences

### Pattern 1 — No unmotivated decoration

Visual treatment follows the same rule as text. Motion, gradients, glows, blur,
borders and containers must show state, hierarchy, or the next action. "It
looked plain without it" is not a reason.

- Badges and status indicators mark states that are not the default: an error,
  a lost connection, a sync in progress. A state that is always true while the
  user is here (Active, Verified, Live) gets no badge.
- Animate an indicator only while work is in flight.
- Separate content with spacing, alignment and type size before borders. Don't
  nest cards in cards.
- No emoji in headings, labels or controls. An icon comes from one consistent
  set and makes its control clearer.
- Monospace is for code, identifiers and machine output, not for labels.
- Without an established design language, fit the domain. Don't fall back to a
  fashionable default: indigo gradients and aurora blobs, or the counter-trend
  of cream paper, editorial serif and terracotta.

## Documents

### Structure

- One page per reader goal. No two pages cover the same path; when two
  overlap, merge them or link one to the other.
- A README is a front door, not a second copy of the docs: what this is, why
  it matters, one way to start, and links. Anything longer lives on the docs
  site or in `docs/`.
- Lead with the main path. An alternative is one tip at the top, with its
  commands and a link, not a parallel section.
- The default path is what a real user does (for example, a real agent with
  their own key). Fallbacks for those who can't come after.
- Order sections in the order the reader acts. One step is one section:
  "clone, install, add keys, check" is a single "Set up" section if the reader
  does it in one go.
- Variants of one step are tabs or a sentence, not separate sections.

### What goes where

- Don't explain what a command does internally. Say what to run and what the
  reader gets.
- Prerequisites: one line each, saying what, a short why, and a link.
- Tables, measurements, platform caveats and edge cases go on their own page,
  linked from where they matter.
- Troubleshooting goes to a troubleshooting page, not into the happy path.
- Help that only some readers need goes in a collapsible block whose title
  says what is inside.

### Wording

- Never use a term before saying what it is.
- Say plainly what is optional before listing the options.
- Quantities say what they count ("the entire pilot dataset", not "every
  task").
- One point per paragraph: do this, then the alternative.
- Lists stay short. A bullet that needs a second sentence to be understood is
  a paragraph, or it is too detailed for this page.

### Accuracy

- Run every command you document and show only output you actually saw. Never
  invent output, flags, or versions.
- When moving content, keep it somewhere, and fix every inbound link and
  anchor.
- Don't write these rules into the project. They are for writing the
  documentation, not part of it.
