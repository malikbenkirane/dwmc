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
  image_ref = "ghcr.io/malikbenkirane/dwmc:${var.image_tag}"

  home_dev = "/dev/disk/by-id/google-${var.name}-home"
}

resource "google_compute_instance" "dwmc" {
  name         = var.name
  machine_type = var.machine_type
  zone         = var.zone

  metadata_startup_script = <<-EOT
    #!/bin/bash
    set -euo pipefail
    dev="${local.home_dev}"
    for i in $(seq 1 60); do
      [ -e "$dev" ] && break
      sleep 1
    done
    [ -e "$dev" ] || { echo "attached disk device never appeared: $dev"; exit 1; }
    mkdir -p "/mnt/disks/${var.name}-home"
    if ! mountpoint -q "/mnt/disks/${var.name}-home"; then
      if ! fsck -n "$dev"; then
        mkfs.ext4 -F "$dev"
      fi
      mount "$dev" "/mnt/disks/${var.name}-home"
    fi
    mkdir -p "/mnt/disks/${var.name}-home/agent"
    chown 1000:1000 "/mnt/disks/${var.name}-home/agent"
    if ! docker ps --format '{{.Names}}' | grep -qx dwmc; then
      docker rm -f dwmc || true
      docker run -d --name dwmc --restart always --shm-size 2g \
        -p 5900:5900 \
        -v "/mnt/disks/${var.name}-home/agent:/home/agent" \
        '${local.image_ref}'
    fi
  EOT

  metadata = {
    "enable-oslogin" = "FALSE"
  }

  boot_disk {
    initialize_params {
      # COS arm64 stable image family from the public cos-cloud project
      image = "projects/cos-cloud/global/images/family/cos-arm64-stable"
    }
  }

  attached_disk {
    source      = google_compute_disk.home.self_link
    device_name = "${var.name}-home"
    mode        = "READ_WRITE"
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

# Cloud NAT: the VM has no external IP, so outbound access (GHCR pull)
# goes through NAT while inbound stays IAP-only.
resource "google_compute_router" "dwmc" {
  name    = "${var.name}-router"
  network = "default"
}

resource "google_compute_router_nat" "dwmc" {
  name                               = "${var.name}-nat"
  router                             = google_compute_router.dwmc.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}
