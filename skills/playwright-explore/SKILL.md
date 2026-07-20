---
name: playwright-explore
description: Drive a real browser through the Playwright MCP server to test a website by hand the way a user would — navigate, fill forms with realistic data, submit, and verify what actually happened. Use for exploratory testing, reproducing a reported bug, checking a flow before automating it, or turning a manual walkthrough into a committed spec. Requires the playwright-browser MCP server.
---

# Exploring a site as a real user

The `playwright-browser` MCP server gives you a live browser. You navigate, read
the page, fill things in, click, and check the result — the same loop a human
tester runs, except every step is scriptable and the end product can become a
permanent test.

This is the manual-testing counterpart to the rest of this plugin. Use it to
*find out* what happens; use `playwright-write-test` to *lock in* what should.

## Preflight — do this before touching anything

You are about to submit real data to a real running site. Before the first
action that writes anything:

1. **Establish what environment this is.** Ask the user directly if the URL is
   not unambiguously local or staging. `localhost`, `127.0.0.1`, `*.local`,
   `staging.*`, `dev.*`, and preview deploys are fine to proceed on.
2. **Stop and confirm for anything else.** A bare domain, a `www.` host, or
   anything you cannot classify: ask before writing data. Reading pages is fine.
3. **Confirm payments are in test mode** before entering any card number.
4. **Never proceed against production** on the user's say-so alone if the action
   is irreversible — a real order, a real email to a real person, a deletion.
   Describe what you are about to do and get explicit agreement for that action.

This is not ceremony. An agent filling forms on a live site can place orders,
email customers, and delete records, and none of that is undoable from here.

## The loop

```
browser_navigate       -> go to a URL
browser_snapshot       -> read the page (accessibility tree, not pixels)
browser_click / type   -> act, using refs from the snapshot
browser_snapshot       -> confirm what changed
```

**Work from snapshots, not screenshots.** `browser_snapshot` returns the
accessibility tree — structured, cheap, and it carries the element `ref` values
that `browser_click` and `browser_type` need. `browser_take_screenshot` is for
when you need to see rendering (layout, styling, a visual bug), not for
navigating.

`browser_find` searches the snapshot and returns matching nodes with context.
On a large page it is much cheaper than a full snapshot when you only need to
locate one element.

## Filling forms

`browser_fill_form` fills several fields in one call — prefer it over a chain of
`browser_type` calls for multi-field forms.

Enter data a real user would plausibly enter, but make it **unmistakably test
data**. Both properties matter: realistic data exercises validation the way
production traffic will, and identifiable data can be found and cleaned up
afterward. See [test-data.md](test-data.md) for the conventions, generators, and
payment test-card numbers.

Test the unhappy paths too — they are where bugs live and where manual testers
rarely go twice. Empty required fields, a malformed email, a too-short password,
an expired card, a quantity of zero, a 500-character name, leading whitespace.

## Verifying

Do not report "it worked" because the click did not error. Check the result:

- `browser_snapshot` — did the expected content actually appear?
- `browser_console_messages` — did the page throw? A silent JS error is the
  single most common thing manual testing misses.
- `browser_network_requests` — did the request fire, and what did it return?
  A form that "submitted" while the POST returned 500 looks identical to success
  in a screenshot.

The `browser_verify_text_visible`, `browser_verify_element_visible`, and
`browser_verify_value` tools make an explicit assertion rather than leaving you
to eyeball a snapshot. Use them when you mean to check something.

## Reporting what you found

For each issue: the exact steps, what you expected, what happened, and the
evidence (console error, failed request, screenshot). Distinguish clearly
between *this is broken* and *this surprised me* — the second is a question for
the user, not a bug report.

If you changed server state, say so explicitly at the end: what you created,
under what identifiers, and what needs cleaning up. Never leave that implicit.

## Promoting a session into a spec

The point of exploring is usually to end up with a test. Once a flow works:

1. `browser_generate_locator` gives you a proper Playwright locator for an
   element you interacted with — use it rather than hand-writing selectors from
   the snapshot.
2. Write the spec following `playwright-write-test`: role-based locators,
   web-first assertions, one behavior per test.
3. Run it: `npx playwright test <file>`. It must pass.
4. **Confirm it can fail** — break the expectation, see red, revert. A generated
   test that has never failed is not known to test anything.

A recorded walkthrough captures actions but not intent. The assertions are the
part you have to think about, and they are the part that makes it a test rather
than a macro.

## What the safety flags actually do

Be accurate about these, because overestimating them is how accidents happen:

- **`--isolated`** (on by default in this plugin) keeps the browser profile in
  memory. No cookies or logins persist between sessions, and your real browser
  profile is untouched. This is real isolation, and it is the useful one.
- **`--allowed-origins` / `--blocked-origins`** filter which origins the browser
  may request. Playwright's own documentation states these **do not serve as a
  security boundary and do not affect redirects.** Treat them as a guardrail
  against accidents, never as a control that will stop a determined path to a
  live endpoint.
- **`--secrets <file>`** replaces matching plain text in tool *responses*, so a
  password that appears in a page dump is redacted before you see it. Per the
  implementation's own comment, it is "a convenience and not a security
  feature." It does **not** let you type a credential without knowing it, and it
  does not protect the site.

The controls that actually work are environmental: point the browser at a
non-production environment, use test-mode payment keys, and use accounts whose
data you are willing to lose.

## Setup

The `playwright-browser` MCP server ships with this plugin and starts
automatically. It runs headed so you can watch. To change that, or to pin an
origin allowlist, copy the plugin's `.mcp.json` into your project and edit the
args — a project-level `.mcp.json` takes precedence.

Related: `playwright-write-test` (turning findings into specs),
`playwright-debug` (when a generated test then fails), `playwright-auth`.
