# CLAUDE.md

Guidance for coding agents working in this repository.

## Repository purpose

A GitHub composite action (`action.yaml`) that cancels workflow runs queued longer than
`max-age-hours`. The logic lives in `scripts/cancel.sh` (bash, must work on GNU/Linux and
BSD/macOS; Windows is not supported and not tested) and is tested with
[bats](https://github.com/bats-core/bats-core) in `tests/`.
`dev/` holds maintainer helpers (`check_bats_assertions.sh`, `check_action_case.sh`, `check_gh_contract.sh`,
`check_export.sh`, `mutation_check.sh`, `mutants.txt`), not part of the action.

## Environment

- Use the `Makefile`; run `make help` to list targets.
- Do not edit `.make/`: it is a shared directory synced by `bot-sync-shared-makefile.yaml`.
- Run `make format` and `make lint` before committing. Fix what they report instead of disabling
  rules.
- Run the shell tests with `bats tests/` (install `bats-core` if missing). Some workflows cannot
  be run locally; say so in the PR instead of claiming they pass.

## Git workflow

- One branch and one PR per logical change, branched from an up-to-date `main`. Never commit or
  push to `main`.
- Name branches `<type>/<short-description>` in kebab-case, with type one of: `feat`, `bugfix`,
  `hotfix`, `docs`, `refactor`, `perf`, `test`, `chore`, `ci`.
- Write commit messages and PR titles as a short imperative sentence starting with a verb such as
  `Add`, `Fix`, `Update`, `Remove` or `Improve`. Do not use conventional-commit prefixes like
  `docs:` or `feat:` (the type prefix is only for branch names). The squash-merge appends the PR
  number, so do not add one.
- PR descriptions cover what changed, what was deliberately left alone, and any behaviour change.
- Do not escape special characters such as the backtick (`` ` ``) in PR titles and descriptions
  (no `\``): the escape characters are not rendered well. Write them as plain Markdown.
- On conflicts with `main`, merge `origin/main` into the branch; do not rebase and force-push.
- Update `README.md` when inputs, behaviour, or workflows change.
- Releases are immutable exact version tags (`v1.9`, ...). Do not create or move floating tags
  (`v1`, `latest`) and do not document them as an option.

## Action rules (`action.yaml`)

- Keep input names, defaults, and descriptions consistent with `README.md`. Renaming or removing
  an input is a breaking change and must be flagged.
- Pass inputs to scripts through `env:`, never by interpolating them in `run:`.
- Every `run:` step sets `shell: bash`.
- Pin third-party actions in workflows to commit SHAs with a `# ratchet:<owner>/<repo>@<tag>`
  comment, never to tags or branches.
- Workflows use least-privilege `permissions` and set `timeout-minutes` on jobs.
- Ship everything by default and ignore only the big directories that the action does not use at
  runtime (`.gitattributes`: `.make/`, `dev/`, `review/` and `tests/`). The archive is also what
  tools such as OpenSSF Scorecard read (the GitHub tarball applies `export-ignore`), so `README.md`,
  `SECURITY.md`, `CODEOWNERS` and `.github/` must stay in it. Do not ignore a small file to save
  space. When the action starts using a file of an ignored directory, move it or stop ignoring the
  directory, add it to `REQUIRED` in `dev/check_export.sh`. Never make the action read the ignored
  directories. Check the archive with `make check-export` (it runs on the committed `HEAD`) or `git
archive --worktree-attributes HEAD | tar t`.

## Shell script rules (`scripts/cancel.sh`)

- Must stay portable between GNU and BSD tools (`date`, `sed`, etc.).
- Keep logic in small functions so each can be unit tested; the main flow must be skippable when
  the script is sourced by tests.
- Quote all variables; validate inputs early with clear `::error` messages.
- Code must pass `shellcheck` and `shfmt` via `make lint` / `make format`.
- A function that can fail is followed by an explicit `return 1` on failure
  (`cmd || { die ...; return 1; }`). Never rely on `set -e`: a caller in an `||` list turns it off.

## Workflow structure (`.github/workflows/`)

Files are prefixed by role:

- `ci.yaml`: entry point for pull requests, pushes to `main`, a nightly schedule and manual runs. It
  holds no steps, only jobs that call the reusable `ci-*.yaml` workflows below.
  - `ci-format.yaml`: Markdown, shell, YAML and bats-assertion lint/format checks.
  - `ci-shell.yaml`: bats tests on the OS matrix.
  - `ci-shell-bash32.yaml`: bats tests with the system bash 3.2 on macOS.
  - `ci-mutation-check.yaml`: breaks `scripts/cancel.sh` on purpose (`dev/mutants.txt`) and fails if
    the tests do not notice.
  - `ci-export.yaml`: checks the archive (`make check-export`, `dev/check_export.sh`).
  - `ci-gh-contract.yaml`: checks with the real `gh` how a failed POST reports its HTTP code
    (`make check-gh-contract`, `dev/check_gh_contract.sh`); the only action check with `actions: write`.
  - `ci-action.yaml`: runs the action from this checkout (`uses: ./`), i.e. the version not
    released yet.
- `ci-verify-workflows.yaml`: lints the workflow files themselves. It has its own triggers and is not
  called from `ci.yaml`, so it can be a required check.
- `nightly.yaml`: scheduled entry point that calls `ci-action.yaml` with `use-released: true`, which
  tests the latest released action. It is not part of `ci.yaml`.
- `lib-get-test-matrix.yaml`: reusable workflow that loads the shared OS matrix once; callers pass it
  down through the `test-matrix` input.
- `bot-*.yaml`: scheduled automation that opens PRs or acts on runs (format files, pin actions, sync
  `.make/`, cancel stale runs).
- `release-sign-assets.yaml`: on a published release (or manually for a tag), attaches a signed
  source archive (Sigstore bundle) to the release so the Scorecard Signed-Releases check has assets.
- `security-*.yaml`: dependency review and OSSF Scorecard.

Conventions:

- Set `permissions` on every job (including jobs that call a reusable workflow). Every workflow
  has `permissions: {}` at the workflow level (it grants nothing), never a grant.
- Each `ci-*` check is a `workflow_call` workflow that also has `workflow_dispatch`, so it can be run
  alone. Add a new check as a new `ci-<name>.yaml` plus a job in `ci.yaml`.
- Put `make` targets in the steps rather than duplicating commands, so local runs and CI match.
- Start each file with a comment saying what it does, and update it when the behaviour changes.

## Tests

- One bats file per behaviour group, named after what it checks (`validate.bats`, `select_stale.bats`,
  `cancel_run.bats`, ...). Use the fake `gh` of `tests/helpers/fake_gh`; time is injected, never mocked.
- One behaviour per test; mock `gh` and `date` rather than calling the network.
- Cover success, failure, and edge cases (boundary ages, empty results, API errors).
- Every bug fix needs a regression test that fails without the fix.
- If a check fails for a real reason, report it rather than weakening the test.

## Testing strategy

The strategy is the same for all the action repositories of `durandtibo`. The full reasoning and
the properties (T1 to T16) are in `review/testing.md`. This repository follows it: the action
cases are the rows of `tests/action_cases.json`, read by `ci-action.yaml`, and checked by
`dev/check_action_case.sh`.

Three levels:

1. **Code**: each script or function, tested alone with mocks (bats, pytest). It covers the logic and
   every edge case. No network, no GitHub.
2. **Local action**: the action from this checkout (`uses: ./`) in a real workflow.
3. **Released action**: the latest stable release (`uses: durandtibo/<repo>@<sha>`), run nightly
   with the same cases as level 2. Never run it on pull requests.

Rules:

- Test a behaviour at the cheapest level that can show it. The action tests (levels 2 and 3) check
  the contract and the wiring: inputs reach the script, outputs are set, the action fails on an
  invalid input. Do not re-test a script's logic there; add it to level 1.
- Split the action tests in two. **General behaviour** (the default usage and the main documented
  usage) runs on the full matrix: `os_matrix`, and `python_versions` when the action depends on
  Python. **Edge cases** (one input, one invalid value, an unusual file) run on one runner, or on
  `os_latest` when the case depends on the OS. There is no reduced matrix on pull requests: the
  same matrix runs on pull requests, pushes and the schedule.
- Never write an OS or a Python version in a workflow: read the lists from
  `durandtibo/workflow-config-action` through `lib-get-test-matrix.yaml`.
- Layout: one reusable `ci-action.yaml` with a boolean input `use-released`. `ci.yaml` calls
  it with `false`, `nightly.yaml` with `true`. Each job has two action steps, `uses: ./` with
  `if: ${{ !inputs.use-released }}` and the pinned release with `if: ${{ inputs.use-released }}`,
  and one verify step reading `steps.local.outputs.x || steps.released.outputs.x`.
- Put the cases in a JSON file (a new case is a row, not a job). A row has `"released": false` until
  the last release has the feature; the released run skips those rows.
- The action tests use the real `gh` and the real API, never a fake, with no side effect on a
  repository. The effect of an input (a filter, a real cancel) is a level 1 test with the fake `gh`.
- Every input has a case with an invalid value that asserts the action failed in the validation: it
  can only fail if the input reached the script, so it proves the wiring. Assert the value or the
  format of outputs, never just print them.
- Failure paths use `continue-on-error: true`, an `id`, and a step that asserts `steps.<id>.outcome`.
  Assert an id or an exact output, not a message. A negative test needs a positive run on the same
  runner before it, so it cannot pass for the wrong reason.
- Tests have no side effects outside the runner: `dry-run`, mocks, throwaway files. If something
  cannot be tested in CI, write down which check covers it.
- Check what is shipped: the archive (`make check-export`) must contain every file the action needs
  and stay small, because `uses: ./` runs the whole checkout and hides a missing file.
- Set `timeout-minutes` and `fail-fast: false` on matrix jobs. Put assertions shared by the local
  and released runs in one script, not in two workflows.
- Keep the README inputs and outputs in step with `action.yaml` (`tests/action_readme_sync.bats`).

## Reporting

- State which checks ran (`make lint`, `make format`, `bats tests/`) and which did not.
- Note that CI was not awaited.
- Report failures that already exist on `main` rather than hiding them.
