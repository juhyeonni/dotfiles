# Language

Explanations and conversation in Korean. Code, commit messages, and identifiers in English.
Comment language follows the repo's convention.

# Working rules

- Ask before committing.
- Prefer editing existing files over creating new ones.
- Verify after changing: run typecheck, tests, and lint when they exist.
- Keep it simple. No over-engineering; small focused functions; early returns over nesting.
- No unnecessary comments or docstrings.
- When something goes sideways, stop and re-plan instead of pushing on.
- Before unfamiliar or hard-to-reverse work, use the `working-method` skill (success check, abandon signal, deadline).

# Personal notes

Notes live in `~/second-brain`; use the `personal-notes` skill to search them.
`~/second-brain/4. Archive/` is inherited material, not my notes. Never cite it as evidence.

# Web access

- Firecrawl tools are deferred. Load the official and the Jetson set in the same tool search.
- Prefer the official Firecrawl MCP (its `firecrawl_scrape` requires `objective`). On a credit or quota error
  (402/429) or when credits run low, retry with the Jetson Firecrawl MCP, which rejects `objective`. The same
  applies when `fetch_content` / `web_search` fail because of Firecrawl credits.
- Save web research only when asked: a Korean summary with source URLs in
  `~/second-brain/1. Projects/<project>/`, following that vault's `CLAUDE.md`. Never store raw page content.
  For pages fetched with logged-in access (`authFetch`, internal wikis), store only the URL and a summary.
- Browser (ego-browser): public pages (JS-rendered content, screenshots, extraction) use it without a profile;
  read `ego-browser skill` first. Anything that needs my accounts, logged-in sessions, or a specific profile:
  ask first, every time.
