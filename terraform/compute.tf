data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2404-lts"
}

locals {
  ssh_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
  web_cloud_init = "#cloud-config\n${yamlencode({
    users = [{ name = "ubuntu", sudo = "ALL=(ALL) NOPASSWD:ALL", shell = "/bin/bash", ssh_authorized_keys = [local.ssh_key] }]
    write_files = [
      { path = "/opt/hw4/server.py", permissions = "0644", encoding = "b64", content = filebase64("${path.module}/../course/simple_web/server.py") },
      { path = "/opt/hw4/proxy.py", permissions = "0644", encoding = "b64", content = filebase64("${path.module}/../app/proxy.py") },
      { path = "/etc/systemd/system/hw4-web.service", permissions = "0644", content = "[Unit]\nDescription=HW4 course web server\nAfter=network-online.target\n[Service]\nUser=www-data\nEnvironment=PORT=8081\nExecStart=/usr/bin/python3 /opt/hw4/server.py\nRestart=always\n[Install]\nWantedBy=multi-user.target\n" },
      { path = "/etc/systemd/system/hw4-proxy.service", permissions = "0644", content = "[Unit]\nDescription=HW4 HTTP proxy\nAfter=network-online.target hw4-web.service\n[Service]\nUser=www-data\nExecStart=/usr/bin/python3 /opt/hw4/proxy.py\nRestart=always\n[Install]\nWantedBy=multi-user.target\n" }
    ]
    runcmd = [["systemctl", "daemon-reload"], ["systemctl", "enable", "--now", "hw4-web", "hw4-proxy"]]
  })}"
}

resource "yandex_compute_instance" "bastion" {
  name        = "${var.prefix}-bastion"
  hostname    = "${var.prefix}-bastion"
  platform_id = "standard-v2"
  zone        = var.zone
  resources {
    cores         = 2
    memory        = 1
    core_fraction = 20
  }
  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 10
      type     = "network-ssd"
    }
  }
  network_interface {
    subnet_id          = yandex_vpc_subnet.public.id
    nat                = true
    security_group_ids = [yandex_vpc_security_group.bastion.id]
  }
  metadata = {
    ssh-keys = "ubuntu:${local.ssh_key}"
    user-data = sensitive("#cloud-config\n${yamlencode({
      users = [{ name = "ubuntu", sudo = "ALL=(ALL) NOPASSWD:ALL", shell = "/bin/bash", ssh_authorized_keys = [local.ssh_key] }]
      write_files = [
        { path = "/root/.ssh/hw4-key", permissions = "0600", encoding = "b64", content = filebase64("${path.module}/../.private/id_ed25519") },
        { path = "/opt/hw4/check.py", permissions = "0644", encoding = "b64", content = filebase64("${path.module}/../scripts/check_level8_remote.py") },
        { path = "/opt/hw4/config.json", permissions = "0644", content = jsonencode({
          balancer_ip   = yandex_alb_load_balancer.main.listener[0].endpoint[0].address[0].external_ipv4_address[0].address
          web_instances = [for vm in yandex_compute_instance.web : { id = vm.id, name = vm.name, private_ip = vm.network_interface[0].ip_address, public_ip = vm.network_interface[0].nat_ip_address }]
        }) }
      ]
      runcmd = [["python3", "/opt/hw4/check.py"]]
    })}")
  }
}

resource "yandex_compute_instance" "web" {
  count                     = 2
  name                      = "${var.prefix}-web-${count.index + 1}"
  hostname                  = "${var.prefix}-web-${count.index + 1}"
  platform_id               = "standard-v2"
  zone                      = var.zone
  allow_stopping_for_update = true
  resources {
    cores         = 2
    memory        = 1
    core_fraction = 20
  }
  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 10
      type     = "network-hdd"
    }
  }
  network_interface {
    subnet_id          = yandex_vpc_subnet.private.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.web.id]
  }
  metadata = {
    ssh-keys  = "ubuntu:${local.ssh_key}"
    user-data = local.web_cloud_init
  }
}
