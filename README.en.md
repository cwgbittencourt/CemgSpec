[Português](README.md) | **English**

<p align="center">
  <img src="docs/assets/cemgspec-hero.svg" alt="CEMG Spec — Read-only technical audit and business readiness" width="100%">
</p>

[Install on Windows](#install-and-run-on-windows) · [Screenshots](#screenshots) · [Architecture](#architecture-and-security-boundary) · [Usage](#use-the-application) · [License](#license)

## Overview

**Current version: 1.2.1 · Build 1** — Windows file version `1.2.1.1`. The application displays this identity in the sidebar footer and on the About page.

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

### Option 1 — Windows MSI package

MSI packages are distributed through [Releases](https://github.com/cwgbittencourt/CemgSpec/releases). The Windows x64 package includes the .NET runtime. Open **CemgSpec (MSI)** from the Start menu after installation.

Windows Installer handles upgrades between MSI versions and removal through **Windows Settings → Apps → Installed apps → CemgSpec**. Close CemgSpec before upgrading or removing it. Projects and saved reports remain outside the application directory.

The EXE distribution through 1.2.0 is a separate installation. To migrate, close the legacy edition, install the MSI, and remove the legacy edition using its original release procedure. The MSI uses the `CemgSpec MSI` directory so the legacy uninstaller cannot remove MSI files. If antivirus blocks legacy removal, leave the legacy edition closed and follow up with the vendor.

### Option 2 — Run from source or build the MSI

On Windows x64 with the .NET 10 SDK, Node.js, and [WiX CLI 6.0.2](https://www.nuget.org/packages/wix/6.0.2):

```powershell
dotnet run --project .\CemgSpec\CemgSpec.csproj -- --open-browser
.\installer\Build-Installer.ps1 -Wix <path-to-wix.exe>
```

The build uses the version in `CemgSpec/CemgSpec.csproj` and writes `installer/dist/<version>/CemgSpec-<version>-win-x64.msi` and its SHA-256 checksum. Increase the product version for an MSI upgrade.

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


