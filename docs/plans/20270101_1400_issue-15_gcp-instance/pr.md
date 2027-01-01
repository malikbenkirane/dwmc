# GCP instance terraform module: run dwmc on a single VM with IAP-only access

## Summary

- **terraform/** — new module for issue 15, verified end-to-end against a live project and torn down afterwards:
  - `google_compute_disk.home` (pd-balanced, `prevent_destroy`) formatted ext4 on first boot and mounted at `/mnt/disks/dwmc-home`, bind-mounted into the container as `/home/agent`.
  - `google_compute_instance.dwmc` booting COS; the startup script pulls and runs `ghcr.io/malikbenkirane/dwmc:$image_tag` via Docker (the GCE container startup agent is discontinued server-side, see deviations.md).
  - Cloud NAT for outbound egress (GHCR pull, Keepalive) with no external IP; inbound access only through IAP (`35.235.240.0/20`) on tcp 22 and 5900.
  - Outputs `instance_name` / `instance_zone` / `home_disk_name` for the gcloud tunnel commands; `terraform.tfvars.example` documents every input (`project`, `region`, `zone`, `name`, `machine_type`, `image_tag`, `home_disk_size_gb`) with inline guidance, including the arm64 machine-type note.
  - Toolchain pinned via `.terraform-version` (1.17.3); tfvars and state gitignored.
- **README.md** — new Terraform section: init/apply, VNC over IAP tunnel, and the deliberate tear-down procedure behind the `prevent_destroy` guard.
- **docs/issues/15.md** — test plan marked with what actually ran, plus a deviations summary.
- **docs/plans/20270101_1400_issue-15_gcp-instance/deviations.md** — detailed plan-vs-reality log: container-declaration → Docker startup script, arm64 (`t2a-standard-4` + `cos-arm64-stable`, CI publishes arm64-only images), Cloud NAT, disk `device_name` pinning + 60s wait, bind-mount ownership, dropped `attached_disk.auto_delete` (removed from the provider), and `image_tag = core-pre` used for live verification.

## What was verified

- `terraform plan` (4→6 resources) and `apply` against a real project.
- Serial console shows the GHCR image pull, ext4 formatting/mounting of the PD, and `startup-script exit status 0`.
- SSH and VNC reachable only through IAP tunnels (RFB banner on 5900).
- A probe file in `/home/agent` survived full instance recreation; `prevent_destroy` blocked deleting the disk when a zone change demanded it.
- Full `terraform destroy` succeeded after temporarily lifting the guard; billing on the module stopped.

## Rollout or migration notes

Images published by CI are `linux/arm64` only, so deployments must set `machine_type = "t2a-standard-4"` (or publish multi-arch images and switch the boot image family back). `image_tag` defaults to `core-latest`; set `core-pre` if the main-branch tag is not yet published.
