###############################################
# AeroStream – Input Variables
###############################################

variable "project_id" {
  description = "Google Cloud project ID."
  type        = string
}

variable "region" {
  description = "GCP region for the VM."
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "GCP zone for the VM."
  type        = string
  default     = "us-central1-a"
}

variable "vm_name" {
  description = "Name of the Compute Engine instance."
  type        = string
  default     = "aerostream-server"
}

variable "machine_type" {
  description = "GCE machine type. e2-standard-4 provides 4 vCPUs / 16 GB RAM which handles multiple concurrent streams comfortably."
  type        = string
  default     = "e2-standard-4"
}

variable "disk_size" {
  description = "Boot disk size in GB."
  type        = number
  default     = 50
}

variable "disk_image" {
  description = "Boot disk OS image."
  type        = string
  default     = "ubuntu-os-cloud/ubuntu-2204-lts"
}

variable "network" {
  description = "VPC network name."
  type        = string
  default     = "default"
}

variable "tags" {
  description = "Network tags applied to the VM (used by firewall rules)."
  type        = list(string)
  default     = ["aerostream"]
}

variable "repo_url" {
  description = "Git repository URL that the startup script clones."
  type        = string
  default     = "https://github.com/your-org/aerostream.git"
}

variable "repo_branch" {
  description = "Branch to check out after cloning."
  type        = string
  default     = "main"
}

variable "ssh_user" {
  description = "Default SSH username shown in the outputs."
  type        = string
  default     = "ubuntu"
}
