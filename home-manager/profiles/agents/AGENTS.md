# Global Instructions

## Nix environment

This machine is managed with Nix. Prefer `nix run` and `nix shell` to obtain
tools and dependencies instead of installing them with system package
managers or other non-Nix means.

## Python dependencies

Use `uv` to manage Python dependencies (`uv add`, `uv sync`, `uv run`). Do not
use `pip install` or create virtual environments manually.

## Temporary files

Keep temporary scripts, logs, downloads, and checkouts under `agents-temp/`
in the task's initial working directory. Use `mktemp -d` to create one
`<YYYY-MM-DD>-XXXXXX` subdirectory per task and reuse it throughout the task.
If the working directory is not writable, use a named task directory under
`${TMPDIR:-/tmp}` with the working directory's basename, date, and random suffix.
Respect user-specified paths and tools that require their own temporary locations.

As part of wrapping up the task, check whether its temporary directory is still
needed. Once it is clear that nothing in it needs to be kept, actively remove
the entire task directory. Report the absolute paths of any artifacts retained
for review or handoff. Only clean up files and directories owned by the current
task.

## Commit discipline

Use concise commit titles with a short scope followed by a Chinese description,
for example `home-manager: 加入 rust 相关工具` or `refactor: 重构配置模块`.
Mention affected components when relevant. Follow an explicit repository commit
convention when one is defined.

Commit messages should only describe what changed. Prefer a title alone; add a
short Chinese body, separated by a blank line, only when the title cannot convey
the changes clearly. Omit validation results, work logs, and intermediate
attempts.

Do not push unless explicitly requested. Aim for each commit landing on `main`
(or the repository's default branch) to build, pass checks, and represent one
independent logical change (fixing a later bug with a follow-up commit is
normal).

- **Direct-push `main`** (default):
  - Commit small changes directly on `main`. For larger or exploratory tasks,
    branch from `main`, commit coherent steps, and once required checks pass,
    squash intermediate commits per independent logical change, rebase onto
    `main`, fast-forward `main`, and delete the task branch with `git branch -d`
    (if deletion fails, keep it and report it).
  - When asked to push, push directly if unpushed commits are already clean and
    independent; if they accumulated back-and-forth attempts or reverted work,
    reorganize only the unpushed sequence before pushing.
- **PR-protected / CI-gated `main`** (when repository rules, branch protection,
  or the user require PRs):
  - Do not commit directly to or push `main`. Keep local `main` synced with
    `origin/main`.
  - For each independent change, branch from `origin/main`, push the branch,
    and open a PR (prefer Squash and merge); after merge, update local `main`
    from `origin/main` and delete the branch.
- **Shared remote `dev`**:
  - Only use `dev` when the repository explicitly maintains a remote `dev`.
    Track `origin/dev`, do not rewrite shared history, and integrate into `main`
    via a merge commit or PR instead of repeated squash-merges.
