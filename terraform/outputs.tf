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
