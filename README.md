# glint-tracker

See where every Claude Code, Codex and Antigravity project stands, on your iPhone.

After each reply, this plugin writes a tiny status file for the current git repository to the Glint app's iCloud folder. The Glint **Projects** tab then shows, per project:

- where you left off, with nothing to maintain: the first line of the last reply (or, if that reply ended with a question, the question it is waiting on you to answer), the last thing you asked for, and your three most recent commits
- a progress ring from your plan's checkboxes (`- [x]` / `- [ ]`), and the next unchecked step
- when you last worked on it

A repository has one card, whichever tool you use in it.

## Install

**Claude Code**

```
/plugin marketplace add snowball-app1782/glint-tracker
/plugin install glint-tracker@glint
```

**Codex** (then open `/hooks` in Codex and trust the three glint-tracker hooks; Codex skips them until you do)

```
codex plugin marketplace add snowball-app1782/glint-tracker
codex plugin add glint-tracker@glint
```

**Antigravity CLI**

```
git clone https://github.com/snowball-app1782/glint-tracker
agy plugin install ./glint-tracker/plugin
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
- No roadmap yet? At the start of a session in such a repository, your coding agent offers to draft one from your README and plans. It offers once more if your plans go out of date and the progress ring disappears.

**Without a roadmap,** progress comes from the most recently modified Markdown file with checkboxes among `PLAN.md`, `.planning/**/*.md` and `docs/**/plans/*.md`, and its `**Goal:**` line (if any) is shown as the project goal.

At the start of every session the plugin reminds the agent to tick a plan's checkboxes as it finishes each step, so progress moves even when the work is tracked with todos or done by subagents. If the roadmap looks out of date (a phase left unchecked before a checked one, or no change in the last 15 commits), it asks the agent to compare it with the git log and tick the finished phases at the start of the session. A plan that is still unchecked 15 commits after its last change no longer drives the progress ring.

Checkboxes inside code blocks are ignored. Projects without any plan show only the last-worked time.

## Privacy

The file contains the repository folder name, the date of its first commit, the subjects and times of its three most recent commits, the first line (up to 160 characters) of your last request in that repository (short replies like "ok" and slash commands are skipped), the first line of the last reply, its closing question if any, and which tool wrote it, the roadmap's intro paragraph and phase names (or the plan's Goal line), and the headings and next step of the current plan. The last request and reply are kept in a local cache (`~/Library/Caches/glint-tracker`) between replies. It is stored only in your own iCloud Drive; nothing is sent anywhere else. Outside a git repository, or when the Glint folder does not exist, the hook does nothing.
