# Weekly snapshots of the persistent data disk. Lives in its own state so
# destroying the studio VM never removes the backup schedule.
resource "google_compute_resource_policy" "data_snapshots" {
  name   = "spectral-weekly-data-snapshots"
  region = var.region

  snapshot_schedule_policy {
    schedule {
      weekly_schedule {
        day_of_weeks {
          day        = "SUNDAY"
          start_time = "04:00"
        }
      }
    }
    retention_policy {
      max_retention_days    = 28
      on_source_disk_delete = "KEEP_AUTO_SNAPSHOTS"
    }
    snapshot_properties {
      storage_locations = ["us"]
      labels            = { purpose = "studio-data" }
    }
  }
}

resource "google_compute_disk_resource_policy_attachment" "data" {
  name = google_compute_resource_policy.data_snapshots.name
  disk = var.data_disk_name
  zone = var.zone
}
