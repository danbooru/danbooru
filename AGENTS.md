# AGENTS.md

This file provides guidance for coding agents working in this repository. It's meant for coding agents, but the information may be useful for humans as well.

## Development Guidelines

- Read `CONTRIBUTING.md` before making changes. It lists common mistakes to avoid. (Claude Code loads it automatically through the import at the end of this file.)
- Use test-driven (red/green) development. Write a test that reproduces the bug, or specifies how the new feature should work, before writing the code.
- Tests written first are scaffolding, not all of them belong in the commit. Before committing, discard the ones that only pin down internals, like whether a method calls another method, the number of queries, or the exact code path taken, and keep the ones that test externally visible behavior (see the Tests section of `CONTRIBUTING.md`).
- When running tests, send their output to a temp file so that they can be reviewed on demand. Do not pipe them directly through grep or rg.
  Don't delete the file in the same command that reads it.

## General Guidelines

- Do not run destructive git commands (for example: `git reset --hard`, `git checkout --`, `git clean`, etc) unless explicitly requested.
- Do not run `git push` unless explicitly requested.
- Before opening a pull request, or changing an open one's commits, title, or description, by any means (`gh pr create`, `gh pr edit`, a force push, or another skill or command), follow the `pr-draft` skill in `.agents/skills/pr-draft/SKILL.md`.
- Use Ruby scripts instead of Python or Bash when possible. Ruby is the language used by this codebase.
- Prefer `rg` over `grep`. `rg` is faster. `fd` isn't installed; use `rg --files`.
- Do not try to run `rm` with insecure variables or paths: it'll be blocked by the command evaluator.
- Use the debugger instead of guessing at the source of a problem.
- Place temporary files in your scratchpad (Claude Code) or `/tmp`, and delete them when you're done. The host and the devcontainer don't share `/tmp`, or the repo's `tmp/`, which is a tmpfs in the devcontainer.
- Place untracked files that the user needs to review, or that both the host and the devcontainer need, in a folder per task in `.agents/artifacts/`. It is gitignored and preserved across devcontainer rebuilds.
- See `docs/` or look for `README.md` files in each folder if you need more information.
- Propose updates to AGENTS.md, CONTRIBUTING.md, skills, or other documentation if you think it would be helpful for future agents.

## Commands

Run these in the devcontainer (with `bin/dev-exec` from the host):

| Command | Description |
|---------|-------------|
| `bin/rails test <file>` | Run tests for a single file. |
| `bin/rails test -i '/test name/' <file>` | Run a specific test by name. |
| `bin/rails test test/system/<file>` | Run a system test file in every browser. Don't use `bin/rails test:system <file>`: it ignores the file and runs every system test. |
| `bin/rails test:system:firefox TEST=<file>` | Run a system test file in one browser. Don't add a line number: Rails then runs it in every browser. |
| `bin/rubocop <file>` | Lint a Ruby file. |
| `npx eslint <file>` | Lint a JavaScript file. |
| `npx stylelint <file>` | Lint a CSS file. |
| `bundle exec steep check` | Type check the files listed in the `Steepfile`. |
| `bin/rdbg -A danbooru 12345` | Attach debugger to the Rails server (or `jobs` for the job worker) on port 12345. |
| `bin/rbtrace --firehose --exec <CMD>` | Trace execution of a Ruby process (see `bin/rbtrace --help` for more options). |

Run these on the host, from the main checkout's root. From a worktree, `bin/dev` starts or recreates containers with the worktree mounted instead of the main checkout.

| Command | Description |
|---------|-------------|
| `bin/dev ps` | Show the dev containers. |
| `bin/dev logs <service>` | Show logs for a service. |
| `bin/dev exec <service> <CMD>` | Run a command in a service's container. |
| `bin/dev --profile test up -d playwright` | Start the Playwright container that system tests need. |

## Devcontainer

- Work in the devcontainer whenever you can, not on the host. The host may be missing the tools you need, like psql or the app's gems, or have the wrong versions of Ruby or Node. The repo is mounted at `/danbooru` there. If you're on the host (your working directory isn't under `/danbooru`), prefix commands with `bin/dev-exec`, e.g. `bin/dev-exec bin/rails test test/unit/post_test.rb`. Use it instead of `docker exec` or `bin/dev exec devcontainer`.
- Run `gh`, `docker`, and `bin/dev` on the host. `gh` isn't logged in inside the devcontainer.
- If a tool is missing in the devcontainer, install it there with `sudo apt-get install --update <package>` instead of skipping the step or working around it on the host. Plain `sudo` works without a password; `sudo -n` fails.
- `bin/dev-exec` works from worktrees inside the repo. If the worktree's branch doesn't have it yet, run the main checkout's `bin/dev-exec` from inside the worktree.
- Git records each worktree's absolute path, which differs between the host (e.g. `~/src/danbooru/...`) and the devcontainer (`/danbooru/...`). Run git commands for a worktree on the same side it was created on. If you work from the host, create worktrees inside the repo folder so they're visible in the devcontainer and `bin/dev-exec` can find them.
- All checkouts and worktrees share one devcontainer, database, and set of gems. Don't run the full test suite while another test run is going (`bin/dev-exec pgrep -af 'rails test'`), and remember that migrations run in a worktree change the database for every checkout. If gems are missing (`Bundler::GemNotFound`), run `bin/dev-exec bundle install` instead of rebasing the branch to match them. If JS packages are missing, run `bin/dev-exec npm ci` from the main checkout; worktrees use its `node_modules`.
- System tests are skipped, not failed, when the Playwright container isn't running. Check the skip count before saying they passed.
- Put a `timeout` on commands that wait for something, like the server starting. The site is served at `http://localhost:3000`, on both the host and in the devcontainer. It runs the main checkout's code, not a worktree's; check a worktree's pages with a system test.

## Contributing guidelines

@CONTRIBUTING.md
