# glint-tracker

See where every Claude Code project stands, on your iPhone.

After each Claude Code reply, this plugin writes a tiny status file for the current git repository to the Glint app's iCloud folder. The Glint **Projects** tab then shows, per project:

- a progress ring from your plan's checkboxes (`- [x]` / `- [ ]`)
- the next unchecked step (and the heading it sits under)
- when you last worked on it

## Install

```
/plugin marketplace add snowball-app1782/glint-tracker
/plugin install glint-tracker@glint
```

Requires the Glint iPhone app (opened once, signed in to the same iCloud account as this Mac).

## Where progress comes from

**With a roadmap (recommended).** Put a `ROADMAP.md` at the repository root (or `.planning/ROADMAP.md`):

```markdown
# My App
One paragraph saying what this project is.

- [x] Phase 1: Core → [plan](docs/plans/phase1.md)
- [ ] Phase 2: Sync → [plan](docs/plans/phase2.md)
- [ ] Ship to the App Store
```

- Each top-level checkbox is a phase; the last one is the goal. Indented items are ignored.
- The first unchecked phase is the current one. Its linked plan (path relative to the roadmap) supplies the steps.
- The ring shows `(finished phases + current plan progress) / phases`. Tap a card to see the intro, the goal, the phases and the current plan's headings.
- Keep it current: link a plan when you start a phase, check the phase when it is done.
- No roadmap yet? At the start of a session in such a repository, Claude offers to draft one from your README and plans.

**Without a roadmap,** progress comes from the most recently modified Markdown file with checkboxes among `PLAN.md`, `.planning/**/*.md` and `docs/**/plans/*.md`.

Checkboxes inside code blocks are ignored. Projects without any plan show only the last-worked time.

## Privacy

The file contains the repository folder name, the date of its first commit, the roadmap's intro paragraph and phase names, and the headings and next step of the current plan. It is stored only in your own iCloud Drive; nothing is sent anywhere else. Outside a git repository, or when the Glint folder does not exist, the hook does nothing.
