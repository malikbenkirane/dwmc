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
