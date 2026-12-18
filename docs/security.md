# Security & Hardened Architecture

Modern hardened Kubernetes and lab environments prioritize workload security and least privilege by enforcing strict runtime constraints. `lab-keycloak` is architected to deploy rootless, hardened Keycloak and PostgreSQL workloads out of the box without requiring host root privileges.

---

## Hardened Container Standards (Kubernetes PSS `restricted`)

Under the Kubernetes **Pod Security Admission (PSA)** `restricted` profile and modern hardened container runtimes:

- **Must Run As Non-Root**: The pod specification sets `securityContext.runAsNonRoot: true` with a dedicated non-root UID (`fsGroup: 1031` or dynamic non-root UID). Containers cannot execute as UID 0.
- **Arbitrary Dynamic UIDs**: Workload environments may assign dynamic arbitrary non-root UIDs. Files and directories required at runtime are configured with group 0 permissions (`chgrp -R 0` and `chmod -R g+rwX`) so any non-root UID can execute and access required assets.
- **Drop All Capabilities**: The container specification explicitly drops all Linux capabilities (`capabilities.drop: ["ALL"]`).
- **Disallow Privilege Escalation**: Pods enforce `securityContext.allowPrivilegeEscalation: false` to prevent child processes from acquiring additional privileges.
- **RuntimeDefault Seccomp**: Workloads enforce `seccompProfile: { type: RuntimeDefault }` to restrict syscalls to safe defaults.
- **Credential Protection**: Hardened with `automountServiceAccountToken: false` to avoid leaking Kubernetes API tokens to application containers unless explicitly needed.
- **Unprivileged Ports**: Containers listen on non-privileged ports (> 1024) — port `8080` (HTTP) and `9000` (management/health) for Keycloak, and port `5432` for PostgreSQL.
- **Routing & Storage**: Supports Gateway API `HTTPRoute` (`gateway.networking.k8s.io/v1`), standard `networking.k8s.io/v1` `Ingress`, and standard CSI PersistentVolumeClaims.
- **Trivy Config Scanning**: `deploy/` is scanned by `trivy config` (`CRITICAL,HIGH`). `KSV-0014` (`readOnlyRootFilesystem`) is narrowly scoped in [`.trivyignore.yaml`](../.trivyignore.yaml) for the Keycloak Deployment template because Keycloak requires writable runtime directories (`/opt/keycloak/data`, `/opt/keycloak/conf`, `/tmp`).

### Compliance Matrix

| Security Dimension | Restricted Standard Requirement | Implementation in This Repo |
|---|---|---|
| **Workload Execution** | Non-root UID (`runAsNonRoot: true`) | Unprivileged container images (`dhi.io/keycloak`, `dhi.io/postgres:18.7-debian13` UID/GID `70:70` with `readOnlyRootFilesystem: true`) + `runAsNonRoot: true` |
| **Group Permissions** | GID 0 (`root` group) with `g+rwX` | Configured for arbitrary UIDs and group 0 / `fsGroup: 1031` compatibility |
| **Capabilities** | Must drop `ALL` capabilities | `capabilities.drop: ["ALL"]` in Helm chart (`deploy/helm/`) |
| **Privilege Escalation** | Prohibited (`allowPrivilegeEscalation: false`) | Configured in Helm `securityContext` |
| **Seccomp Profile** | `RuntimeDefault` or `Localhost` | `seccompProfile: { type: RuntimeDefault }` |
| **Service Account Token** | Disabled unless required | `automountServiceAccountToken: false` in pod spec |
| **Port Binding** | Unprivileged (> 1024) | Listens on ports `8080`/`9000` (Keycloak) and `5432` (PostgreSQL) |
| **Ingress / Routing** | Gateway API / Standard Ingress | `gateway.networking.k8s.io/v1` `HTTPRoute` & `networking.k8s.io/v1` `Ingress` |

---

## Proxmox LXC Security Defaults

The OpenTofu configurations in [`deploy/tofu/proxmox/quadlets/`](../deploy/tofu/proxmox/quadlets/) and [`deploy/tofu/proxmox/oci/`](../deploy/tofu/proxmox/oci/) follow least-privilege defaults:

- **Unprivileged Containers**: `unprivileged = true` by default so container UIDs are mapped to unprivileged host UIDs.
- **No Committed Credentials**: Authentication uses the `PROXMOX_VE_API_TOKEN` environment variable (or Flux ESO `varsFrom`) rather than storing secrets in `*.tfvars` files (which are gitignored).
- **Protected Quadlet Manifests**: Ansible renders `/etc/containers/systemd/keycloak.yaml` with `0600` permissions and `no_log: true`.

---

## Local Environment & Podman Setup

To ensure containerized applications and Helm charts tested locally run cleanly when deployed to hardened Kubernetes environments, this repository is designed to be used alongside the Podman configuration in [joeckr/dotfiles](https://github.com/joeckr/dotfiles).

The dotfiles repository provides a centralized [`containers.conf`](https://github.com/joeckr/dotfiles/blob/main/containers/containers.conf) (deployed to `~/.config/containers/containers.conf`) that configures Podman to enforce rootless and hardened container runtime restrictions in testing:

| Security Rule | Podman Configuration | Description |
|---|---|---|
| **Random UID (`MustRunAsRange`)** | `userns = "auto"` | Allocates dynamic subordinate UID/GID ranges from `/etc/subuid` and `/etc/subgid`. Containers run unprivileged without mapping host root. |
| **Drop Capabilities** | `default_capabilities = ["NET_BIND_SERVICE"]` | Drops standard root capabilities (`CHOWN`, `DAC_OVERRIDE`, `FOWNER`, `SETUID`, `SETGID`, `SYS_CHROOT`, etc.) and permits only `NET_BIND_SERVICE`. |
| **Disallow Privileged** | `privileged = false` | Disallows privileged container execution by default. |
| **Seccomp Profile** | `seccomp_profile = "/usr/share/containers/seccomp.json"` | Enforces the runtime default seccomp profile (`RuntimeDefault`). |
| **Namespace Isolation** | `cgroupns`, `ipcns`, `pidns`, `utsns = "private"` | Enforces private container namespaces (host namespaces are forbidden in restricted profiles). |

### macOS Podman Machine Integration

On macOS, the dotfiles installer script (`brew/podman.sh`) automates the machine lifecycle:

1. Deploys `containers/containers.conf` to `~/.config/containers/containers.conf` on the host.
2. Initializing `podman machine init` automatically mounts `~/.config/containers` into `/etc/containers` inside the Fedora CoreOS VM.
3. Automatically symlinks `/etc/containers/containers.conf` to the VM user's config (`~core/.config/containers/containers.conf`) and restarts the Podman API service so all container executions immediately enforce these constraints.
