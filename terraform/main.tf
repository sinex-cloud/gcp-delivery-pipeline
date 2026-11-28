resource "google_compute_firewall" "web" {

  #checkov:skip=CKV_GCP_2:GitLab shared runners have changing IPs; key-only login, see README limitations

  #checkov:skip=CKV_GCP_106:Public web server must accept HTTP on port 80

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

  #checkov:skip=CKV_GCP_40:Public IP needed so the CI runner can reach the VMs over SSH

  #checkov:skip=CKV_GCP_38:Customer-supplied disk keys are out of scope for this demo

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

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  metadata = {
    block-project-ssh-keys = "true"
    ssh-keys               = "${var.ssh_user}:${file(pathexpand(var.ssh_public_key_path))}"
  }
}
