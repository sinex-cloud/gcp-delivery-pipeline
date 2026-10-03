variable "project_id" {
  description = "GCP project to deploy into"
  type        = string
}

variable "region" {
  description = "GCP region (us-central1 is free-tier eligible for e2-micro)"
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "GCP zone for the VMs"
  type        = string
  default     = "us-central1-a"
}

variable "ssh_user" {
  description = "Linux user created on the VMs for Ansible to log in as"
  type        = string
  default     = "deploy"
}

variable "ssh_public_key_path" {
  description = "Path to the public SSH key allowed to log into the VMs"
  type        = string
  default     = "~/.ssh/delivery-deploy.pub"
}