# terraform/vm.tf
#
# Root-модуль: web-ВМ.
# cloud-init: Docker + SSH. Деплой контейнера: scripts/deploy.sh (Ansible).

module "web_vm" {
  source = "./modules/vm"

  vm_name        = "web-vm"
  vm_user        = var.vm_user
  ssh_public_key = var.ssh_public_key
  zone           = var.default_zone
  image_family   = var.vm_image_family
  subnet_id      = yandex_vpc_subnet.app.id
  nat            = true

  security_group_ids = [yandex_vpc_security_group.web.id]
  service_account_id = yandex_iam_service_account.vm.id

  labels = {
    role = "web"
  }

  # SSH-ключ в metadata (на Ubuntu-образе YC часто вход как ubuntu).
  metadata = {
    ssh-keys = "${var.vm_user}:${var.ssh_public_key}"
  }
}
