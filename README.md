# gcp-delivery-pipeline

[![Pipeline status](https://gitlab.com/brinidev/gcp-delivery-pipeline/badges/main/pipeline.svg?ignore_skipped=true)](https://gitlab.com/brinidev/gcp-delivery-pipeline/-/pipelines)
[![Docker image size](https://img.shields.io/docker/image-size/brinidev/gcp-delivery-pipeline/latest?label=docker%20image)](https://hub.docker.com/r/brinidev/gcp-delivery-pipeline)

A push to `main` goes live on two Google Cloud servers in under two minutes, with no manual steps. Terraform creates the infrastructure, GitLab CI/CD tests and packages the code, Docker Hub stores the image, and Ansible deploys it.

The demo infrastructure is destroyed to avoid billing, so the `deploy` job only runs when the CI/CD variable `DEPLOY_ENABLED` is `true`.

The application is deliberately tiny, just two endpoints. This project is about the delivery path around it.

**Built with:** Terraform · Ansible · GitLab CI/CD · Docker · Docker Hub · Google Compute Engine · FastAPI · Python

## Architecture

```mermaid
flowchart LR
    dev([Developer]) -->|git push| gitlab[GitLab repository]
    gitlab --> test
    subgraph pipeline [GitLab CI/CD pipeline]
        test[test: ruff, pytest and security scans] --> scan[scan: trivy image] --> build[build: docker build and push] --> deploy[deploy: ansible-playbook]
    end
    build -->|push image tagged with commit SHA| hub[(Docker Hub)]
    subgraph gcp [Google Cloud]
        vm1[delivery-web-1]
        vm2[delivery-web-2]
    end
    deploy -->|SSH| gcp
    hub -->|docker pull| gcp
    terraform[Terraform] -.->|creates| gcp
```

| Tool | Responsibility |
|---|---|
| **Terraform** | Creates the infrastructure: two `e2-micro` VMs and a firewall rule on GCP |
| **GitLab CI/CD** | Runs the pipeline on every push: test, build, deploy |
| **Docker Hub** | Stores the image, tagged with the commit that produced it |
| **Ansible** | Installs Docker on the VMs and deploys the container, idempotently |

## The pipeline

| Stage | What it does | Runs on |
|---|---|---|
| `test` | Checks formatting and lint with Ruff, runs the unit tests with pytest | Every push |
| `test` (security) | gitleaks scans the full git history for secrets, Checkov scans the Terraform, ansible-lint checks the playbooks | Every push |
| `scan` | Builds the image and scans it with Trivy. HIGH or CRITICAL findings that have a fix fail the pipeline | Every push |
| `build` | Builds the Docker image and pushes it to Docker Hub as `<commit-sha>` and `latest` | `main` only |
| `deploy` | Runs the Ansible playbook on both VMs over SSH: pulls that exact tag, recreates the container, waits for `/health` | `main` only |

A failing stage stops everything after it, so a broken change is never built or deployed. A full run takes about two minutes.

## See it work

![Pipeline with the test, scan and build stages passing](docs/images/pipeline-security.png)

*Current pipeline on `main`: the `test` stage (lint and unit tests, gitleaks, Checkov, ansible-lint, image build), then the Trivy image scan, then build. Deploy is off while the demo infrastructure is destroyed.*

![Pipeline with the test, build and deploy stages passing](docs/images/pipeline.png)

*An earlier run, taken when the VMs were running: one push to `main`, three green stages including deploy.*

![Both servers serving the new version](docs/images/live-deploy.png)

*Taken when the VMs were running. `served_by` shows which VM answered. `version` is the commit that is running, so every response can be traced back to its code.*

## Design decisions

| Decision | Why |
|---|---|
| Images are tagged with the commit SHA | Every running container maps to exactly one commit, and a rollback is just deploying an older tag. `latest` exists for convenience and is never deployed. |
| Idempotent Ansible roles | Running the playbook twice changes nothing the second time (`changed=0`), so retries are safe. |
| Secrets live in protected GitLab CI/CD variables | The Docker Hub token and the deploy key are never in the repository, and only pipelines on `main` can read them. |
| Dedicated deploy SSH key | The automation key can be revoked without touching anyone's personal access. |
| Minimal, non-root container | The image holds only what the app needs to run (no tests, no dev tools) and runs as an unprivileged user. |
| Health check after every deploy | The deploy waits for `/health`, so a broken release fails the pipeline instead of passing silently. |
| Pinned versions | Python packages, `ansible-core`, the Ansible collection and the Terraform provider (through its lock file) are pinned, so builds are reproducible. |
| Firewall scoped by network tag | The rule only applies to this project's VMs, which matters in a shared GCP project. |
| Security scans on every push | gitleaks, Checkov, ansible-lint and Trivy run before anything is built or deployed, so mistakes are caught at the cheapest point. |
| Accepted findings are written down | Checkov rules that cannot be fixed here are skipped in the code with a reason, so the decision is visible in review. |
| No pip in the final image | The running app does not need pip, and pip's bundled libraries triggered Trivy findings. |
| Patched base image | `apt-get upgrade` at build time brings in Debian security fixes. |

## Repository layout

```
.
├── app/             FastAPI service, tests and Dockerfile
├── ansible/         inventory, playbook and roles (docker, app)
├── terraform/       firewall and VMs on GCP
└── .gitlab-ci.yml   the pipeline
```

## Run it yourself

### Try the image locally

No cloud account needed:

```bash
docker run --rm -p 8080:8000 brinidev/gcp-delivery-pipeline
curl http://localhost:8080/
```

### Deploy to your own GCP project

<details>
<summary>Step by step</summary>

Requirements: Terraform 1.15 or newer, Ansible, the `gcloud` CLI, a GCP project with billing and the Compute Engine API enabled, a GitLab project and a Docker Hub repository.

1. Create a deploy key:
   ```bash
   ssh-keygen -t ed25519 -f ~/.ssh/delivery-deploy -N ""
   ```
2. Create the infrastructure:
   ```bash
   gcloud auth application-default login
   cd terraform
   cp terraform.tfvars.example terraform.tfvars   # set project_id
   terraform init
   terraform apply
   terraform output web_public_ips
   ```
3. Put those IPs into `ansible/inventory.ini`, and set `app_image` in `ansible/roles/app/defaults/main.yml` to your Docker Hub repository.
4. In GitLab, add these CI/CD variables:

   | Variable | Type | Notes |
   |---|---|---|
   | `DOCKERHUB_USERNAME` | Variable | Your Docker Hub username |
   | `DOCKERHUB_TOKEN` | Variable, protected, masked and hidden | Docker Hub access token with read and write |
   | `DEPLOY_SSH_KEY` | File, protected | Contents of the private key, ending with a newline |

5. Push to `main` and watch the pipeline.
6. When you are done, run `terraform destroy`. The VMs cost a few cents per day while they run.

</details>

## Known limitations and next steps

- **Static inventory.** The VM IPs are copied from `terraform output` by hand. A dynamic inventory plugin for GCP would read them directly.
- **SSH is open to the internet** (key-only login) because GitLab's shared runners use changing IPs. A bastion host, an IAP tunnel or a self-hosted runner would remove that.
- **Both servers update at the same time**, so each has a few seconds of downtime. `serial: 1` with a load balancer would give rolling updates.
- **Plain HTTP.** A load balancer with a managed certificate would add TLS.
- **Terraform state is local.** A team would use a remote backend such as a GCS bucket.
- **The demo infrastructure is not running.** The VMs are destroyed to avoid billing, so deploys are switched off until `DEPLOY_ENABLED` is `true`.
- **Some security findings are accepted, not fixed.** Four Checkov rules are skipped with a written reason in `terraform/main.tf`: open SSH and HTTP, public IPs, and customer-managed disk keys.
- **Trivy ignores vulnerabilities that have no fix yet** (`--ignore-unfixed`), so those are not tracked.

## Related work

- [infrastructure-terraform-gcp](https://github.com/sinex-cloud/infrastructure-terraform-gcp): a Terraform pipeline for GCP with policy checks and AI-assisted pull request review, where `apply` only runs after human approval.
- [gcp-foundation-module](https://github.com/sinex-cloud/gcp-foundation-module): reusable Terraform modules for BigQuery, Cloud Storage and IAM, versioned with Git tags.

## Author

Built by **Ahmed Brini**, final-year software engineering student at MedTech (Tunisia), focused on cloud security and infrastructure automation. I am looking for a final-year capstone project internship (PFE).

[GitHub](https://github.com/sinex-cloud) · [LinkedIn](https://www.linkedin.com/in/ahmedbrini/)
