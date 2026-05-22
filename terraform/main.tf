terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

# ──────────────────────────────────────────
# VPC + Subnet
# ──────────────────────────────────────────

resource "google_compute_network" "inference_vpc" {
  name                    = "inference-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "private_subnet" {
  name          = "private-subnet"
  ip_cidr_range = "10.0.1.0/24"
  region        = var.region
  network       = google_compute_network.inference_vpc.id
}

# ──────────────────────────────────────────
# Cloud NAT — lets private VMs reach internet
# (to install packages) without a public IP
# ──────────────────────────────────────────

resource "google_compute_router" "nat_router" {
  name    = "nat-router"
  region  = var.region
  network = google_compute_network.inference_vpc.id
}

resource "google_compute_router_nat" "nat_config" {
  name                               = "nat-config"
  router                             = google_compute_router.nat_router.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}

# ──────────────────────────────────────────
# Firewall Rules
# ──────────────────────────────────────────

# Allow HTTP (3111) from the internet to the engine VM only
resource "google_compute_firewall" "allow_http_api" {
  name    = "allow-http-api"
  network = google_compute_network.inference_vpc.id

  allow {
    protocol = "tcp"
    ports    = ["3111"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["api-gateway"]
}

# Allow SSH to engine VM for setup
resource "google_compute_firewall" "allow_ssh_engine" {
  name    = "allow-ssh-engine"
  network = google_compute_network.inference_vpc.id

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["api-gateway"]
}

# Allow internal traffic within subnet (RPC over WebSocket port 49134)
resource "google_compute_firewall" "allow_internal" {
  name    = "allow-internal"
  network = google_compute_network.inference_vpc.id

  allow {
    protocol = "tcp"
    ports    = ["0-65535"]
  }

  allow {
    protocol = "udp"
    ports    = ["0-65535"]
  }

  source_ranges = ["10.0.1.0/24"]
}

# ──────────────────────────────────────────
# Engine VM (api-gateway) — HAS public IP
# ──────────────────────────────────────────

resource "google_compute_instance" "engine_vm" {
  name         = "engine-vm"
  machine_type = "e2-medium"   # 2 vCPU, 4GB RAM — free tier eligible
  zone         = var.zone
  tags         = ["api-gateway"]

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2204-lts"
      size  = 20
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.private_subnet.id
    network_ip = "10.0.1.10"
    # Public IP assigned via access_config
    access_config {}
  }

  metadata = {
    ssh-keys = "ubuntu:${var.ssh_public_key}"
  }
}

# ──────────────────────────────────────────
# Inference VM — NO public IP (private only)
# ──────────────────────────────────────────

resource "google_compute_instance" "inference_vm" {
  name         = "inference-vm"
  machine_type = "e2-standard-2"  # 2 vCPU, 8GB RAM — model needs headroom
  zone         = var.zone

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2204-lts"
      size  = 30   # gemma GGUF is ~270MB, but Python deps are large
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.private_subnet.id
    network_ip = "10.0.1.20"
    # NO access_config block = no public IP
  }

  metadata = {
    ssh-keys = "ubuntu:${var.ssh_public_key}"
  }
}