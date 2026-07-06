# README: private nginx VM with no external IP — reachable only via VPN / internal routes.
resource "google_compute_instance" "nginx" {
  name         = "${var.project_name}-nginx"
  machine_type = var.machine_type
  zone         = var.gcp_zone

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
      size  = 10
      type  = "pd-balanced"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.private.id

    # No access_config block here → no external IP → only reachable via VPN / internal routes.
  }

  metadata_startup_script = <<-EOT
    #!/bin/bash
    set -euo pipefail

    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y nginx
    systemctl enable nginx
    systemctl restart nginx
  EOT

  tags = ["${var.project_name}-nginx"]
}

