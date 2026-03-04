###############################################
# AeroStream – Compute Engine VM
###############################################

resource "google_compute_instance" "aerostream" {
  name         = var.vm_name
  machine_type = var.machine_type
  zone         = var.zone

  tags = var.tags

  boot_disk {
    initialize_params {
      image = var.disk_image
      size  = var.disk_size
      type  = "pd-ssd"
    }
  }

  network_interface {
    network = var.network

    # Allocate an ephemeral public IP so OBS and viewers can reach the VM.
    access_config {}
  }

  # Run the startup script that installs Docker and launches the containers.
  metadata_startup_script = templatefile(
    "${path.module}/../gcp/startup-script.sh",
    {
      repo_url    = var.repo_url
      repo_branch = var.repo_branch
    }
  )

  # Allow the instance to be stopped and re-created on config changes.
  allow_stopping_for_update = true

  service_account {
    scopes = [
      "https://www.googleapis.com/auth/logging.write",
      "https://www.googleapis.com/auth/monitoring.write",
    ]
  }

  labels = {
    app         = "aerostream"
    environment = "production"
    managed_by  = "terraform"
  }
}
