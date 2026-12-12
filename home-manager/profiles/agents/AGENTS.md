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

Use `dev` for day-to-day work and local integration. If there is no local
`dev`, track the existing remote `dev` when available. Otherwise create
`dev` from `main` or the repository's default branch. In a new repository,
start on `dev`.

Commit small changes directly on `dev`. For larger tasks, branch from `dev`
and commit coherent steps as you work. Once the required checks pass, squash
intermediate commits for each logical change, rebase the task branch onto
`dev`, and fast-forward `dev`. Keep independent changes in separate commits.
Leave the checkout on `dev` and delete the integrated task branch with
`git branch -d`. If deletion fails, keep the branch and report it.

Local integration into `dev` is part of completing the task and needs no
separate confirmation. Follow any required PR review process. Update `main`
only when the user explicitly requests it. Push only when requested.
