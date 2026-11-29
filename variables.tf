variable "project_id" {
  description = "GCP project ID that hosts the studio."
  type        = string
}

variable "region" {
  description = "Region for the router and NAT."
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "Zone for the VM. Must have L4 GPU capacity and match the data disk zone."
  type        = string
  default     = "us-central1-a"
}

variable "name_prefix" {
  description = "Prefix for resource names."
  type        = string
  default     = "spectral"
}

variable "subnet_cidr" {
  description = "Internal address range for the studio subnet."
  type        = string
  default     = "10.10.0.0/24"

  validation {
    condition     = can(cidrhost(var.subnet_cidr, 0))
    error_message = "subnet_cidr must be a valid CIDR range, such as 10.10.0.0/24."
  }
}

variable "flow_log_sampling" {
  description = "Share of network flows recorded by VPC Flow Logs, from 0.0 to 1.0. The CIS benchmark recommends 1.0; lower values cost less."
  type        = number
  default     = 1.0

  validation {
    condition     = var.flow_log_sampling > 0 && var.flow_log_sampling <= 1
    error_message = "flow_log_sampling must be greater than 0 and at most 1."
  }
}

variable "machine_type" {
  description = "Machine type. g2-standard-4 is the smallest that supports one L4."
  type        = string
  default     = "g2-standard-4"
}

variable "gpu_type" {
  description = "Accelerator type."
  type        = string
  default     = "nvidia-l4"
}

variable "data_disk_name" {
  description = "Name of the EXISTING persistent data disk. Terraform reads it and never creates or deletes it."
  type        = string
}

variable "golden_image" {
  description = "Name of an existing image in the project used for the boot disk."
  type        = string
}

variable "boot_disk_size_gb" {
  description = "Boot disk size in GB."
  type        = number
  default     = 50
}

variable "running" {
  description = "true = VM RUNNING, false = VM TERMINATED (stops compute billing, keeps the VM definition)."
  type        = bool
  default     = true
}

variable "tunnel_bind_address" {
  description = "Local address the ComfyUI tunnel listens on. Keep localhost unless you tunnel from a jump box and browse from another machine."
  type        = string
  default     = "localhost"
}

variable "boot_disk_kms_key" {
  description = "Full resource ID of a Cloud KMS key used to encrypt the boot disk (CMEK). Leave null to use Google-managed encryption."
  type        = string
  default     = null
}
