<!-- BEGIN GENERATED CI DESCRIPTION -->

This section is generated from the workflow files in `.github/workflows/`. Put your own text outside the two marker lines, where it is kept as written: an edit between them stops this section from being updated. Each workflow's file digest below goes out of date with any change to that file, including a change to a step this section does not describe.

## What CI does

- On a schedule, every Monday, at 14:40 UTC (`40 14 * * 1`) →
  - the "docs-links / links" check runs
  - the "docs-links / track" check runs (after "links" finishes; only when its condition holds)
- When someone starts the `docs-links` workflow by hand →
  - the "docs-links / links" check runs
  - the "docs-links / track" check runs (after "links" finishes; only when its condition holds)
- When a pull request is opened, updated with new commits or reopened, and it changes files matching `.github/workflows/docs-links.yml` →
  - the "docs-links / links" check runs
- When a pull request is opened or marked ready for review, and it changes anything other than files matching `docs/**` →
  - the "pr-review / review" check runs (only when its condition holds)
  - the "pr-review / post" check runs (after "review" finishes; only when its condition holds)
- When another workflow calls `publish-tool-images` →
  - the "publish-tool-images / publish" check runs (once per matrix entry)
- When a `branch_protection_rule` event happens →
  - the "scorecard / Scorecard analysis" check runs
- On a schedule, every Monday, at 14:20 UTC (`20 14 * * 1`) →
  - the "scorecard / Scorecard analysis" check runs
- When commits are pushed to `master` →
  - the "scorecard / Scorecard analysis" check runs
  - the "tests / bats" check runs
  - the "tests / meta" check runs
  - the "tests / perl" check runs
  - the "tests / perl-compile" check runs
  - the "tests / python" check runs
  - the "tests / pester" check runs
  - the "tests / pre-commit" check runs
  - the "tests / json-schema" check runs
- When a pull request is opened, updated with new commits or reopened →
  - the "secret-scan / trufflehog" check runs
  - the "tests / bats" check runs
  - the "tests / meta" check runs
  - the "tests / perl" check runs
  - the "tests / perl-compile" check runs
  - the "tests / python" check runs
  - the "tests / pester" check runs
  - the "tests / pre-commit" check runs
  - the "tests / json-schema" check runs
- When someone starts the `tests` workflow by hand →
  - the "tests / bats" check runs
  - the "tests / meta" check runs
  - the "tests / perl" check runs
  - the "tests / perl-compile" check runs
  - the "tests / python" check runs
  - the "tests / pester" check runs
  - the "tests / pre-commit" check runs
  - the "tests / json-schema" check runs
- When commits that change files matching `.github/scripts/tool-image-plan`, `config/docker/perl-tools/**`, `config/docker/code-tools/**`, `config/docker/python-tools/**`, `.github/workflows/publish-tool-images.yml` or `.github/workflows/tool-images.yml` are pushed to `master` →
  - the "tool-images / verify" check runs (only when its condition holds)
  - the "tool-images / publish" check runs (only when its condition holds)
- When a pull request is opened, updated with new commits or reopened, and it changes files matching `.github/scripts/tool-image-plan`, `config/docker/perl-tools/**`, `config/docker/code-tools/**`, `config/docker/python-tools/**`, `.github/workflows/publish-tool-images.yml` or `.github/workflows/tool-images.yml` →
  - the "tool-images / verify" check runs (only when its condition holds)
- When someone starts the `tool-images` workflow by hand →
  - the "tool-images / verify" check runs (only when its condition holds)
  - the "tool-images / publish" check runs (only when its condition holds)
- On a schedule, every Monday, at 14:50 UTC (`50 14 * * 1`) →
  - the "vendored-check / check" check runs (only when its condition holds)
- When someone starts the `vendored-check` workflow by hand →
  - the "vendored-check / check" check runs (only when its condition holds)
- When a pull request is opened, updated with new commits or reopened, and it changes files matching `.github/workflows/vendored-check.yml` →
  - the "vendored-check / selftest" check runs (only when its condition holds)

## Details

### docs-links (`docs-links.yml`)

File digest: `sha256:9146684072a8da69`

Runs on:

- `schedule`
  - every Monday, at 14:40 UTC (`40 14 * * 1`)
- `workflow_dispatch` — started by hand
- `pull_request`
  - Paths: `.github/workflows/docs-links.yml`

#### links (`links`)

- Runs every time this workflow does

#### track (`track`)

- Waits on: `links`
- Runs only when: `always() && github.event_name != 'pull_request' && needs.links.outputs.rc != ''`

### pr-review (`pr-review.yml`)

File digest: `sha256:d2187b80d0069931`

Runs on:

- `pull_request`
  - Paths excluded: `docs/**`
  - Activity: `opened` and `ready_for_review`

#### review (`review`)

- Runs only when: `github.event.pull_request.draft == false && github.event.pull_request.head.repo.full_name == github.repository`

#### post (`post`)

- Waits on: `review`
- Runs only when: `needs.review.outputs.written == 'true'`

### publish-tool-images (`publish-tool-images.yml`)

File digest: `sha256:7aeddd2875d1f2d4`

Runs on:

- `workflow_call`
  - Inputs: `push`

#### publish (`publish`)

- Matrix:
  - include: `tool=perl-tools, context=config/docker/perl-tools, modules=Perl::Tidy@20250912 Perl::Critic@1.156, series=1.1`
  - include: `tool=code-tools, context=config/docker/code-tools, modules=, series=0.7`
  - include: `tool=python-tools, context=config/docker/python-tools, modules=, series=1.1`

### scorecard (`scorecard.yml`)

File digest: `sha256:2773ff62cdfd77b5`

Runs on:

- `branch_protection_rule`
- `schedule`
  - every Monday, at 14:20 UTC (`20 14 * * 1`)
- `push`
  - Branches: `master`

#### Scorecard analysis (`analysis`)

- Runs every time this workflow does

### secret-scan (`secret-scan.yml`)

File digest: `sha256:701d4e869dd64b7f`

Runs on:

- `pull_request`

#### trufflehog (`trufflehog`)

- Runs every time this workflow does

### tests (`tests.yml`)

File digest: `sha256:30abe82e24a78340`

Runs on:

- `push`
  - Branches: `master`
- `pull_request`
- `workflow_dispatch` — started by hand

#### bats (`bats`)

- Runs every time this workflow does

#### meta (`meta`)

- Runs every time this workflow does

#### perl (`perl`)

- Runs every time this workflow does

#### perl-compile (`perl-compile`)

- Runs every time this workflow does

#### python (`python`)

- Runs every time this workflow does

#### pester (`pester`)

- Runs every time this workflow does

#### pre-commit (`pre-commit`)

- Runs every time this workflow does

#### json-schema (`json-schema`)

- Runs every time this workflow does

### tool-images (`tool-images.yml`)

File digest: `sha256:cbae4637bf6700fe`

Runs on:

- `push`
  - Branches: `master`
  - Paths: `.github/scripts/tool-image-plan`, `config/docker/perl-tools/**`, `config/docker/code-tools/**`, `config/docker/python-tools/**`, `.github/workflows/publish-tool-images.yml` and `.github/workflows/tool-images.yml`
- `pull_request`
  - Paths: `.github/scripts/tool-image-plan`, `config/docker/perl-tools/**`, `config/docker/code-tools/**`, `config/docker/python-tools/**`, `.github/workflows/publish-tool-images.yml` and `.github/workflows/tool-images.yml`
- `workflow_dispatch` — started by hand

#### verify (`verify`)

- Runs only when: `github.event_name == 'pull_request' || github.ref != 'refs/heads/master'`
- Calls the reusable workflow `./.github/workflows/publish-tool-images.yml`

#### publish (`publish`)

- Runs only when: `github.event_name != 'pull_request' && github.ref == 'refs/heads/master'`
- Calls the reusable workflow `./.github/workflows/publish-tool-images.yml`

### vendored-check (`vendored-check.yml`)

File digest: `sha256:8b2b7d08e81769eb`

Runs on:

- `schedule`
  - every Monday, at 14:50 UTC (`50 14 * * 1`)
- `workflow_dispatch` — started by hand
- `pull_request`
  - Paths: `.github/workflows/vendored-check.yml`

#### selftest (`selftest`)

- Runs only when: `github.event_name == 'pull_request'`

#### check (`check`)

- Runs only when: `github.event_name != 'pull_request'`

<!-- END GENERATED CI DESCRIPTION sha256:75eb44f717bb7278 -->
