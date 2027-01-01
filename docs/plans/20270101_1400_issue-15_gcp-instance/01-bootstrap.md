# GCP instance terraform module 01 — bootstrap

> **For agentic workers:** REQUIRED SUB-SKILL: Use supervised-plan-execution to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.
>
> All commits use the `core-commands` commit sequence (mktemp + Read + Write + `jj describe --stdin < <path>`) with message content from `caveman-commit`. This repo is jj-only: never run git commands.

**Issue:** docs/issues/15.md

**Goal:** Scaffold the `terraform/` directory of the dwmc GCP module (toolchain pin, variables, provider) so the next sub-plan can add resources that parse cleanly.

**Architecture:** A single module root in `terraform/` — no subdirectories. Variables are plain inputs filled from a gitignored `terraform.tfvars` (example committed in sub-plan 03). Provider pinned to terraform `1.17.3` and the `google` provider `~> 6.0`.

**Tech Stack:** Terraform 1.17.3, hashicorp/google provider.

---

### Task 1: Scaffold directory, version pin, and gitignore

**Files:**
- Create: `terraform/.terraform-version`
- Create: `terraform/.gitignore`

- [ ] **Step 1: Create `.terraform-version`**

Content of `terraform/.terraform-version` (single line, trailing newline):

```
1.17.3
```

- [ ] **Step 2: Create `terraform/.gitignore`**

```gitignore
# Terraform
.terraform/
.terraform.lock.hcl
*.tfvars
!terraform.tfvars.example
*.tfstate
*.tfstate.*
*.plan
```

- [ ] **Step 3: Verify**

Run: `cat terraform/.terraform-version && cat terraform/.gitignore`
Expected: exactly `1.17.3`, then the gitignore contents above.

### Task 2: Variables and provider, init and validate

**Files:**
- Create: `terraform/variables.tf`
- Create: `terraform/main.tf`

- [ ] **Step 1: Write `terraform/variables.tf`**

```terraform
variable "project" {
  description = "GCP project id where the dwmc VM is created"
  type        = string
}

variable "region" {
  description = "GCP region for the dwmc VM"
  type        = string
}

variable "zone" {
  description = "GCP zone for the dwmc VM"
  type        = string
}

variable "name" {
  description = "Base name for the instance and its data disk"
  type        = string
  default     = "dwmc"
}

variable "machine_type" {
  description = "GCE machine type for the dwmc instance"
  type        = string
  default     = "n2-standard-4"
}

variable "image_tag" {
  description = "Tag from ghcr.io/malikbenkirane/dwmc containing the dwmc core image"
  type        = string
  default     = "core-latest"
}

variable "home_disk_size_gb" {
  description = "Size in GB of the persistent data disk mounted at /home"
  type        = number
  default     = 50
}
```

- [ ] **Step 2: Write `terraform/main.tf` (provider block only for now)**

```terraform
terraform {
  required_version = "~> 1.17"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

provider "google" {
  project = var.project
  region  = var.region
}
```

- [ ] **Step 3: Verify — init and validate**

Run: `terraform -chdir=terraform init && terraform -chdir=terraform validate`
Expected: init downloads the provider; validate prints `Success! The configuration is valid.`

### Task 3: Commit

- [ ] **Step 1: Commit sub-plan 01**

Use `caveman-commit` message style, then the `core-commands` sequence:

1. `mktemp`
2. Read the temp file (required even though empty)
3. Write to the temp file:

```
feat(terraform): scaffold gcp module with 1.17.3 pin

Module root for issue 15; provider google ~> 6.0, variables
project/region/zone/name/machine_type/image_tag/home_disk_size_gb,
tfvars gitignored ahead of the tfvars.example in sub-plan 03.
```

4. `jj describe --stdin < <tempfile> && rm <tempfile> && jj new`
