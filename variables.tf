variable "project_id" {
  type        = string
  description = "GCP project ID where resources will be created."
}

variable "gcp_region" {
  type        = string
  description = "Region for the VPC, subnetwork, router and VM (e.g. us-central1)."
}

variable "gcp_zone" {
  type        = string
  description = "Zone for the VMs (e.g. us-central1-b)."
}

variable "project_name" {
  type        = string
  description = "Prefix for resource names."
}

variable "vpc_cidr" {
  type        = string
  description = "VPC IPv4 CIDR (e.g. 10.20.0.0/16)."

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block."
  }
}

variable "private_subnet_cidr" {
  type        = string
  description = "Private subnet CIDR for the VMs (e.g. 10.20.1.0/24)."

  # Subnet must live inside the VPC, as described in the README architecture.
  validation {
    condition     = can(cidrhost(var.private_subnet_cidr, 0)) && cidrcontains(var.vpc_cidr, cidrhost(var.private_subnet_cidr, 0))
    error_message = "private_subnet_cidr must be a valid CIDR within vpc_cidr."
  }
}

variable "vpn_client_cidr" {
  type        = string
  description = "CIDR for WireGuard client IPs (e.g. 10.30.0.0/24). Used in firewall rules and the generated client config."

  # Enforce the non-overlapping CIDR requirement called out in the README.
  validation {
    condition = cidrsubnet(
      var.vpc_cidr,
      32 - min(tonumber(split("/", var.vpc_cidr)[1]), tonumber(split("/", var.vpn_client_cidr)[1])),
      0
      ) != cidrsubnet(
      var.vpn_client_cidr,
      32 - min(tonumber(split("/", var.vpc_cidr)[1]), tonumber(split("/", var.vpn_client_cidr)[1])),
      0
    )
    error_message = "vpn_client_cidr must not overlap with vpc_cidr."
  }
}

variable "machine_type" {
  type        = string
  description = "GCE machine type for both the nginx and WireGuard VMs (e.g. e2-micro)."
}

