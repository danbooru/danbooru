# AGENTS.md

This file provides guidance for coding agents working in this repository. It's meant for coding agents, but the information may be useful for humans as well.

## Project Overview

- Backend: Ruby on Rails, with PostgreSQL for the database, Redis for caching, GoodJob for background jobs.
- Frontend: Server-rendered HTML, with Tailwind-style CSS (in `utilities.scss`), Alpine.js and jQuery for interactivity, SimpleForm for forms, ViewComponents for reusable HTML/CSS/JS components.
- Testing: Minitest, with shoulda-context for structure, shoulda-matchers for RSpec-style matchers, FactoryBot for creating objects, Faker for generating fake data, Mocha for mocking.
- Development environment: Devcontainer inside Docker, with the Rails app, PostgreSQL, and other services in separate containers.

## Development Guidelines

- Read `CONTRIBUTING.md` before making changes. It lists common mistakes to avoid. (Claude Code loads it automatically through the import at the end of this file.)
- Use test-driven (red/green) development. Write tests first, then write code to make the tests pass.
- Always write tests to reproduce a bug before attempting to fix it.
- Always write tests specifying how new features should work before implementing the feature.
- Tests written first are scaffolding, not all of them belong in the commit. Before committing, discard the ones that only pin down internals, like whether a method calls another method, the number of queries, or the exact code path taken, and keep the ones that test externally visible behavior (see the Tests section of `CONTRIBUTING.md`). Don't drop a test just because it fails.
- When running tests, send their output to a temp file so that they can be reviewed on demand. Do not pipe them directly through grep or rg.
  Do not remove them immediately after reading in the same command: that defeats the purpose of saving the output.
- Always adversarially analyze your changes: consider every line of code potentially abusable by a bad actor, and design with security in mind. See the "Security" section of `CONTRIBUTING.md` for bugs to avoid.
- Lint files after you're done editing them. Fix any lint errors introduced by your changes, but not any lint errors that were already present.

## General Guidelines

- Do not run destructive git commands (for example: `git reset --hard`, `git checkout --`, `git clean`, etc) unless explicitly requested.
- Do not run `git push` unless explicitly requested.
- Before opening a pull request, or changing an open one's commits, title, or description, by any means (`gh pr create`, `gh pr edit`, a force push, or another skill or command), follow the `pr-draft` skill in `.agents/skills/pr-draft/SKILL.md`.
- Use Ruby scripts instead of Python or Bash when possible. Ruby is the language used by this codebase.
- Prefer `rg` over `grep`. `rg` is faster.
- Do not try to run `rm` with insecure variables or paths: it'll be blocked by the command evaluator.
- Use `sudo apt-get install --update <package>` if you need to install a new package in the devcontainer.
- Use the debugger instead of guessing at the source of a problem.
- Don't remove tests if the test is failing and you can't fix it.
- Place temporary files in `/tmp`. Delete them when you're done.
- Place persistent untracked files (e.g. artifacts, plans, scratch outputs that the user needs to review) in `.agents/artifacts/`. It is gitignored and preserved across devcontainer rebuilds.
- When the user requests a code review or security probe that emits a large amount of information, generate a human-readable markdown file in `.agents/artifacts/` and offer it to the user. Include a summary table of results at the start.
- See `docs/` or look for `README.md` files in each folder if you need more information.
- Propose updates to AGENTS.md, CONTRIBUTING.md, skills, or other documentation if you think it would be helpful for future agents.

## Commands

| Command | Description |
|---------|-------------|
| `bin/rails test <file>` | Run tests for a single file. |
| `bin/rails test -n '/test name/' <file>` | Run a specific test by name. |
| `bin/rubocop <file>` | Lint a Ruby file. |
| `npx eslint <file>` | Lint a JavaScript file. |
| `npx stylelint <file>` | Lint a CSS file. |
| `bin/dev ps` | Show running Docker containers. |
| `bin/dev logs <container>` | Show logs for a specific container. |
| `bin/dev exec <container> <CMD>` | Run a command in a specific container. |
| `bin/rdbg -A danbooru 12345` | Attach debugger to Rails server running in `danbooru` container on port 12345. |
| `bin/rbtrace --firehose --exec <CMD>` | Trace execution of a Ruby process (see `bin/rbtrace --help` for more options). |
| `bin/dev-exec <CMD>` | Run a command in the devcontainer, in the folder matching the current one. |

## Devcontainer

- Ruby, Rails, and the other tools run in the devcontainer, where the repo is mounted at `/danbooru`. If you're on the host (your working directory isn't under `/danbooru`), prefix commands with `bin/dev-exec`, e.g. `bin/dev-exec bin/rails test test/unit/post_test.rb`. Use it instead of `docker exec` or `bin/dev exec devcontainer`.
- `bin/dev-exec` works from worktrees inside the repo. If the worktree's branch doesn't have it yet, run the main checkout's `bin/dev-exec` from inside the worktree.
- Git records each worktree's absolute path, which differs between the host (e.g. `~/src/danbooru/...`) and the devcontainer (`/danbooru/...`). Run git commands for a worktree on the same side it was created on. If you work from the host, create worktrees inside the repo folder so they're visible in the devcontainer and `bin/dev-exec` can find them.
- `tmp/` in the devcontainer is a tmpfs, separate from `tmp/` on the host. Files written there from the devcontainer aren't visible on the host; use `.agents/artifacts/` instead for untracked files that need to persist or be shared with the user.
- Put a `timeout` on commands that wait for something, like the server starting. The site is served at `http://localhost:3000`, on both the host and in the devcontainer.

## Contributing guidelines

@CONTRIBUTING.md
