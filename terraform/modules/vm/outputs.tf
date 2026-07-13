# terraform/modules/vm/outputs.tf
#
# Выходные значения модуля ВМ для root-модуля и outputs.tf.

# Идентификатор виртуальной машины.
output "vm_id" {
  description = "ID виртуальной машины в Yandex Cloud"
  value       = yandex_compute_instance.vm.id
}

# Внешний IP-адрес виртуальной машины.
output "external_ip" {
  description = "Публичный IP (NAT) для SSH и HTTP"
  value       = yandex_compute_instance.vm.network_interface[0].nat_ip_address
}

# Внутренний IP-адрес виртуальной машины в подсети VPC.
output "internal_ip" {
  description = "Приватный IP внутри VPC"
  value       = yandex_compute_instance.vm.network_interface[0].ip_address
}