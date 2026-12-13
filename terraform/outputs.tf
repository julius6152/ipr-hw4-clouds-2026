output "network_id" {
  value = yandex_vpc_network.main.id
}
output "private_subnet" {
  value = { id = yandex_vpc_subnet.private.id, cidr = "10.244.0.0/24" }
}
output "bastion_ip" {
  value = yandex_compute_instance.bastion.network_interface[0].nat_ip_address
}
output "web_instances" {
  value = [for vm in yandex_compute_instance.web : {
    id         = vm.id
    name       = vm.name
    private_ip = vm.network_interface[0].ip_address
    public_ip  = vm.network_interface[0].nat_ip_address
  }]
}
output "balancer_id" {
  value = yandex_alb_load_balancer.main.id
}
output "balancer_ip" {
  value = yandex_alb_load_balancer.main.listener[0].endpoint[0].address[0].external_ipv4_address[0].address
}
