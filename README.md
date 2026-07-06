## GCP VPN + Private nginx VM with Terraform

This folder is the **GCP version** of your AWS `AWS_VPN` example: a private web VM (nginx) that should only be reachable over a VPN, not from the public internet.

### Important difference vs AWS

- **AWS** has a managed **Client VPN** service that speaks OpenVPN and lets Terraform generate a ready‑to‑import `client.ovpn`.
- **GCP** has **Cloud VPN**, which is primarily **site‑to‑site (IPsec)**. There is **no 1:1 equivalent of AWS Client VPN** that gives you an OpenVPN profile out of the box.
- Because of that, this Terraform stack focuses on:
  - creating the **private network + nginx VM** correctly on GCP
  - locking it down so that **only traffic from your future VPN CIDR / VPC** can reach it
  - leaving you free to plug in your preferred VPN solution (Cloud VPN, self‑hosted OpenVPN/WireGuard, etc.).

You still get the same end‑goal: **HTTP only reachable when you’re “inside” the VPN network**, but the VPN itself is configured differently on GCP.

---

## What this stack creates (GCP)

- **Custom VPC** with a single **private subnet** (no public IPs on the app VM).
- **Cloud Router + Cloud NAT** so the VMs can reach the internet without public IPs.
- **Firewall rule** allowing TCP **80** only from:
  - `vpc_cidr` (internal traffic inside the VPC, once routed)
  - `vpn_client_cidr` (the CIDR from which the WireGuard VPN hands out client IPs).
- **Private nginx VM**:
  - Debian 12, **no external IP**
  - startup script that **installs nginx** and leaves the default welcome page in place.
- **WireGuard VPN server VM**:
  - In the same VPC, with a **static external IP**.
  - WireGuard installed and configured automatically by startup script.
  - Terraform generates server + client keys and writes a ready‑to‑import **`wireguard-client.conf`** file on your machine.

### Files

- `versions.tf` – Terraform + provider constraints.
- `providers.tf` – `google` provider with `project_id` and `gcp_region`.
- `variables.tf` – project, region, CIDRs, machine type, and `vpn_client_cidr`.
- `network.tf` – VPC, private subnet, Cloud Router, Cloud NAT, and firewalls.
- `vm.tf` – private nginx VM (no public IP) with a startup script that installs nginx.
- `vpn_server.tf` – WireGuard VPN server VM, keys, firewall, and generated client config.
- `outputs.tf` – prints the nginx VM private IP and the WireGuard client config path.

---

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/install) `>= 1.3`
- A GCP project with:
  - `Compute Engine API` enabled
  - `Cloud Router` / `Cloud NAT` APIs enabled
- A way to authenticate the `google` provider, e.g.:
  - `GOOGLE_APPLICATION_CREDENTIALS` pointing to a service account key JSON
  - or `gcloud auth application-default login`.

---

## Configure variables

Create a `terraform.tfvars` in this folder (not committed) with values that **do not overlap** between VPC and VPN client CIDRs, similar to AWS:

```hcl
project_id        = "your-gcp-project-id"
gcp_region        = "us-central1"
project_name      = "gcp-vpn-demo"
vpc_cidr          = "10.20.0.0/16"
private_subnet_cidr = "10.20.1.0/24"
vpn_client_cidr   = "10.30.0.0/24"
machine_type      = "e2-micro"
```

- `vpc_cidr` and `vpn_client_cidr` **must not overlap**, so routing stays predictable (same idea as AWS `vpc_cidr` vs `client_vpn_cidr`).
- `vpn_client_cidr` is **only used in firewall rules here**; your actual VPN solution must be configured to hand out addresses from this range and route them into the VPC.

---

## Deploy

```bash
cd /path/to/GCP_VPN
terraform init
terraform apply
```

After apply, show outputs:

```bash
terraform output

# Raw private IP for nginx VM
terraform output -raw nginx_private_ip

# Path to WireGuard client config on disk
terraform output -raw wireguard_client_config_path
```

The value from `nginx_private_ip` is what you’ll hit with `http://<ip>` **after** you connect using the WireGuard client config.

---

## Connect with the generated WireGuard config

This GCP stack now behaves like the AWS example:

- AWS: Terraform generates `client.ovpn` for AWS Client VPN.
- GCP: Terraform generates `wireguard-client.conf` for the WireGuard client.

Steps:

1. After `terraform apply`, run:

   ```bash
   terraform output -raw wireguard_client_config_path
   ```

   This prints the absolute path to `wireguard-client.conf` on your machine (inside this folder).

2. Open the **WireGuard** app on your laptop and **import** that file:
   - On macOS: *Add Tunnel* → *Import from file* → select `wireguard-client.conf`.
   - On Windows/Linux: similar “Import from file” flow.

3. Activate the tunnel.

4. While the tunnel is active, open:

   ```bash
   http://$(terraform output -raw nginx_private_ip)
   ```

   You should see the **default nginx welcome page**.

5. Disconnect the tunnel and try the same URL again – it should no longer be reachable from your machine, because the nginx VM has **no public IP** and the firewall only allows HTTP from `vpc_cidr` and `vpn_client_cidr`.

---

## Destroy

```bash
terraform destroy
```

This will remove the VPC, NAT, firewall rules and the nginx VM.
