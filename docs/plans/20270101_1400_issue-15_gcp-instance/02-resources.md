# GCP instance terraform module 02 — resources

> **For agentic workers:** REQUIRED SUB-SKILL: Use supervised-plan-execution to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.
>
> All commits use the `core-commands` commit sequence (mktemp + Read + Write + `jj describe --stdin < <path>`) with message content from `caveman-commit`. This repo is jj-only: never run git commands.

**Issue:** docs/issues/15.md

**Goal:** Add the Persistent Disk (ext4, `prevent_destroy`) and the single `google_compute_instance` running the `core` image on COS with GHCR pull at boot, VNC over IAP only, no external IP.

**Architecture:** The disk is a separate `google_compute_disk` attached as a secondary read/write disk with `auto_delete = false`; a startup script formats it ext4 (first boot only) and mounts it at `/mnt/disks/<name>-home`, which is bind-mounted into the container as `/home/agent` through the COS container declaration. Two firewall rules open tcp 22 and tcp 5900 only to the IAP range `35.235.240.0/20`, so the VM needs no public IP.

**Tech Stack:** Terraform, hashicorp/google ~> 6.0, COS stable image family with `gce-container-declaration` VM metadata.

---

### Task 1: Persistent Disk with prevent_destroy

**Files:**
- Modify: `terraform/main.tf` (append disk resource)

- [ ] **Step 1: Append to `terraform/main.tf`**

```terraform
resource "google_compute_disk" "home" {
  name = "${var.name}-home"
  type = "pd-balanced"
  zone = var.zone
  size = var.home_disk_size_gb

  lifecycle {
    prevent_destroy = true
  }
}
```

- [ ] **Step 2: Verify validate and plan**

No `terraform.tfvars` exists yet (it arrives in sub-plan 03), so run with variables on the command line. Substitute a project id you have access to (read it from `gcloud config get-value project` once, then paste it):

Run: `terraform -chdir=terraform plan -input=false -var project=<your-project> -var region=europe-west6 -var zone=europe-west6-b`
Expected: plan shows `1 to add: google_compute_disk.home`. This calls the compute API to read the disk location, so it can fail with API permission errors while validating fine; if that happens, `terraform -chdir=terraform validate` printing `Success!` is the hard gate for this task and the full plan is exercised in sub-plan 03 with real tfvars.

Run: `terraform -chdir=terraform validate`
Expected: `Success! The configuration is valid.`

- [ ] **Step 3: Commit with caveman-commit**

Message content:

```
feat(terraform): add home data disk guarded by prevent_destroy

pd-balanced, zone-local, sized by variable; destroy failure on
the disk is the deliberate tear-down step from issue 15.
```

Then `jj new` per core-commands.

### Task 2: COS instance with container declaration and PD mount

**Files:**
- Modify: `terraform/main.tf` (append locals + instance resource)

- [ ] **Step 1: Append locals with the COS container declaration**

```terraform
locals {
  container_yaml = <<-YAML
    spec:
      containers:
        - name: dwmc
          image: 'ghcr.io/malikbenkirane/dwmc:${var.image_tag}'
          volumeMounts:
            - name: home
              mountPath: /home/agent
      volumes:
        - name: home
          hostPath:
            path: /mnt/disks/${var.name}-home/agent
  YAML

  home_dev = "/dev/disk/by-id/google-${var.name}-home"
}
```

Note: image refs in `volumeMounts` use `mountPath`; the GitHub container registry path is `ghcr.io/malikbenkirane/dwmc` with tag from `var.image_tag` (e.g. `core-latest`).

- [ ] **Step 2: Append the startup script and the instance resource**

```terraform
resource "google_compute_instance" "dwmc" {
  name         = var.name
  machine_type = var.machine_type
  zone         = var.zone

  metadata_startup_script = <<-EOT
    #!/bin/bash
    set -euo pipefail
    mkdir -p "/mnt/disks/${var.name}-home"
    if ! mountpoint -q "/mnt/disks/${var.name}-home"; then
      if ! fsck -n "${local.home_dev}"; then
        mkfs.ext4 -F "${local.home_dev}"
      fi
      mount "${local.home_dev}" "/mnt/disks/${var.name}-home"
    fi
    mkdir -p "/mnt/disks/${var.name}-home/agent"
  EOT

  metadata = {
    "gce-container-declaration" = local.container_yaml
    "enable-oslogin"            = "FALSE"
  }

  boot_disk {
    initialize_params {
      # COS stable image family from the public cos-cloud project
      image = "projects/cos-cloud/global/images/family/cos-stable"
    }
  }

  attached_disk {
    source      = google_compute_disk.home.self_link
    mode        = "READ_WRITE"
    auto_delete = "false"
  }

  network_interface {
    # no access_config block: no external IP, everything goes through IAP
    network = "default"
  }

  # default compute service account is sufficient for a public image
  service_account {
    scopes = ["cloud-platform"]
  }

  labels = {
    app = "dwmc"
    env = "dev"
  }

  scheduling {
    provisioning_model = "STANDARD"
  }
}
```

- [ ] **Step 3: Verify validate**

Run: `terraform -chdir=terraform validate`
Expected: `Success! The configuration is valid.` (network `default` is validated as a plain name; if the project has no `default` network, VPC name is a follow-up: replace with the network name.)

- [ ] **Step 4: Commit with caveman-commit**

Message content:

```
feat(terraform): add dwmc COS instance pulling core image

single n2 instance, container pulled from GHCR by the COS agent
at boot, home PD mounted into /home/agent, no external IP.
```

Then `jj new` per core-commands.

### Task 3: IAP-only firewall rules

**Files:**
- Modify: `terraform/main.tf` (append two firewall resources)

- [ ] **Step 1: Append the firewall rules**

```terraform
resource "google_compute_firewall" "iap_ssh" {
  name    = "${var.name}-iap-ssh"
  network = "default"

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  target_tags   = ["dwmc"]
  source_ranges = ["35.235.240.0/20"]
}

resource "google_compute_firewall" "iap_vnc" {
  name    = "${var.name}-iap-vnc"
  network = "default"

  allow {
    protocol = "tcp"
    ports    = ["5900"]
  }

  target_tags   = ["dwmc"]
  source_ranges = ["35.235.240.0/20"]
}
```

- [ ] **Step 2: Tag the instance so the rules match**

In `terraform/main.tf`, add `tags = ["dwmc"]` to the instance resource body (next to `labels`).

- [ ] **Step 3: Verify validate**

Run: `terraform -chdir=terraform validate`
Expected: `Success! The configuration is valid.`

- [ ] **Step 4: Commit with caveman-commit**

Message content:

```
feat(terraform): open ssh and vnc to IAP range only

no external IP on the instance; access goes through
gcloud compute start-iap-tunnel on tcp 22 and 5900.
```

Then `jj new` per core-commands.
