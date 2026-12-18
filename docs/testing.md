# Testing & Validation Process

`lab-keycloak` defines a 3-tier testing process to validate container security, manifest generation, and runtime compatibility from local development through to production cluster deployment, alongside validation tasks for OpenTofu deployments.

```text
┌─────────────────────────┐     ┌─────────────────────────┐     ┌─────────────────────────┐
│ Tier 1: Local Container │ ──> │ Tier 2: Podman Play     │ ──> │ Tier 3: K8s Cluster     │
│ Fast local prototyping  │     │ Validate K8s manifests  │     │ Live Helm verification  │
│ (compose.yml)           │     │ (podman play kube)      │     │ (helm install)          │
└─────────────────────────┘     └─────────────────────────┘     └─────────────────────────┘
```

---

## Tier 1: Local Container Validation (`compose.yml`)

The [`compose.yml`](../compose.yml) configuration runs the Keycloak and PostgreSQL services locally using Podman Compose:

```sh
# Start container stack in detached mode
mise run compose
# or: podman compose up -d

# View container logs
mise run logs
# or: podman compose logs -f

# Verify connectivity
curl http://localhost:8080

# Stop container stack
mise run down
# or: podman compose down
```

**What this verifies:**
- Unprivileged user execution without host root privileges.
- Keycloak container running in development mode (`start-dev`) connected to PostgreSQL (`keycloak-db`).
- Unprivileged port binding on port `8080` (Keycloak) and `5432` (PostgreSQL).
- Health check verification and local volume mount handling.

---

## Tier 2: Local Kubernetes Manifest Testing (`mise run play`)

Before deploying to an actual Kubernetes cluster, test the rendered Kubernetes manifests locally using Podman's built-in `play kube` feature:

```sh
# Render templates and play Kubernetes manifests locally
mise run play

# Teardown the played pods and resources
mise run play-d
```

**How `mise run play` works:**
1. Triggers the dependent task `mise run helm-t`, which executes:
   ```sh
   helm dependency build deploy/helm/
   helm template test deploy/helm/ > rendered.yaml
   ```
2. Executes `podman play kube rendered.yaml --publish-all`, which:
   - Reads the multi-document Kubernetes YAML (`Deployment`, `Service`, `Secret`, `PersistentVolumeClaim` for both `keycloak` and `keycloak-db`).
   - Creates local Podman pods matching the Kubernetes workload specifications.
   - Applies the pods' `securityContext` (`runAsNonRoot: true`, capabilities drop, seccomp profile).
   - Exposes container ports `8080` and `5432`.

**Inspecting the local play deployment:**
```sh
# View running pods created by play kube
podman pod ps

# View container status within the pods
podman ps --filter "pod=keycloak"
# or for postgres:
# podman ps --filter "pod=keycloak-db"

# Verify service response
curl http://localhost:8080

# Check container logs within the Keycloak pod
podman logs -f keycloak-pod-keycloak
# or for postgres:
# podman logs -f keycloak-db-pod-keycloak-db
```

**Teardown:**
```sh
mise run play-d
# or: podman play kube rendered.yaml --down
```

---

## Tier 3: Cluster Deployment & Testing on Kubernetes (`mise run helm-i`)

The final phase validates the workload on a live Kubernetes cluster, testing real-world Pod Security Admission (PSA) enforcement, network routing, and container startup under production constraints.

### 1. Cluster Prerequisites & Configuration

Ensure your `kubectl` context points to your Kubernetes cluster:
```sh
kubectl config current-context
```

Verify that the target namespace enforces the `restricted` Pod Security Standard:
```sh
kubectl get ns default --show-labels
# Should include:
# pod-security.kubernetes.io/enforce=restricted
# pod-security.kubernetes.io/enforce-version=latest
```

### 2. Linting & Template Validation

Run the linter and inspect the generated manifests before cluster deployment:
```sh
mise run helm-l
mise run helm-t
```

### 3. Deploying to the Cluster

Install the Helm chart release:
```sh
mise run helm-i
# or: helm install test deploy/helm/
```

### 4. Verifying PSS Compliance & Health

Check the pod status and verify that Kubernetes Pod Security Admission (PSA) allowed the pods to run:

```sh
# Check pod deployment status
kubectl get pods -l app=keycloak
# Or check postgres subchart pod status
kubectl get pods -l app=postgres

# Inspect pod details and events for security policy rejections
kubectl describe pod -l app=keycloak
```

> [!TIP]
> If your namespace enforces the `restricted` Pod Security Standard and there are non-compliant settings (such as missing `runAsNonRoot` or un-dropped capabilities), `kubectl describe pod` will show warning events from the `pod-security` admission controller.

Check the application logs:
```sh
kubectl logs -l app=keycloak -f
```

Verify service access via port-forwarding:
```sh
# Forward port 8080 from the cluster pod
kubectl port-forward svc/keycloak 8080:8080

# In a separate shell, test HTTP response
curl http://localhost:8080
```

### 5. Uninstalling from the Cluster

When testing is complete, clean up the release:
```sh
mise run helm-u
# or: helm uninstall test
```

---

## OpenTofu & Ansible Validation (`deploy/tofu/proxmox/quadlets/` & `proxmox/oci/`)

Before applying infrastructure changes to Proxmox VE, validate formatting, syntax, linting, and execution plans:

```sh
mise run tofu-fmt
mise run tofu-init
mise run tofu-validate
mise run tofu-plan
mise run hk
```
