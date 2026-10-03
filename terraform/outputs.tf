output "web_public_ips" {
  description = "Public IPs of the web VMs, used in the Ansible inventory"
  value       = google_compute_instance.web[*].network_interface[0].access_config[0].nat_ip
}