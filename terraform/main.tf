resource "google_compute_firewall" "web" {
  name    = "delivery-allow-ssh-http"
  network = "default"

  allow {
    protocol = "tcp"
    ports    = ["22", "80"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["delivery-web"]
}

resource "google_compute_instance" "web" {
  count        = 2
  name         = "delivery-web-${count.index + 1}"
  machine_type = "e2-micro"
  tags         = ["delivery-web"]

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
      size  = 10
      type  = "pd-standard"
    }
  }

  network_interface {
    network = "default"
    access_config {}
  }

  metadata = {
    ssh-keys = "${var.ssh_user}:${file(pathexpand(var.ssh_public_key_path))}"
  }
}