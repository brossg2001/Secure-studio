# Persistent data disk: read-only reference. Create it by hand once, so
# `terraform destroy` can never delete your models and outputs.
data "google_compute_disk" "persistent_storage" {
  name = var.data_disk_name
  zone = var.zone
}

data "google_compute_image" "golden" {
  name = var.golden_image
}

# Dedicated service account with only logging and metrics rights.
# Avoids the default compute service account, which has Editor on the project.
resource "google_service_account" "studio" {
  account_id   = "${var.name_prefix}-vm"
  display_name = "Studio VM (least privilege)"
}

resource "google_project_iam_member" "log_writer" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.studio.email}"
}

resource "google_project_iam_member" "metric_writer" {
  project = var.project_id
  role    = "roles/monitoring.metricWriter"
  member  = "serviceAccount:${google_service_account.studio.email}"
}

# SSH only through Identity-Aware Proxy (Google's fixed range).
resource "google_compute_firewall" "iap_ssh" {
  name      = "${var.name_prefix}-allow-iap-ssh"
  network   = google_compute_network.studio.id
  direction = "INGRESS"

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = ["35.235.240.0/20"]
  target_tags   = ["studio"]
}

# Outbound internet for package and model downloads. No inbound path is created.
resource "google_compute_router" "studio" {
  name    = "${var.name_prefix}-router"
  region  = var.region
  network = google_compute_network.studio.id
}

resource "google_compute_router_nat" "studio" {
  name                               = "${var.name_prefix}-nat"
  router                             = google_compute_router.studio.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}

# OS Login for the whole project: SSH access follows Google accounts and IAM roles
# instead of key files in metadata. Adds one item and leaves other metadata alone.
resource "google_compute_project_metadata_item" "oslogin" {
  key   = "enable-oslogin"
  value = "TRUE"
}

# Require 2-Step Verification for SSH through OS Login. Turn on 2-Step Verification
# on your Google account BEFORE applying this, or your own SSH logins will fail.
resource "google_compute_project_metadata_item" "oslogin_2fa" {
  key   = "enable-oslogin-2fa"
  value = "TRUE"

  depends_on = [google_compute_project_metadata_item.oslogin]
}

resource "google_compute_instance" "ai_workstation" {
  name         = "${var.name_prefix}-workstation"
  machine_type = var.machine_type
  zone         = var.zone
  tags         = ["studio"]

  metadata = {
    enable-oslogin         = "TRUE"
    block-project-ssh-keys = "TRUE" # SSH keys pasted into project metadata cannot reach this VM
  }

  desired_status            = var.running ? "RUNNING" : "TERMINATED"
  allow_stopping_for_update = true

  guest_accelerator {
    type  = var.gpu_type
    count = 1
  }

  scheduling {
    on_host_maintenance = "TERMINATE"
    automatic_restart   = true
  }

  boot_disk {
    # Customer-managed encryption (CMEK) when a key is supplied, otherwise Google-managed.
    kms_key_self_link = var.boot_disk_kms_key

    initialize_params {
      image = data.google_compute_image.golden.self_link
      size  = var.boot_disk_size_gb
      type  = "pd-balanced"
    }
  }

  attached_disk {
    source      = data.google_compute_disk.persistent_storage.self_link
    device_name = "data-disk"
  }

  # No access_config block = no public IP.
  network_interface {
    subnetwork = google_compute_subnetwork.studio.id
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  service_account {
    email  = google_service_account.studio.email
    scopes = ["cloud-platform"]
  }

  metadata_startup_script = <<-SCRIPT
    #!/bin/bash
    mkdir -p /mnt/data
    mountpoint -q /mnt/data || mount -o discard,defaults,nofail /dev/disk/by-id/google-data-disk /mnt/data
    # Group-writable for OS Login admins only (not world-writable). The setgid bit
    # makes new files inherit the group.
    if getent group google-sudoers >/dev/null; then
      chgrp google-sudoers /mnt/data
      chmod 2775 /mnt/data
    fi
  SCRIPT

  depends_on = [google_compute_router_nat.studio]
}
