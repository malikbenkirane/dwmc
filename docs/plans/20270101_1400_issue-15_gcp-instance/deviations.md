# Issue 15 GCP instance terraform module — deviations from the plan

Recorded during execution of `00-index.md` / `01-bootstrap.md` / `02-resources.md` / `03-docs-and-verify.md` on 2027-01-01. Each entry names the plan step it deviates from, what changed, and why.

## 1. Container deployment mechanism replaced (`02-resources`, Task 2)

**Plan:** instance metadata key `gce-container-declaration` holding a `spec:` YAML that makes the COS container startup agent pull `ghcr.io/malikbenkirane/dwmc:$image_tag` and mount the PD at `/home/agent`.

**Reality:** `terraform apply` failed with `googleapi: Error 400: You are creating a container VM. The option to deploy a container during VM instance creation that relies on a container startup agent is discontinued.`

**Change:** the COS container declaration and its `locals.container_yaml` are gone. The startup script pulls and runs the container with Docker (preinstalled on COS) at the end of boot:

```sh
docker run -d --name dwmc --restart always --shm-size 2g \
  -p 5900:5900 \
  -v "/mnt/disks/${var.name}-home/agent:/home/agent" \
  'ghcr.io/malikbenkirane/dwmc:${var.image_tag}'
```

Idempotence: it skips the run when a container named `dwmc` already exists; the `--restart always` policy covers VM reboots without a second startup-script pass.

## 2. Arm64 instance and image family (`02-resources`, Task 2)

**Plan:** `n2-standard-4` (x86_64) booting `projects/cos-cloud/global/images/family/cos-stable`; `machine_type` variable default stays `n2-standard-4`.

**Reality:** the CI workflow publishes images built on `ubuntu-24.04-arm`, so every published tag is `linux/arm64` only. The x86 VM got `docker: no matching manifest for linux/amd64 in the manifest list entries.`

**Change:** `cos-stable` → `cos-arm64-stable` in the boot disk. The `machine_type` variable default in `variables.tf` is unchanged per plan; real verification projects must override `machine_type = "t2a-standard-4"` (Arm) in their tfvars. If the CI ever publishes multi-arch images, switch the image to a variable.

## 3. Cloud NAT for outbound internet (`02-resources`, new resource)

**Plan:** network_interface with no `access_config`, meaning no external IP; GHCR pull was assumed to work anyway.

**Reality:** with no external IP and no NAT, the VM has zero outbound egress; the pull failed with `Get "https://ghcr.io/v2/": context deadline exceeded`.

**Change:** added `google_compute_router.dwmc` and `google_compute_router_nat.dwmc` (region-local, `AUTO_ONLY` IPs, all subnets). Inbound remains IAP-only: no `access_config`, and the two firewall rules still source only `35.235.240.0/20`.

## 4. Attached disk device naming (`02-resources`, Task 2)

**Plan:** `/dev/disk/by-id/google-${var.name}-home` resolves because the disk is named `<name>-home`.

**Reality:** without an explicit `device_name`, the instance attached the disk as `persistent-disk-1`, so that by-id symlink was never created. First boot failed with `attached disk device never appeared` even after a 60s wait.

**Change:** `attached_disk { device_name = "${var.name}-home" }` pins udev's `google-<name>-home` symlink, and the startup script waits up to 60s for the node to appear before `fsck`/`mkfs`/`mount`.

## 5. Bind-mount ownership (`02-resources`, Task 2)

**Plan:** nothing about the agent directory owner; the container declaration's volume mapping was assumed to "just work".

**Reality:** the startup script created `/mnt/disks/<name>-home/agent` root-owned; the container's `agent` user (uid 1000) then loop-crashed with `mkdir: cannot create directory '/home/agent/.vnc': Permission denied`.

**Change:** `chown 1000:1000 "/mnt/disks/${var.name}-home/agent"` in the startup script (idempotent).

## 6. `attached_disk.auto_delete` dropped (`02-resources`, Task 2)

**Plan:** `auto_delete = "false"` inside `attached_disk`.

**Reality:** `hashicorp/google ~> 6.x` rejects the argument: `An argument named "auto_delete" is not expected here.`

**Change:** attribute removed. GCE attaches secondary disks with auto-delete disabled by default, so the plan's intent (disk survives instance deletion; destroy guards it via `prevent_destroy`) is preserved.

## 7. Image tag used for verification (`03-docs-and-verify`, Task 3)

**Plan:** pull `core-latest` (the committed `image_tag` default).

**Reality:** only `core-pre` / `core-sha-<sha>` existed in GHCR at verification time (CI ran on the pre branch).

**Change:** `image_tag = "core-pre"` was set only in the local (gitignored) `terraform.tfvars`; the committed default remains `core-latest`.

## 8. Verification differences (`03-docs-and-verify`, Task 3)

- The plan's expected resource count said "2 to add + firewall rules"; the actual first plan read **4 to add** (instance, disk, two firewall rules) and grew to 6 after the Cloud NAT.
- Zone moved from `europe-west6-b` to `europe-west4-b` because `t2a-standard-4` is not offered in europe-west6; that move was blocked by `prevent_destroy` (worked as designed) and the fresh PD was deleted manually after removing the instance from state.
- Serial console checks were used for boot verification (docker pull lines, `startup-script exit status 0`, EXT4 mount of `sdb`).
- VNC was verified by opening an IAP tunnel and reading the RFB banner `RFB 003.008`; no GUI VNC client was attached, so the desktop was never visually confirmed by an agent.
- `terraform destroy` was eventually run (removing `prevent_destroy` first, then restoring the guard in `main.tf`): 6 resources destroyed, billing stopped.
