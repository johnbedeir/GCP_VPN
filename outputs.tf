output "nginx_private_ip" {
  description = "Private IP of the nginx VM. Open http://<this> only from inside the VPN / VPC."
  value       = google_compute_instance.nginx.network_interface[0].network_ip
}

output "wireguard_client_config_path" {
  description = "Path to the generated WireGuard client config on disk. Import it into your WireGuard app."
  value       = local_file.wireguard_client.filename
}

output "wireguard_server_endpoint" {
  description = "Public IP and port of the WireGuard VPN server."
  value       = "${google_compute_address.vpn_server.address}:51820"
}


