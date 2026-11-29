output "disk_key_id" {
  description = "Resource ID of the KMS key. Pass it to the studio stack as boot_disk_kms_key to encrypt the boot disk with CMEK."
  value       = google_kms_crypto_key.disk.id
}
