# Deployment Methods

`lab-keycloak` keeps [`deploy/helm/`](../deploy/helm/) as the **single source of truth** for the Keycloak workload and embedded PostgreSQL (`db`) subchart, while organizing target-specific tooling under [`deploy/`](../deploy/) alongside a root [`compose.yml`](../compose.yml) for fast local iteration.

## Overview

| Method | Path | Target Environment |
|---|---|---|
| **Podman / Docker Compose** | [`compose.yml`](../compose.yml) | Local workstation / container runtime |
| **Helm Chart** | [`deploy/helm/`](../deploy/helm/) | Kubernetes clusters (and OCI chart source for Quadlet `.kube`) |
| **OpenTofu + Ansible (Proxmox LXC)** | [`deploy/tofu/proxmox/quadlets/`](../deploy/tofu/proxmox/quadlets/) | Self-contained, OCI-publishable Proxmox LXC module with bundled Ansible (`ansible/`) |
| **OpenTofu (Proxmox Native OCI)** | [`deploy/tofu/proxmox/oci/`](../deploy/tofu/proxmox/oci/) | Experimental Proxmox VE 9.1+ native OCI-to-LXC (no Ansible/Podman; single Keycloak container image) |

---

## 1. Local Container (`compose.yml`)

Use [`compose.yml`](../compose.yml) to spin up Keycloak (`start-dev` on port `8080`) backed by PostgreSQL (`keycloak-db` on port `5432`) with local volume persistence:

```sh
# Start container stack in detached mode
mise run compose

# Follow logs
mise run logs

# Stop and remove containers
mise run down
```

---

## 2. Kubernetes via Helm (`deploy/helm/`)

The Helm chart under [`deploy/helm/`](../deploy/helm/) provides hardened defaults for Kubernetes clusters enforcing the `restricted` Pod Security Standard:

- **Keycloak Deployment**: Runs `dhi.io/keycloak:26.8.3-debian13` with `start`, HTTP on port `8080`, management/health probes (`/health/started`, `/health/ready`, `/health/live`) on port `9000`, and `KC_PROXY_HEADERS=xforwarded`.
- **PostgreSQL Subchart (`db`)**: OCI dependency on `postgres: 0.1.0` from `oci://ghcr.io/joeckr/charts` (`dhi.io/postgres:18.7-debian13`, aliased as `db`, `persistence.size: 10Gi`).
- **Routing**: Supports both Kubernetes Gateway API `HTTPRoute` (`httpRoute.enabled: true`, targeting `gateway/traefik-gateway`) and standard `networking.k8s.io/v1` `Ingress` (`ingress.enabled: false`).
- **Security & Scheduling**: Non-root execution (`runAsNonRoot: true`, `fsGroup: 1031`), `RuntimeDefault` seccomp profile, `ALL` capabilities dropped, `automountServiceAccountToken: false`, and control-plane/master node tolerations for compact lab clusters.

```sh
# Build dependencies, lint, and render templates
mise run helm-l
mise run helm-t

# Install to current kubectl context
mise run helm-i

# Uninstall release
mise run helm-u
```

### Key Configuration (`deploy/helm/values.yaml`)

| Parameter | Description | Default |
|---|---|---|
| `app.image.repository` | Keycloak container image | `dhi.io/keycloak` |
| `app.image.tag` | Keycloak image tag | `"26.8.2-3"` |
| `app.port` / `app.managementPort` | HTTP and management/health ports | `8080` / `9000` |
| `app.hostname` | External Keycloak hostname URL | `"https://keycloak.joeckr.dev"` |
| `app.proxyHeaders` | Reverse proxy header mode (`KC_PROXY_HEADERS`) | `"xforwarded"` |
| `app.admin.username` | Bootstrap admin username | `admin` |
| `httpRoute.enabled` | Create Gateway API `HTTPRoute` | `true` |
| `httpRoute.host` | Hostname matched by `HTTPRoute` | `"keycloak.joeckr.dev"` |
| `ingress.enabled` | Create standard Kubernetes `Ingress` | `false` |
| `secret.create` / `secret.existingSecret` | Manage Keycloak credentials inline or via external Secret | `true` / `""` |
| `db.enabled` | Deploy embedded `oci://ghcr.io/joeckr/charts/postgres` subchart (`keycloak-db`) | `true` |
| `db.workloadType` | Workload controller for PostgreSQL (`StatefulSet` for K8s, `Deployment` for Quadlet) | `StatefulSet` |
| `db.persistence.size` | PostgreSQL PVC storage size | `10Gi` |
| `db.secret.create` / `db.auth.existingSecret` | Manage PostgreSQL credentials inline or via external Secret | `true` / `""` |

For full cluster validation steps, see [Testing & Validation](testing.md).

---

## 3. Proxmox VE LXC via OpenTofu + Ansible + Quadlet `.kube`

> [!WARNING]
> **Proxmox LXC & OCI Deployments May Be Untested:**
> - **Proxmox LXC (`deploy/tofu/proxmox/quadlets/`)** renders `deploy/helm/` into a Podman Quadlet `.kube` unit inside an LXC. If changes are made to the Helm chart or if the chart is not designed specifically for Podman Quadlets, it may not work out of the box and may require some tweaking or corrections.
> - **Proxmox Native OCI (`deploy/tofu/proxmox/oci/`)** relies on native OCI-to-LXC support newly released in Proxmox VE 9.1+. It is experimental, may be untested, and is not guaranteed to work — it is included for experimentation.

Rather than maintaining a duplicate container definition, [`deploy/tofu/proxmox/quadlets/ansible/playbook.yml`](../deploy/tofu/proxmox/quadlets/ansible/playbook.yml) is bundled inside the OpenTofu module so the module can be published as a self-contained OCI artifact to GHCR (`oci://ghcr.io/joeckr/tofu/proxmox/quadlets/lab-keycloak`). It builds local chart dependencies when needed, renders `helm_chart_ref` (either `oci://ghcr.io/joeckr/charts/lab-keycloak` or `../../../helm` locally) on the control node with `httpRoute.enabled=false` and `ingress.enabled=false`, maps `app_secrets` to Keycloak and PostgreSQL secrets, and deploys it as a native **Podman Quadlet `.kube` unit** (`/etc/containers/systemd/keycloak.kube` + `0600` `/etc/containers/systemd/keycloak.yaml`) on the LXC host exposing port `8080:8080`.

[`deploy/tofu/proxmox/quadlets/`](../deploy/tofu/proxmox/quadlets/) provisions the unprivileged Proxmox LXC (defaults: 2 vCPU, 2048 MiB RAM, 1024 MiB swap, 16 GiB disk) and invokes the Ansible playbook automatically via the `ansible/ansible` provider:

```sh
# 1. Copy example variables and customize
cp deploy/tofu/proxmox/quadlets/terraform.tfvars.example deploy/tofu/proxmox/quadlets/terraform.tfvars

# 2. Export Proxmox API credentials
export PROXMOX_VE_API_TOKEN="user@pam!token-id=token-secret"

# 3. Initialize, validate, plan, and apply (provisions LXC + runs Ansible)
mise run tofu-init
mise run tofu-validate
mise run tofu-plan
mise run tofu-apply

# 4. Tear down when done
mise run tofu-destroy
```

You can also run the bundled Ansible playbook standalone against any existing Linux host or LXC:

```sh
cp deploy/tofu/proxmox/quadlets/ansible/inventory.example.yml deploy/tofu/proxmox/quadlets/ansible/inventory.yml
mise run ansible-check
mise run ansible-deploy
```

For experimental single-container deployment directly on **Proxmox VE 9.1+** without Ansible or Podman, see [`deploy/tofu/proxmox/oci/`](../deploy/tofu/proxmox/oci/) (`mise run tofu-test proxmox/oci`, published to `oci://ghcr.io/joeckr/tofu/proxmox/oci/lab-keycloak`).

See [`docs/gitops.md`](gitops.md) for running both Helm and OpenTofu/Ansible under Flux CD with External Secrets Operator.

---

## Adding Alternative Deployment Methods

To add another deployment method (e.g., another OpenTofu target, Kustomize overlays, or Nomad jobs), create a dedicated directory under `deploy/`:

```text
deploy/
├── helm/
├── tofu/
│   └── proxmox/
│       ├── quadlets/
│       │   └── ansible/
│       └── oci/
└── <new-method>/
```

Document its prerequisites and tasks in `mise.toml`, add any generated artifacts to `.gitignore`, and update this guide.
