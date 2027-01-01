# GCP instance terraform module 03 — docs and verification

> **For agentic workers:** REQUIRED SUB-SKILL: Use supervised-plan-execution to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.
>
> All commits use the `core-commands` commit sequence (mktemp + Read + Write + `jj describe --stdin < <path>`) with message content from `caveman-commit`. This repo is jj-only: never run git commands.

**Issue:** docs/issues/15.md

**Goal:** Ship the committed example tfvars and outputs, document the flow in the README, and run the manual apply/VNC/persistence checklist from issue 15's test plan.

**Architecture:** Nothing new is provisioned in this sub-plan. The module root from sub-plans 01+02 gets polish (outputs, example config), the README gets a Terraform section, and then a real `terraform apply` against your project exercises the whole path: boot, GHCR pull, disk mount, IAP SSH, IAP VNC, destroy-protection, tear-down.

**Tech Stack:** Terraform 1.17.3, `gcloud` CLI, a VNC client.

---

### Task 1: Outputs and example tfvars

**Files:**
- Create: `terraform/outputs.tf`
- Create: `terraform/terraform.tfvars.example`

- [ ] **Step 1: Write `terraform/outputs.tf`**

```terraform
output "instance_name" {
  description = "Name of the dwmc instance, used in gcloud commands"
  value       = google_compute_instance.dwmc.name
}

output "instance_zone" {
  description = "Zone of the dwmc instance"
  value       = google_compute_instance.dwmc.zone
}

output "home_disk_name" {
  description = "Name of the data disk mounted at /home"
  value       = google_compute_disk.home.name
}
```

- [ ] **Step 2: Write `terraform/terraform.tfvars.example`**

```terraform
# Copy to terraform.tfvars (gitignored) and fill in.
project = "my-gcp-project"
region  = "europe-west6"
zone    = "europe-west6-b"
```

- [ ] **Step 3: Verify validate**

Run: `terraform -chdir=terraform validate`
Expected: `Success! The configuration is valid.`

- [ ] **Step 4: Commit with caveman-commit**

Message content:

```
feat(terraform): outputs and example tfvars

instance name/zone and disk name exposed for the gcloud
tunnel commands; tfvars.example documents the three inputs.
```

Then `jj new` per core-commands.

### Task 2: README section

**Files:**
- Modify: `README.md` (add a Terraform section after the build/run documentation)

- [ ] **Step 1: Append the section to `README.md`**

```markdown
## Terraform: run the desktop on a GCP VM

The desktop can run on a single GCP instance instead of (or next to) a local
`container run`. The Terraform module in `terraform/` provisions one VM that
boots the COS image and pulls the `core` image from GHCR, plus a persistent
data disk mounted at `/home` that survives `terraform destroy`.

```sh
cd terraform
cp terraform.tfvars.example terraform.tfvars   # then edit: project/region/zone
terraform init && terraform apply

# connect a VNC client through IAP (no public IP on the VM):
gcloud compute ssh dwmc --tunnel-through-iap -- -L 5900:localhost:5900
# then point your VNC client at localhost:5900
```

The data disk has `prevent_destroy` set: `terraform destroy` fails until the
guard is lifted in `terraform/main.tf` (`lifecycle { prevent_destroy = true }`
on `google_compute_disk.home`); lifting it and running `terraform destroy`
again is the deliberate tear-down step.
```

- [ ] **Step 2: Verify**

Run: `rg -n "Terraform: run the desktop" README.md`
Expected: one match.

- [ ] **Step 3: Commit with caveman-commit**

Message content:

```
docs(readme): document terraform gcp deployment and IAP vnc
```

Then `jj new` per core-commands.

### Task 3: Manual end-to-end verification (no commit)

Real `apply`, against your project. Uses the checklist from issue 15's test plan. Machine has no `--work-dir` considerations; all commands from repo root unless stated.

- [ ] **Step 1: Fill real tfvars and init**

```sh
cd terraform
cp terraform.tfvars.example terraform.tfvars
# edit project/region/zone to your values
gcloud config get-value project   # ← use this project id
terraform init
```

Expected: init green; API not-yet-enabled messages resolved by `gcloud services enable compute.googleapis.com`.

- [ ] **Step 2: Plan and review**

```sh
terraform plan -input=false
```

Expected: `2 to add` (disk + instance) `+ 2 to add` for the two firewall rules → total line reads `2+2 add / 0 change / 0 destroy` (4 resources: instance, disk, iap_ssh, iap_vnc).

- [ ] **Step 3: Apply and watch boot**

```sh
terraform apply --auto-approve
gcloud compute instances get-serial-port-output dwmc --zone $(terraform -chdir=. output -raw instance_zone) | rg -i "container|pulled|mounted" | head
```

Expected: instance RUNNING; serial output shows the COS container agent pulled `ghcr.io/malikbenkirane/dwmc:core-latest` and the disk mount succeeded (`/mnt/disks/dwmc-home`). First log lines can be slow; retry the rg after a minute.

- [ ] **Step 4: Connect over IAP**

```sh
gcloud compute ssh dwmc --tunnel-through-iap
# inside the VM:
sudo ls /mnt/disks/dwmc-home
```

Expected: SSH works; the mount point exists. Then locally:

```sh
gcloud compute ssh dwmc --tunnel-through-iap -- -L 5900:localhost:5900
# keep this session open; VNC client to localhost:5900
```

Expected: desktop appears.

- [ ] **Step 5: Persistence and destroy-protection**

Inside the VM, write a marker file:

```sh
date > /home/agent/persistence-probe
```

Then attempt destruction:

```sh
terraform destroy --auto-approve
```

Expected: destroy fails on the disk (`prevent_destroy`). Then lift the guard mentally: remove the `lifecycle { prevent_destroy = true }` block only if you actually intend to tear down; otherwise SKIP this and keep the desktop up.

- [ ] **Step 6: Tear down fully (optional, only if you want no bill now)**

Remove `prevent_destroy` from `terraform/main.tf`, then:

```sh
terraform destroy --auto-approve
```

Expected: instance and firewall rules deleted, disk deleted last. Update `docs/issues/15.md` testing plan status afterwards (which checks are ✅) — note the status markers live there, not here.

- [ ] **Step 7: Update issue 15 status and final commit**

Edit `docs/issues/15.md`, marking the Testing plan checkboxes that succeeded (per what you actually ran). Commit with message content:

```
docs(issues): record issue 15 verification status in test plan
```

Then `jj new` per core-commands.
