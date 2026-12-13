variable "cloud_id" {
  type = string
}
variable "folder_id" {
  type = string
}
variable "zone" {
  type    = string
  default = "ru-central1-a"
}
variable "prefix" {
  type    = string
  default = "ipr-hw4-yuliy"
}
variable "ssh_public_key_path" {
  type = string
}
variable "admin_cidr" {
  type        = string
  description = "Публичный IPv4 компьютера с SSH, с маской /32."
  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && endswith(var.admin_cidr, "/32")
    error_message = "Укажите один IPv4-адрес с маской /32."
  }
}
