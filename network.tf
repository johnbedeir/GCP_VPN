resource "google_compute_network" "main" {
  name                    = "${var.project_name}-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "private" {
  name          = "${var.project_name}-private-subnet"
  ip_cidr_range = var.private_subnet_cidr
  region        = var.gcp_region
  network       = google_compute_network.main.id

  private_ip_google_access = true
}

# Cloud Router + Cloud NAT give the private subnet outbound internet access
# so the VM can install packages (apt-get for nginx) without a public IP.

resource "google_compute_router" "main" {
  name    = "${var.project_name}-router"
  region  = var.gcp_region
  network = google_compute_network.main.id
}

resource "google_compute_router_nat" "main" {
  name                               = "${var.project_name}-nat"
  router                             = google_compute_router.main.name
  region                             = var.gcp_region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  subnetwork {
    name                    = google_compute_subnetwork.private.id
    source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
  }
}

# README: HTTP (port 80) only from the VPC and VPN client CIDRs, and only to the nginx VM.
resource "google_compute_firewall" "allow_http_from_vpn_and_vpc" {
  name    = "${var.project_name}-allow-http-from-vpn-and-vpc"
  network = google_compute_network.main.id

  direction = "INGRESS"

  allow {
    protocol = "tcp"
    ports    = ["80"]
  }

  source_ranges = [
    var.vpc_cidr,
    var.vpn_client_cidr,
  ]

  # Scope to nginx only so the WireGuard server is not exposed on port 80.
  target_tags = ["${var.project_name}-nginx"]
}

