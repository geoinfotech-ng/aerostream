###############################################
# AeroStream – Outputs
###############################################

output "vm_external_ip" {
  description = "Public IP address of the AeroStream VM."
  value       = google_compute_instance.aerostream.network_interface[0].access_config[0].nat_ip
}

output "ssh_command" {
  description = "SSH command to connect to the VM."
  value       = "gcloud compute ssh ${var.ssh_user}@${var.vm_name} --zone=${var.zone} --project=${var.project_id}"
}

output "rtmp_ingest_url" {
  description = "Base RTMP ingest URL for OBS (append the stream key)."
  value       = "rtmp://${google_compute_instance.aerostream.network_interface[0].access_config[0].nat_ip}/live"
}

output "rtsp_playback_base" {
  description = "Base RTSP playback URL (append /live/STREAM_KEY)."
  value       = "rtsp://${google_compute_instance.aerostream.network_interface[0].access_config[0].nat_ip}:8554"
}

output "webrtc_playback_base" {
  description = "Base WebRTC playback URL (append /live/STREAM_KEY)."
  value       = "http://${google_compute_instance.aerostream.network_interface[0].access_config[0].nat_ip}:8889"
}

output "api_base_url" {
  description = "AeroStream backend API base URL."
  value       = "http://${google_compute_instance.aerostream.network_interface[0].access_config[0].nat_ip}:8000"
}
