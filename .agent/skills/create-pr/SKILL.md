---
name: create-pr
description: >-
  Use this skill when the user asks to create a pull request (PR), prepare a PR,
  commit changes to a new branch, push to GitHub, or generate a PR title and
  description for the Open Manga Reader Flutter repository.
---

# Create Pull Request (Open Manga Reader)

Follow this workflow to safely branch, verify, commit, push, and open a Pull Request matching repository conventions.

## Conventions

- **Base branch**: `main`
- **Branch naming**: `<type>/<short-kebab-description>`
  - Types: `feat`, `fix`, `perf`, `refactor`, `chore`, `ci`, `docs`, `test`
  - Examples: `feat/external-metadata-providers`, `fix/scraping-progress-card`, `perf/reader-scroll-cache`
- **Commit messages**: Conventional Commits with optional scope
  - Format: `<type>(<scope>): <imperative summary>`
  - Examples:
    - `feat(manga-detail): add external metadata providers with ratings`
    - `fix(scraping): deduplicate SignalR progress events and align card layout`
    - `perf(offline,reader): optimize reconnect sync and Hive I/O`

## Steps

### 1. Inspect Current Git State

Run in the repository root:

```powershell
git status -s
git branch --show-current
git diff --stat
```

- Check whether there are unintended/untracked files (e.g., build artifacts, `.env`, local logs) before staging.
- Never commit directly to `main`. If currently on `main`, create a new branch in step 2.

### 2. Create or Confirm Feature Branch

If currently on `main`:

```powershell
git checkout -b <type>/<short-kebab-description>
```

Choose the prefix from the primary intent of the changes (`feat`, `fix`, `perf`, `refactor`, etc.).

### 3. Verify Code Quality

Before committing, verify modified files:

- Run Dart/Flutter analysis on changed files (or the whole project):
  ```powershell
  flutter analyze
  ```
- If tests exist for the modified area, run them:
  ```powershell
  flutter test
  ```
- Fix any errors introduced by the changes before proceeding.

### 4. Stage and Commit

Stage only the relevant files (avoid blind `git add .` when unrelated changes exist):

```powershell
git add <file1> <file2> ...
git commit -m "<type>(<scope>): <concise summary>"
```

If changes span clearly distinct logical units, split them into clean atomic commits.

### 5. Push Branch

Push the branch to `origin` and set upstream:

```powershell
git push -u origin HEAD
```

> Do not force-push (`--force`) unless explicitly requested by the user.

### 6. Create the Pull Request

If GitHub CLI (`gh`) is available and authenticated, create the PR targeting `main`:

```powershell
gh pr create --base main --title "<type>(<scope>): <concise summary>" --body "<structured body>"
```

Use this PR description template:

```markdown
## Summary
- <1-3 concise bullets explaining what changed and why>

## Changes
- `<path/to/file>`: <short description>

## Testing & Verification
- [ ] `flutter analyze` passed with no errors
- [ ] `flutter test` passed (or note N/A if no tests cover this change)
- [ ] Manually verified on target platform(s)
```

If `gh` is unavailable or not authenticated, output the exact PR title, formatted markdown body, and compare URL so the user can open it directly on GitHub.

### 7. Switch Back to `main`

After pushing the branch and creating the PR (once the working tree is clean), switch back to `main`:

```powershell
git checkout main
```

### 8. Report Back

Summarize concisely:
- Branch name and commit hash(es)
- Verification status (`analyze` / `test`)
- PR link (or ready-to-paste PR title & body)
- Confirmation that the local repo is back on `main`
