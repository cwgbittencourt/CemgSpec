[Português](README.md) | **English**

<p align="center">
  <img src="docs/assets/cemg-speckit-preset-banner.png" alt="CEMG Spec Kit Preset" width="100%">
</p>

[Installation](#install-the-preset) · [Examples](#examples) · [Adoption guide](docs/ADOCAO.md) · [Controls](docs/CONTROLES.md) · [Validation](docs/VALIDACAO.md) · [Contact](#author-and-contact) · [License](LICENSE.txt)

## Overview

The **CEMG Spec Kit Preset** standardizes AI-assisted development around traceable requirements, reproducible tests, evidence-based technical review, and human approval. The project recorded installation and resolution checks with Codex, GitHub Copilot, Antigravity, Claude Code, and Kiro CLI.

| Stage | Engineering | Validation and sign-off |
| --- | --- | --- |
| Specification | Link requirements, acceptance criteria, and test scenarios. | Clarify business decisions that affect scope or behavior. |
| Implementation | Split the work into verifiable pull requests and review each diff against the requirements. | Record test results and exercise the product through its actual interface. |
| Delivery | Link evidence and readiness records to the code revision. | The developer signs off for staging, the end user runs UAT, and the product owner signs off for production. |

### Try a worked example

Follow a customer registration story from requirement to acceptance. Install the preset, implement a small CLI, run a reproducible test, record the developer's decision, and inspect the evidence links in CemgSpec.

[Read the requirement-to-acceptance tutorial](docs/tutorial-requisito-ao-aceite.en.md)

## Examples

- [Customer registration story](examples/US1-cadastro.md) and [pull request breakdown](examples/US1-prs.md). See how a specification, plan, tasks, and validation steps fit together.
- [Developer validation](templates/dev-validation-template.md), [user acceptance testing](templates/uat-validation-template.md), and [acceptance record](templates/acceptance-template.md). Use the templates to capture execution and decisions.

## What the preset adds

- **Reproducible validation.** The agent runs automated tests and exercises the actual UI, API, CLI, integration, message, job, or library interface. It records the observed outcome and saves evidence.
- **Explicit clarification.** The agent asks about material decisions involving scope, security, behavior, or acceptance whenever they affect the work.
- **Traceability.** Requirement IDs (`RF`/`RNF` or `FR`/`NFR`), criteria (`USn-ACnn`), and scenarios (`USn-Snn`) connect tasks, planned pull requests, test evidence, and acceptance records.
- **Reviewable pull requests.** The plan breaks the change into testable increments. The agent reviews the actual diff and records blockers, regressions, and results after fixes.
- **Separate human decisions.** The developer validates the candidate for staging. The end user runs UAT and the product owner makes the production decision. PR approvals and release decisions stay with the humans responsible.
- **Verifiable records.** `record_test.py` captures outputs and execution metadata. `check_gate.py` checks the recorded revision, evidence hashes, required checks, and attributed decisions.

The preset includes templates for specifications, plans, tasks, evidence, reviews, pull requests, DEV/UAT procedures and acceptance. It also includes a constitution addendum, ten customized Spec Kit commands, and adoption and validation guides.

## Requirements and compatibility

Use **Spec Kit 1.1.3 or later** and **Python 3.11 or later**. The command snapshots and the published technical checks use Spec Kit **1.1.3**. Recheck the effective templates and commands when upgrading.

On Windows, verify `python --version` and `specify --version` in PowerShell. If Python is available through the launcher, you can use `py` to run the preset's Python tools. If needed, install Python with `winget install Python.Python.3.12` or the official installer. When adjusting the user PATH, include the Python installation and Scripts folders and the folder where the Spec Kit CLI was installed, then reopen the terminal. See the [Portuguese installation notes](README.md#instalacao) for a PowerShell example.

Use the normal Spec Kit commands for your integration. Skill-based integrations may use `$speckit-specify` or `/speckit-specify`; the exact invocation depends on the integration.

## Install the preset

Obtain the preset directory containing `preset.yml` locally. The examples use `C:\Projetos\cemg-speckit-preset`. Replace `agy` with your integration key: `codex`, `copilot`, `agy`, `claude`, or `kiro-cli`.

### 1. New project

```powershell
mkdir C:\Projetos\MinhaNovaApp
cd C:\Projetos\MinhaNovaApp

specify init --here --integration agy

specify preset add --dev "C:\Projetos\cemg-speckit-preset"

specify preset list
specify preset info cemg-speckit-preset
specify preset resolve spec-template
specify preset resolve speckit.tasks
```

Open the project in your agent and run its constitution command to establish the project's principles using the CEMG addendum.

### 2. Existing project without Spec Kit

Start on a dedicated branch and review the generated changes in Git. Preserve any existing agent files you want to keep before using `--force`.

```powershell
cd C:\Projetos\MinhaAppExistente
git checkout -b chore/adotar-cemg-speckit-preset

specify init --here --force --integration agy

specify preset add --dev "C:\Projetos\cemg-speckit-preset"

specify preset list
specify preset resolve speckit.specify
git status
```

### 3. Existing Spec Kit project

```powershell
cd C:\Projetos\MinhaAppComSpecKit
git checkout -b chore/atualizar-cemg-speckit-preset

specify preset add --dev "C:\Projetos\cemg-speckit-preset"

specify preset list
specify preset info cemg-speckit-preset
specify preset resolve spec-template
specify preset resolve speckit.tasks
```

For a preset already installed, use `specify preset update cemg-speckit-preset --dev "C:\Projetos\cemg-speckit-preset"`. The `--dev` install copies the preset into the project. A future edit to the source directory requires an update. Existing specs and an authored constitution remain available as they were. Review and deliberately update the constitution if you want to adopt the new rules. Project-local overrides have higher precedence than presets. [Adoption guide](docs/ADOCAO.md)

## Repository layout

| Path | Contents |
| --- | --- |
| `preset.yml` | Manifest for preset `cemg-speckit-preset` 1.0.0 and its 24 contributions. |
| `commands/` | Ten customized Spec Kit commands, from constitution through implementation and task-to-issue conversion. |
| `templates/` | Markdown and JSON templates for planning, evidence, validation, acceptance, and exceptions. |
| `policies/` | Quality, stage checks, pull requests, and reproducible execution policies. |
| `tools/`, `tests/` | Gate checker, test recorder, integrity verifier, and automated gate tests. |
| `examples/`, `docs/` | Worked examples, a sample CI workflow, and adoption, versioning, provenance, and validation records. |
| `checksums.json` | SHA-256 manifest for package files. |
| `LICENSE.txt`, `NOTICE.md` | Preset terms and upstream attribution. |

## Verify package integrity and run tests

```powershell
python tools/verify_package.py

python -m unittest discover -s tests
```

## Validation, releases, and controls

The [validation report](docs/VALIDACAO.md) records installation and artifact resolution checks and the automated gate tests. A team can use the tutorial to pilot a real end-to-end execution. CI, branch protection, publishing and pull request automation require separate setup. See [controls](docs/CONTROLES.md), [review comparison](docs/TABELA-REVISAO.md), and [versioning](docs/VERSIONAMENTO.md).

Keep one active release of the preset per project. The preset ID remains the same across releases. For a genuine execution constraint, the developer can record `AGUARDAR` (wait), `REJEITAR` (reject), or `ACEITAR_COM_RESSALVAS` (accept with reservations) with attributed evidence. An exception preserves the fact that the affected test was unexecuted. [Reproducible execution](docs/EXECUCAO.md)

## Author and contact

**Carlos Wagner G. Bittencourt** · [Email](mailto:wagner@cemg-tecinfo.com) · [LinkedIn](https://br.linkedin.com/in/carlos-wagner-g-bittencourt-847902114)

## License

The preset is free to use under a custom license that restricts redistribution of the CEMG contributions; see [LICENSE.txt](LICENSE.txt). Third-party portions retain their own licenses, including the GitHub Spec Kit MIT license; see [NOTICE.md](NOTICE.md) and [LICENSE-SPEC-KIT.txt](LICENSE-SPEC-KIT.txt). The license preserves permissions provided by GitHub's terms for public repositories.


