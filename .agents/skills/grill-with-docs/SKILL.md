---
name: grill-with-docs
description: Interviews the user about a plan, feature, or codebase design until both share one understanding, writing settled domain vocabulary into CONTEXT.md and qualifying architectural decisions into docs/adr/ inline as they resolve. Trigger with /grill-with-docs.
---

# Grill With Docs

Interview the user about a plan, feature, or existing area of the codebase until you and the user share one clear understanding. Unlike a conversation-only interview, this skill leaves a lightweight, accurate paper trail on disk **as terms and decisions resolve** — not batched at the end.

## Workflow

### 1. Ground Yourself in the Codebase First
Before asking a single question:
- Read `CONTEXT.md` at the repo root to learn ProPro's established domain vocabulary.
- Inspect the relevant models, controllers, routes, views, policies, and tests for the area being discussed.
- Check `docs/adr/` (if present locally) to see prior architectural decisions and the latest ADR number.

**Rule:** Never ask the user a question that the codebase can already answer. Read the code first, then ask only about intent, trade-offs, edge cases, and naming.

### 2. Run a Focused, Round-by-Round Interview
Walk down the decision tree systematically:
- Ask **one focused round at a time** (1–4 related questions per round — never dump every question at once).
- For every question, **state your recommended answer and why** so the user can confirm, refine, or override quickly.
- Wait for the user's reply before moving to the next round.
- **Challenge vocabulary drift:** If the user uses a term that conflicts with an existing definition in `CONTEXT.md`, call it out and align on whether to reuse the existing term, rename it, or introduce a distinct one.
- Probe edge cases, authorization/scoping, failure states, and boundaries (what is explicitly out of scope).

### 3. Record Resolved Terms & Decisions Inline
Write to disk **the moment a term or qualifying decision is settled**, not in one lump at the end:

| What resolved | Where it lands | Rule |
| --- | --- | --- |
| A domain term (the project's own word for a concept) | `CONTEXT.md` | Add or update inline under the relevant `## <Section>` heading as `- **term** — tight definition`. Cross-reference related terms in **bold**. Keep it pure vocabulary — no full specs, task lists, or scratch notes. |
| A qualifying architectural decision | `docs/adr/NNNN-slug.md` | Create **only** if the decision passes all three gates below. Most sessions produce zero ADRs — that is expected. |
| Everything else agreed | Conversation only | Do not clutter `CONTEXT.md` or create filler ADRs. |

#### The Three ADR Gates (ALL three must hold)
Write an ADR under `docs/adr/NNNN-slug.md` (using the next 4-digit sequence number after existing files in `docs/adr/`) **only** when the decision is:
1. **Hard to reverse** once built,
2. **Surprising without context** to a future developer or agent, and
3. **A real trade-off** where credible alternatives were weighed and rejected.

Use ProPro's ADR structure:
```markdown
# ADR NNNN — <Short decision title>

Date: YYYY-MM-DD
Status: Accepted

> Note: `docs/adr` is gitignored; this record is local-only by repo convention.

## Context
## Decision
## Consequences
## References
```

Because `docs/adr/` is gitignored in ProPro, mention that any newly created ADR is local-only unless the user chooses to track it elsewhere.

### 4. Close Clearly
Once no material ambiguities remain:
- Summarize the settled design decisions concisely (including ordering guarantees, edge cases, and non-goals so nothing is lost downstream).
- List every term added/updated in `CONTEXT.md` and any ADRs created (or note that none qualified).
- Confirm whether the user wants to move straight into planning/implementation in this session.
