resource "tls_private_key" "wg_server" {
  algorithm = "ED25519"
}

resource "tls_private_key" "wg_client" {
  algorithm = "ED25519"
}

locals {
  wg_server_private_key = tls_private_key.wg_server.private_key_pem
  wg_server_public_key  = tls_private_key.wg_server.public_key_pem

  wg_client_private_key = tls_private_key.wg_client.private_key_pem
  wg_client_public_key  = tls_private_key.wg_client.public_key_pem

  # Simple /32 inside vpn_client_cidr for the first client.
  wg_server_ip = cidrhost(var.vpn_client_cidr, 1)
  wg_client_ip = cidrhost(var.vpn_client_cidr, 2)
}

resource "google_compute_address" "vpn_server" {
  name   = "${var.project_name}-vpn-server-ip"
  region = var.gcp_region
}

# README: allow WireGuard (UDP 51820) to the VPN server from the internet.
resource "google_compute_firewall" "vpn_server_wireguard" {
  name    = "${var.project_name}-vpn-server-wireguard"
  network = google_compute_network.main.id

  direction = "INGRESS"

  allow {
    protocol = "udp"
    ports    = ["51820"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["${var.project_name}-vpn-server"]
}

resource "google_compute_instance" "vpn_server" {
  name         = "${var.project_name}-vpn-server"
  machine_type = var.machine_type
  zone         = var.gcp_zone

  # Required on GCE for the VPN server to forward client traffic into the VPC.
  can_ip_forward = true

  tags = ["${var.project_name}-vpn-server"]

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
      size  = 10
      type  = "pd-balanced"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.private.id

    access_config {
      nat_ip = google_compute_address.vpn_server.address
    }
  }

  metadata_startup_script = <<-EOT
    #!/bin/bash
    set -euo pipefail

    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y wireguard iptables-persistent

    mkdir -p /etc/wireguard
    chmod 700 /etc/wireguard

    # GCE images use ens4 (not eth0); detect the default route NIC at boot time.
    IFACE=$(ip -4 route show default | awk '{print $5; exit}')

    cat >/etc/wireguard/wg0.conf <<WGEOF
    [Interface]
    Address = ${local.wg_server_ip}/32
    ListenPort = 51820
    PrivateKey = ${trimspace(local.wg_server_private_key)}

    PostUp   = iptables -A FORWARD -i wg0 -j ACCEPT; iptables -A FORWARD -o wg0 -j ACCEPT; iptables -t nat -A POSTROUTING -o $${IFACE} -j MASQUERADE
    PostDown = iptables -D FORWARD -i wg0 -j ACCEPT || true; iptables -D FORWARD -o wg0 -j ACCEPT || true; iptables -t nat -D POSTROUTING -o $${IFACE} -j MASQUERADE || true

    [Peer]
    PublicKey = ${trimspace(local.wg_client_public_key)}
    AllowedIPs = ${local.wg_client_ip}/32
    WGEOF

    echo 'net.ipv4.ip_forward=1' >/etc/sysctl.d/99-wg-forward.conf
    sysctl --system

    systemctl enable wg-quick@wg0
    systemctl start wg-quick@wg0
  EOT
}

locals {
  wireguard_client_config = <<-CFG
  [Interface]
  Address = ${local.wg_client_ip}/32
  PrivateKey = ${trimspace(local.wg_client_private_key)}
  DNS = 1.1.1.1

  [Peer]
  PublicKey = ${trimspace(local.wg_server_public_key)}
  Endpoint = ${google_compute_address.vpn_server.address}:51820
  AllowedIPs = ${var.vpc_cidr}, ${var.vpn_client_cidr}
  PersistentKeepalive = 25
  CFG
}

# README: write wireguard-client.conf locally so it can be imported into the WireGuard app.
resource "local_file" "wireguard_client" {
  filename        = "${path.module}/wireguard-client.conf"
  content         = trimspace(local.wireguard_client_config)
  file_permission = "0600"
}

