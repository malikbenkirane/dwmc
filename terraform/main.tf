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

resource "google_compute_disk" "home" {
  name = "${var.name}-home"
  type = "pd-balanced"
  zone = var.zone
  size = var.home_disk_size_gb

  lifecycle {
    prevent_destroy = true
  }
}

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
    source = google_compute_disk.home.self_link
    mode   = "READ_WRITE"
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

  tags = ["dwmc"]
}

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
