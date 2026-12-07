[Português](README.md) | **English**

<p align="center">
  <img src="docs/assets/cemgspec-hero.svg" alt="CEMG Spec — Read-only technical audit and business readiness" width="100%">
</p>

[Install on Windows](#install-and-run-on-windows) · [Screenshots](#screenshots) · [Architecture](#architecture-and-security-boundary) · [Usage](#use-the-application) · [License](#license)

## Overview

**Current version: 1.1.0 · Build 1** — Windows file version `1.1.0.1`. The application displays this identity in the sidebar footer and on the About page.

**CemgSpec** is a desktop application for **Windows 10/11 x64**. It reviews Spec Kit artifacts, traces requirements (`FR`, `NFR`, `RF`, `RNF`), and shows delivery readiness from engineering and business perspectives. It opens the audited project in read-only mode and exports reports to a separate directory.

### Recommended setup

Use the [CEMG Spec Kit Preset 1.0.0](https://github.com/cwgbittencourt/cemg-speckit-preset) to standardize requirements, acceptance criteria, tasks, and validation evidence. See the [adoption guide](https://github.com/cwgbittencourt/cemg-speckit-preset/blob/main/docs/ADOCAO.md). Installing the preset updates the templates and commands for future work. Existing specifications and an already authored constitution need deliberate review. The dashboard reflects the records available in the project. Actual results and attributed evidence support the acceptance decision.

### Try an executable example

Open a demo project in CemgSpec and trace a requirement through its plan, tasks, test evidence, and acceptance record. The walkthrough shows how to create those artifacts with the preset and inspect them in both dashboard views.

[Read the requirement-to-acceptance tutorial](https://github.com/cwgbittencourt/cemg-speckit-preset/blob/main/docs/tutorial-requisito-ao-aceite.en.md)

### Technical and business views

| | Engineering, QA, and architecture | Business analysts, product owners, and leadership |
| --- | --- | --- |
| Focus | Spec Kit artifact structure and recorded links to code and tests | Readiness and human sign-off per user story (`US1..USn`) |
| Indicators | Requirement links, completed tasks, expected documents, and findings | Stories ready for acceptance, awaiting user validation, and blocked |
| Inputs | `constitution.md`, `spec.md`, `plan.md`, `tasks.md`, and stage records under `verification/` | Developer validation (`USx-dev.md`), user validation (`USx-user.md` / `USx-uat.md`), and `acceptance/USx.md` |
| Exports | `report.md`, `report.json`, `findings.csv`, `indicators.csv`, and `manifest.json` | Markdown and HTML executive summaries with change since the previous snapshot |

## Screenshots

### Business dashboard

View readiness by story, inspect developer, user and product owner decisions, and export an executive summary. Hover over the status badges to see the expected evidence path.

![Business dashboard](docs/assets/screen-dashboard-ba.png)

### Technical dashboard and findings

Review document checks, formal gate status (`READY` / `BLOCKED`), and findings. Filter by stage, story, severity, or status and open the referenced line.

![Technical dashboard](docs/assets/screen-dashboard-tecnico.png)

### Projects

Choose the project origin and an external report destination. Reopen recently reviewed projects from the project list.

![Projects screen](docs/assets/screen-projetos.png)

### Requirement traceability and document reader

Follow requirement IDs through the specification, plan, tasks, and available evidence. The document reader supports rendered Markdown, numbered source, and split views.

![Requirement traceability](docs/assets/screen-requisitos.png)
![Document reader](docs/assets/screen-documentos.png)

## Architecture and security boundary

```mermaid
flowchart LR
    Origin["Audited project · read-only"]
    Reader["Windows read handles and SHA-256 checks"]
    Technical["Technical findings and requirements"]
    Business["Story readiness and approvals"]
    Output["External report directory"]
    Origin --> Reader
    Reader --> Technical
    Reader --> Business
    Technical --> Output
    Business --> Output
```

- **Win32 read handles.** `WindowsReadHandle` opens source files with `GENERIC_READ`, checks for reparse points and verifies file identity and SHA-256 around reads.
- **Local service.** The application listens on `127.0.0.1:5187` and uses an `HttpOnly`, `SameSite=Strict` session cookie.
- **Separate export location.** `ExternalReportWriter` checks Windows handle identities to reject a report directory at or inside the audited project.

## Install and run on Windows

### Option 1 — Windows installer

1. Download the **1.1.0 · Build 1** installer from Release v1.1.0: [CemgSpec-Setup.exe](https://github.com/cwgbittencourt/CemgSpec/releases/download/v1.1.0/CemgSpec-Setup.exe). The self-contained installer runs without administrator privileges or a separate .NET installation.
2. Choose whether to add shortcuts and start CemgSpec in the background, then click the install button.
3. The installer uses `%LOCALAPPDATA%\Programs\CemgSpec`. Open the application at `http://127.0.0.1:5187` or use the shortcut. The system tray menu lets you open the browser or exit the application.

Uninstall from **Windows Settings → Apps**, the Start menu, or the installer. The uninstall process preserves your projects and saved reports.

### Option 2 — Run from source or build the installer

On Windows x64 with the .NET 10 SDK:

```powershell
dotnet run --project .\CemgSpec\CemgSpec.csproj -- --open-browser
powershell -ExecutionPolicy Bypass -File .\installer\Build-Installer.ps1
```

The installer build writes `installer/dist/CemgSpec-Setup-1.1.0-build1.exe` and attempts to update
the `installer/dist/CemgSpec-Setup.exe` alias. If the alias is in use, use the versioned file.
Installers are distributed through [Releases](https://github.com/cwgbittencourt/CemgSpec/releases/tag/v1.1.0) and are not tracked in Git. A local copy may remain at `installer/CemgSpec-Setup.exe`, ignored by Git.

### Version and build identity

`CemgSpec/CemgSpec.csproj` is the single source: `Version=1.1.0` and `BuildNumber=1`.
The footer and About page use `ProductIdentity`. The installer evaluates the same MSBuild properties
for its title, executable metadata (`1.1.0.1` / `1.1.0+build.1`) and Windows uninstall entry.
For the next delivery, update `Version` and/or `BuildNumber` and the current-release documentation.
Dependency, preset, component-policy and historical-evidence versions are independent.

## Use the application

The screen labels below are shown in Portuguese to match the application.

1. In **Projetos**, click **Carregar projeto**. Select the root containing `.specify/` and `specs/`, then choose an external report directory and confirm.
2. On the dashboard, switch between **Visão Técnica** and **Visão de Negócio (BA)**. Hover over **Validação DEV**, **Validação Usuário**, and **Aceite PO** to see the expected records. Use **Glossário** for supported approval labels and **Exportar Resumo Executivo** to export the summary.
3. Under **Requisitos**, select an ID such as `FR-001` or `RF-001`. Inspect the requirement under **Resumo** and follow its references under **Vínculos**.
4. Under **Documentos**, browse the artifact tree and switch between rendered, numbered source, and split views.
5. Under **Sugestões**, record a human decision and its rationale. Export the audit package with its SHA-256 manifest.

## Documentation and presentation

- [Screen-by-screen guide (Portuguese)](docs/GUIA_DE_USO_TELAS.md)
- [Executive presentation (PDF, Portuguese)](docs/apresentacao-cemg-spec.pdf)
- [Interactive executive presentation (Portuguese)](docs/apresentacao-cemg-spec.html)

## Author and contact

**Carlos Wagner G. Bittencourt** · [Email](mailto:wagner@cemg-tecinfo.com) · [LinkedIn](https://www.linkedin.com/in/carlos-wagner-g-bittencourt-847902114/)

In the application, the **Sobre o CEMG Spec** page shows the version, credits, contact details, and license.

## License

CemgSpec is distributed under the [MIT license](LICENSE). It is provided as is, subject to the terms and notices in the license file.

The MIT license applies to the material covered by [LICENSE](LICENSE). The preset in `.specify/presets/cemg-speckit-preset/` is free to use under a custom license that restricts redistribution of its CEMG contributions; see the [preset license](.specify/presets/cemg-speckit-preset/LICENSE.txt). Third-party libraries retain their own licenses. See the [.NET notices](CemgSpec/wwwroot/licenses/THIRD-PARTY-NOTICES-DOTNET.txt) and [JavaScript notices](CemgSpec/wwwroot/lib/preview/vendor/THIRD-PARTY-NOTICES.txt).


