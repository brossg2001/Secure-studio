output "ssh_command" {
  description = "Open an SSH session through IAP."
  value       = "gcloud compute ssh ${google_compute_instance.ai_workstation.name} --zone ${var.zone} --tunnel-through-iap --project ${var.project_id}"
}

output "comfyui_tunnel_command" {
  description = "Forward ComfyUI (port 8188) to this machine through IAP. Listens on localhost only by default."
  value       = "gcloud compute ssh ${google_compute_instance.ai_workstation.name} --zone ${var.zone} --tunnel-through-iap --project ${var.project_id} -- -L ${var.tunnel_bind_address}:8188:localhost:8188"
}
