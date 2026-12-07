---
name: issue
description: "Draft and file GitHub issues in danbooru/danbooru. Checks for duplicates, confirms bugs exist, writes short drafts, has a fresh agent review them for clarity, and shows them for approval before posting. Use when asked to draft, file, open, or create an issue, or to turn a bug report or forum post into an issue."
argument-hint: "<what the issue is about, or several things to file>"
---

# Issue

Drafts issues for **danbooru/danbooru**. The issue is about `$ARGUMENTS`, or what's being discussed in the conversation if that's empty. When there are several, do each step for every issue, but show all the drafts together and ask once.

This repo is public. Exploitable vulnerabilities go in a private security advisory instead (see [SECURITY.md](../../../SECURITY.md)). Ask if you aren't sure whether something is safe to post publicly.

## 1. Check it isn't already filed

Read the titles of all open issues (there are a few hundred), since a duplicate can use completely different words:

```bash
gh issue list --repo danbooru/danbooru --state open --limit 2000 --json number,title,labels --jq '.[] | "\(.number) \(.title) [\([.labels[].name] | join(", "))]"'
```

Then read the bodies of the open issues with a matching label (e.g. `--label "Source Support"` for an extractor bug) or a related title, and search closed issues with a few keywords:

```bash
gh issue list --repo danbooru/danbooru --state open --label "<label>" --limit 200 --json number,title,body
gh issue list --repo danbooru/danbooru --state closed --search "<keywords>" --limit 20
```

If it's already filed, say so with a link and whether it's open or closed, and stop. If a closed issue covers the same thing, say whether the bug came back or is different. Related issues that don't cover it can be mentioned in the body (`Related: #N`).

## 2. Confirm bugs exist

Before drafting a bug, confirm it, since reports (including the user's own memory of one) often get the symptom or cause wrong. Use whichever fits:

- A test that reproduces it: a throwaway functional or unit test, deleted afterwards (see AGENTS.md for how to run tests).
- Running the code locally, e.g. an extractor on the reported URL with `bin/rails runner`.
- A read-only request to the site or API, like `curl 'https://danbooru.donmai.us/posts/1234.json'`. Never do anything on the live site that changes data, like uploading, editing, or voting.
- Tracing the code path, when it's clear enough to be sure.

Check that it isn't already fixed on `master`, or in a commit that hasn't been deployed yet. Tell the user in the chat how it was confirmed, and correct the report if the cause turned out to be different. If it can't be confirmed, say what's missing (e.g. an example URL, or credentials for a site) and ask before drafting it. Features and tasks skip this step.

## 3. Pick a type and labels

- **Type:** one of the org's issue types (`gh api orgs/danbooru/issue-types --jq '.[].name'`): `Bug` for something broken, `Feature` for something new, `Change` for changing how something works, `Task` for a piece of work like a cleanup or refactor.
- **Labels:** zero or more existing labels for the area, like `Source Support`, `Performance`, or `Mobile` (`gh label list --repo danbooru/danbooru`). Most issues get zero or one. Don't create labels.

## 4. Draft it

Keep it short. A brief statement of the bug is usually enough for a maintainer to know how to fix it.

- **Title:** says what's wrong (for bugs) or what's wanted (for features), in plain words. E.g. "Some Xiaohongshu video uploads fail with "File is not an image or video"". No parenthetical details.
- **Body for bugs:** one to three sentences: what goes wrong, an example URL, and the cause in a clause if it's known. Then a line saying where it was reported, if anywhere (a forum post URL), and related issues.
- **Body for features and tasks:** the problem first, then what's wanted. If there's a choice to make, list the options under `Options:`, one line each with its main trade-off.
- **Keep the fact that pins down the bug.** E.g. "the original video is a QuickTime file (`ftypqt`)", or which fields trigger a false warning. Trimming shouldn't lose it.
- **Leave out:** repro steps when the bug statement already says how to trigger it, how it was investigated, sample sizes and measurements, internal names that don't help a reader (variable names, JSON keys), and fix plans. Supporting detail goes in the chat, not the issue.
- **Prefer a short code example over an abstract explanation** when the problem is a code pattern. E.g. two lines showing a query per record, not a sentence describing it.
- **Use simple phrases** over precise ones: "makes pages slow" or "uses a lot of memory", not "ties up a web thread for 65 seconds".
- Use full URLs (`https://danbooru.donmai.us/posts/1234`), not DText shortlinks like `post #1234`, which GitHub doesn't link. `#N` is a GitHub issue.
- No secrets, private data, or `@` mentions. Don't hard-wrap: GitHub shows line breaks in issues as written.

Example bug:

```markdown
Some Xiaohongshu videos fail to upload with "File is not an image or video" because the original video is a QuickTime file (`ftypqt`), which `FileTypeDetector` doesn't recognize as MP4. Example: https://www.rednote.com/discovery/item/...

Reported in https://danbooru.donmai.us/forum_posts/479701. Related: #6651.
```

Write each draft to `drafts/issue-<short-slug>.md` in the repo root, with `Title:`, `Type:`, and `Labels:` lines, a blank line, then the body. Add `drafts/` to `.git/info/exclude` if it isn't ignored yet. Drafts are never committed.

## 5. Have a fresh agent review them

After a long investigation it's hard to tell what a reader without that context will understand. Start one subagent for the whole batch (`subagent_type: "general-purpose"`, `model: "sonnet"`), and give it only the draft files and the rules in step 4, not the conversation or the investigation. Ask it, for each draft:

1. In one sentence each: what's broken or wanted, and what's the key fact a fixer needs?
2. What's unclear, or would need the conversation to understand?
3. What could be cut without losing anything a fixer needs?

If its answer to 1 doesn't match the bug, the draft is unclear. Revise the drafts from its answers, without cutting the key fact, then show them. Mention briefly what the review changed.

## 6. Show the drafts, then ask

Show each draft numbered, with its title, type, labels, and body, and say the files can be edited by hand. Ask once, and file only the ones approved ("file 1 and 3"). If changes are asked for, edit the file and show it again.

Before posting, reread each draft file. If it was edited by hand, the file wins; if the edit changes more than wording, show it and ask again. Then post the body (everything after the header lines), written to a temp file:

```bash
gh issue create --repo danbooru/danbooru --title "<title>" --type <type> [--label "<label>"] --body-file <body file>
```

## 7. Report

Link each issue as `[danbooru/danbooru#N](https://github.com/danbooru/danbooru/issues/N)`. Delete the draft files that were filed, and leave the rest.

A commit that fixes the issue is titled `Fix #N: <issue title>` (see [CONTRIBUTING.md](../../../CONTRIBUTING.md#commit-messages)), so GitHub closes the issue when it's merged.
