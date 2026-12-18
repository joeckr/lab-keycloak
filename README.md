# lab-keycloak

Multi-target lab deployment repository for deploying, configuring, experimenting with, and testing [Keycloak](https://www.keycloak.org/) (backed by hardened Docker Hardened Images (DHI) PostgreSQL via `oci://ghcr.io/joeckr/charts/postgres`) across local container runtimes, hardened Kubernetes clusters enforcing the `restricted` Pod Security Standard (PSS), and Proxmox VE LXC.

> **Note**: This repository intentionally **does NOT include a Dockerfile**. If a custom image build is required, use an OCI image repository (such as `oci-postgres`). Lab repositories focus on configuring, deploying, and testing upstream or pre-built container services.

---

## Features

- **Multi-Target Deployments (`deploy/`)**:
  - **Helm Chart (`deploy/helm/`)**: Single source of truth for the Keycloak workload (`dhi.io/keycloak:26.8.3-debian13` + `postgres: 0.1.0` OCI subchart aliased as `db`, `dhi.io/postgres:18.7-debian13`) — deploys directly to Kubernetes with Restricted PSS defaults, Gateway API `HTTPRoute` (`gateway.networking.k8s.io/v1`), optional `networking.k8s.io/v1` `Ingress`, and control-plane/master node tolerations, and also renders into a Podman Quadlet `.kube` manifest for LXC hosts.
  - **OpenTofu (`deploy/tofu/{env}/{target}/`)**: Self-contained, OCI-publishable modules for Proxmox VE:
    - `deploy/tofu/proxmox/quadlets/` — Unprivileged Proxmox VE LXC (`bpg/proxmox` + bundled Ansible rendering `helm_chart_ref` into a Podman Quadlet `.kube` unit).
    - `deploy/tofu/proxmox/oci/` — Experimental Proxmox VE 9.1+ native OCI-to-LXC (`proxmox_oci_image`, no Ansible/Podman; single Keycloak container image).
    - *Note: Proxmox LXC and OCI deployments may be untested. LXC renders `deploy/helm/` into Podman Quadlets and may require tweaking if chart changes are not Quadlet-compatible; Proxmox VE 9.1+ native OCI-to-LXC is experimental and not guaranteed to work.*
- **Local Compose (`compose.yml`)**:
  - Spin up and test Keycloak (`start-dev` on port `8080`) with a PostgreSQL backend (`keycloak-db` on port `5432`) and local volume persistence in seconds without requiring a cluster or hypervisor.
- **Structured Documentation (`docs/`)**:
  - Dedicated documentation directory for deployment guides, GitOps workflows, security standards, and 3-tier testing processes outside of the root README.
- **Environment & Tooling (`mise` & `hk`)**:
  - `mise.toml`: Tool version management (`helm`, `opentofu`, `tflint`, `terraform-docs`, `ansible-lint`, `betterleaks`, `addlicense`, `trivy`, `actionlint`, `shellcheck`, `zizmor`, `hk`, `pkl`, `tombi`, `yamllint`) and task aliases.
  - `hk.pkl`: Git hooks and checks enforcing Conventional Commits, branch protection, secret scanning (`betterleaks`), Helm linting, OpenTofu formatting/linting/docs (`tofu fmt`, `tflint`, `terraform-docs`), Ansible linting (`ansible-lint`), IaC misconfiguration scanning (`trivy config`), workflow linting (`actionlint`), security audits (`zizmor`), YAML/TOML linting, shell checking (`shellcheck`), and license checks.
- **GitHub Actions CI (`.github/workflows/`)**:
  - Reusable workflows powered by [`joeckr/ci-templates`](https://github.com/joeckr/ci-templates) (`v1.26.0`):
    - `lint.yml`: Lints GitHub Actions workflows (`actionlint`), Ansible playbooks (`ansible-lint`), Conventional Commits (`commitlint`), OpenTofu (`tofu fmt`, `tofu validate`, `tflint`, `terraform-docs`), and shell scripts (`shellcheck`).
    - `security.yml`: Scans commits and PRs for secret leaks (`betterleaks`), IaC misconfigurations (`trivy-config` across `deploy/`), and workflow security audits (`zizmor`).
    - `release.yml`: Automated Semantic Versioning, git tagging, release notes, `deploy/helm/Chart.yaml` version syncing, and publishing the Helm chart and OpenTofu `proxmox/quadlets` & `proxmox/oci` modules to GHCR as OCI artifacts.
    - `test_release.yml`: PR dry-run preview for Semantic Versioning, Helm chart packaging, and OpenTofu OCI module packaging.

---

## Documentation

Extended guides live under [`docs/`](docs/README.md):

- [Deployment Methods](docs/deployment.md) — Local Compose, Kubernetes (Helm + PostgreSQL `db` subchart + `HTTPRoute`/`Ingress` + key `values.yaml` reference), and Proxmox LXC (OpenTofu + Ansible rendering Helm → Quadlet `.kube`).
- [GitOps (Flux CD & External Secrets)](docs/gitops.md) — Reconciling Helm and Proxmox LXC (`tofu-controller` + Ansible runner) with Flux CD and ESO secret injection.
- [Security & Hardened Architecture](docs/security.md) — Kubernetes PSS `restricted` compliance matrix, Proxmox LXC defaults, and hardened Podman setup.
- [Testing & Validation](docs/testing.md) — 3-tier container/Kubernetes validation workflow (`keycloak` & `keycloak-db`) and OpenTofu validation.

---

## Directory Structure

```text
.
├── .github/
│   ├── dependabot.yml
│   └── workflows/
│       ├── lint.yml                 # Lints workflows, Ansible, OpenTofu, commits, and shell scripts
│       ├── security.yml             # Scans for secrets, IaC misconfigs, and audits workflow security
│       ├── release.yml              # Semantic release, Helm chart & OpenTofu OCI publishing to GHCR
│       └── test_release.yml         # PR dry-run test for releases, chart, and OpenTofu packaging
├── deploy/
│   ├── helm/
│   │   ├── Chart.yaml               # Helm chart definition with postgres (db) dependency
│   │   ├── Chart.lock               # Dependency lock file
│   │   ├── values.yaml              # Default configuration values (Keycloak and PostgreSQL)
│   │   ├── .helmignore              # Ignore rules for chart packaging
│   │   └── templates/               # Deployment, Service, Secret, HTTPRoute, Ingress
│   └── tofu/
│       └── proxmox/
│           ├── quadlets/                 # Self-contained OCI-publishable Proxmox LXC module + bundled Ansible
│           │   └── ansible/         # Renders Helm chart to a Podman Quadlet .kube unit
│           └── oci/                 # Experimental Proxmox VE 9.1+ native OCI-to-LXC module
├── docs/
│   ├── README.md                    # Documentation index
│   ├── deployment.md                # Multi-target deployment guides & values reference
│   ├── gitops.md                    # Flux CD, tofu-controller, and External Secrets guide
│   ├── security.md                  # Hardened container, Podman, and LXC security
│   └── testing.md                   # Validation and testing tiers
├── scripts/
│   └── template.sh                  # Helper script placeholder
├── compose.yml                      # Local Keycloak + PostgreSQL lab stack definition
├── hk.pkl                           # hk git hooks and checks configuration
├── mise.toml                        # Mise tools and tasks
└── README.md
```

---

## Quick Start & Tasks

### Setup

```bash
# Install tools and git hooks
mise run install
```

### Available Tasks

Run tasks with `mise run <task>`:

| Task | Description | Command |
|---|---|---|
| `install` | Install tools, set up git hooks, and apply GitHub repo settings | `hk install --mise` (depends on `repo-settings`) |
| `repo-settings` | Enable delete-branch-on-merge, security alerts, and branch ruleset via `gh` | `gh repo edit ...` |
| `hk` (or `check`) | Run all linters and hook checks | `hk check --all` |
| `compose` | Start local container stack with Podman Compose | `podman compose up -d` |
| `down` | Stop local Podman Compose stack | `podman compose down` |
| `logs` | View Podman Compose logs | `podman compose logs -f` |
| `play` | Test Helm chart manifests locally with Podman Play Kube | `podman play kube rendered.yaml --publish-all` |
| `play-d` | Stop and remove Podman Play Kube pods | `podman play kube rendered.yaml --down` |
| `helm-d` | Build Helm chart dependencies | `helm dependency build deploy/helm/` |
| `helm-l` | Lint Helm chart | `helm lint deploy/helm/` |
| `helm-t` | Render Helm chart templates to `rendered.yaml` | `helm template test deploy/helm/ > rendered.yaml` |
| `helm-i` | Install Helm chart to current Kubernetes cluster | `helm install test deploy/helm/` |
| `helm-u` | Uninstall Helm chart release from cluster | `helm uninstall test` |
| `tofu-init [target]` | Initialize OpenTofu for a target (default: `proxmox/quadlets`) | `tofu -chdir=deploy/tofu/<target> init` |
| `tofu-fmt` | Format all OpenTofu files under `deploy/tofu/` | `tofu fmt -recursive deploy/tofu` |
| `tofu-validate [target]` | Validate OpenTofu config (target or all targets) | `tofu -chdir=deploy/tofu/<target> validate` |
| `tofu-plan [target]` | Plan OpenTofu changes (default: `proxmox/quadlets`) | `tofu -chdir=deploy/tofu/<target> plan` |
| `tofu-apply [target]` | Apply OpenTofu config (default: `proxmox/quadlets`) | `tofu -chdir=deploy/tofu/<target> apply` |
| `tofu-destroy [target]` | Destroy OpenTofu resources (default: `proxmox/quadlets`) | `tofu -chdir=deploy/tofu/<target> destroy` |
| `tofu-test [target]` | One-command test deploy using `terraform.tfvars` & `~/.ssh/proxmox_lab` | `tofu init && tofu apply` (default: `proxmox/quadlets`) |
| `tofu-test-d [target]` | Destroy test deployment for a target | `tofu destroy` (default: `proxmox/quadlets`) |
| `tofu-docs [target]` | Regenerate OpenTofu README docs (target or all targets) | `terraform-docs markdown table ...` |
| `ansible-check [target]` | Dry-run bundled Ansible playbook (default: `proxmox/quadlets`) | `ansible-playbook --check --diff ...` |
| `ansible-deploy [target]` | Deploy Quadlet units with bundled Ansible (default: `proxmox/quadlets`) | `ansible-playbook ...` |
| `trivy-config` | Scan `deploy/` for IaC misconfigurations | `trivy config --severity CRITICAL,HIGH --exit-code 1 --skip-dirs deploy/helm/charts deploy` |
| `trivy-fs` | Scan repository filesystem for security vulnerabilities | `trivy fs .` |

---

## Conventional Commits & Releases

Commits must follow the [Conventional Commits](https://www.conventionalcommits.org/) specification:
- `feat: add new feature` -> Triggers a **minor** release (e.g., `v0.3.0` -> `v0.4.0`).
- `fix: resolve issue` -> Triggers a **patch** release (e.g., `v0.3.0` -> `v0.3.1`).
- `feat!: breaking change` -> Triggers a **major** release.
- `chore:`, `docs:`, `ci:`, `test:`, `refactor:` -> Maintenance changes (no release bump).

Upon merging to `main`, the `release.yml` workflow automatically computes the next version, updates `version` and `appVersion` in `deploy/helm/Chart.yaml`, creates a Git tag, publishes a GitHub Release, and publishes the Helm chart (`oci://ghcr.io/joeckr/charts/lab-keycloak`) and OpenTofu Proxmox modules (`oci://ghcr.io/joeckr/tofu/proxmox/quadlets/lab-keycloak` and `oci://ghcr.io/joeckr/tofu/proxmox/oci/lab-keycloak`) to GHCR.

## Support

If you find this project useful, consider supporting my work on [Ko-fi](https://ko-fi.com/joeckr):

[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/joeckr)

## License

Please refer to the `LICENSE` file for details.
