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
