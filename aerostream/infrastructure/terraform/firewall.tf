###############################################
# AeroStream – Firewall Rules
###############################################

# ── RTMP ingest (OBS → server) ───────────────────────────────
resource "google_compute_firewall" "allow_rtmp" {
  name    = "${var.vm_name}-allow-rtmp"
  network = var.network

  allow {
    protocol = "tcp"
    ports    = ["1935"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = var.tags

  description = "Allow RTMP ingest from OBS Studio."
}

# ── RTSP playback ────────────────────────────────────────────
resource "google_compute_firewall" "allow_rtsp" {
  name    = "${var.vm_name}-allow-rtsp"
  network = var.network

  allow {
    protocol = "tcp"
    ports    = ["8554"]
  }

  # UDP transport for RTSP (RTP + RTCP).
  allow {
    protocol = "udp"
    ports    = ["8000", "8001"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = var.tags

  description = "Allow RTSP playback (TCP + UDP/RTP)."
}

# ── WebRTC playback ──────────────────────────────────────────
resource "google_compute_firewall" "allow_webrtc" {
  name    = "${var.vm_name}-allow-webrtc"
  network = var.network

  # WHEP HTTP endpoint + built-in player page.
  allow {
    protocol = "tcp"
    ports    = ["8889"]
  }

  # ICE/UDP media transport.
  allow {
    protocol = "udp"
    ports    = ["8189"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = var.tags

  description = "Allow WebRTC playback (HTTP/WHEP + ICE/UDP)."
}

# ── FastAPI backend ──────────────────────────────────────────
resource "google_compute_firewall" "allow_api" {
  name    = "${var.vm_name}-allow-api"
  network = var.network

  allow {
    protocol = "tcp"
    ports    = ["8000"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = var.tags

  description = "Allow HTTP traffic to the AeroStream backend API."
}

# ── SSH access ───────────────────────────────────────────────
resource "google_compute_firewall" "allow_ssh" {
  name    = "${var.vm_name}-allow-ssh"
  network = var.network

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = var.tags

  description = "Allow SSH for administration."
}
