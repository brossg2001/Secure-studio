# Dedicated VPC for the studio, replacing Google's "default" network.
#
# The default network comes with a subnet in every region and firewall rules that allow
# SSH, RDP and ICMP from the whole internet. This network starts with no subnets and no
# allow rules: the only way in is the IAP SSH rule in main.tf.
resource "google_compute_network" "studio" {
  name                    = "${var.name_prefix}-vpc"
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

# One subnet, in the region the VM runs in.
resource "google_compute_subnetwork" "studio" {
  name          = "${var.name_prefix}-subnet"
  region        = var.region
  network       = google_compute_network.studio.id
  ip_cidr_range = var.subnet_cidr

  # Reach Google APIs (Cloud Storage, Artifact Registry) over internal addresses.
  private_ip_google_access = true

  # VPC Flow Logs: a record of connections to and from the VM, for investigation.
  # Logging charges follow traffic volume; lower flow_sampling to reduce them.
  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = var.flow_log_sampling
    metadata             = "INCLUDE_ALL_METADATA"
  }
}
