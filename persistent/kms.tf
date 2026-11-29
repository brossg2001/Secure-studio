data "google_project" "this" {}

# Key ring and key are permanent in GCP; they cannot be deleted once created.
resource "google_kms_key_ring" "studio" {
  name     = "spectral-keyring"
  location = var.region
}

resource "google_kms_crypto_key" "disk" {
  name            = "spectral-disk-key"
  key_ring        = google_kms_key_ring.studio.id
  rotation_period = "7776000s" # 90 days

  lifecycle {
    prevent_destroy = true
  }
}

# Lets Compute Engine use the key to encrypt and decrypt disks.
resource "google_kms_crypto_key_iam_member" "compute_agent" {
  crypto_key_id = google_kms_crypto_key.disk.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:service-${data.google_project.this.number}@compute-system.iam.gserviceaccount.com"
}

# The secret's container only. The value is added by hand, never in Terraform.
resource "google_secret_manager_secret" "demo" {
  secret_id = "spectral-demo-secret"

  replication {
    auto {}
  }
}
