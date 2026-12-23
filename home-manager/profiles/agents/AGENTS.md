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

Use `dev` for day-to-day work and local integration; treat it as a local
scratch and staging branch unless the repository shares a remote `dev`. If
there is no local `dev`, track the existing remote `dev` when available;
otherwise create `dev` from `main` or the repository's default branch. In a new
repository, start on `dev` without creating `main` first.

Commit small changes directly on `dev`. For larger tasks, branch from `dev`
and commit coherent steps as you work. Once required checks pass, squash
intermediate commits per independent logical change, rebase onto `dev`,
fast-forward `dev`, leave the checkout on `dev`, and delete the task branch
with `git branch -d` (if deletion fails, keep it and report it).

Local integration into `dev` needs no separate confirmation. Push only when
requested, and do not push `dev` unless asked.

Update `main` only when explicitly requested. Aim for each commit on `main` to
build, pass checks, and represent one independent logical change (fixing a
later bug with a follow-up commit is normal), then leave the checkout on `dev`:

- **Direct-push `main`**:
  - If `dev` already consists of clean, independent runnable commits—or tracks
    a shared remote `dev` that must not be rewritten—fast-forward `main` to
    `dev` rather than collapsing unrelated changes into one mega-commit.
  - If `dev` accumulated back-and-forth attempts or reverted work (or `main`
    does not exist yet), squash/reorganize only the noisy sequence into one or
    a few self-contained commits on `main` (starting `main` as an orphan root
    commit if it does not exist yet), then reset local `dev` onto the updated
    `main` so the branches never diverge.
- **PR-protected `main`**:
  - Do not push directly to `main`. For each independent change, push a
    short-lived branch from `main` and open a PR using Squash and merge; after
    merge, delete the branch and reset local `dev` onto `origin/main`.
  - If a repository maintains a long-lived remote `dev` that must not be
    force-pushed and opens PRs from `dev` to `main`, merge with a merge commit
    instead of repeated squash-merges.
