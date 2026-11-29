terraform {
  backend "gcs" {
    bucket = "your-terraform-state-bucket"
    prefix = "persistent"
  }
}
