# GCP instance terraform module — Index

**Issue:** docs/issues/15.md

Sub-plans (execution order):
- [ ] 01-bootstrap — scaffold `terraform/`: `.terraform-version`, `.gitignore`, `variables.tf`, provider block; verified by `terraform init && terraform validate`
- [ ] 02-resources — `google_compute_disk` with `prevent_destroy` + `google_compute_instance` running the `core` image on COS with IAP-only VNC; verified by `terraform plan`
- [ ] 03-docs-and-verify — `tfvars.example`, outputs, README section, manual apply/VNC checklist from issue 15's test plan

Concurrent-eligible batches: none — single sequential stream.

Why this order and split: each sub-plan leaves the module in a state that parses and validates; the disk must exist before the instance that mounts it can be written coherently; docs and the manual-only verification steps are safe to do last.
