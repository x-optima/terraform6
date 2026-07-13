# terraform/modules/vm/main.tf
#
# Переиспользуемый модуль виртуальной машины.
# Создаёт Compute Instance с cloud-init user-data (Docker, SSH).

terraform {
  required_providers {
    yandex = {
      source = "yandex-cloud/yandex"
    }
  }
}

# Получаем актуальный образ ВМ по семейству.
# Это позволяет использовать, например, Ubuntu 22.04 LTS
# без жёсткой привязки к конкретному image_id.
data "yandex_compute_image" "image" {
  family = var.image_family
}

# Виртуальная машина для размещения приложения.
# Параметры ресурса передаются из root-модуля,
# чтобы модуль оставался переиспользуемым.
resource "yandex_compute_instance" "vm" {
  name        = var.vm_name
  platform_id = var.platform_id # Тип платформы (CPU/RAM профиль)
  zone        = var.zone        # Зона размещения ВМ

  # Вычислительные ресурсы виртуальной машины.
  resources {
    cores         = var.cores
    memory        = var.memory
    core_fraction = var.core_fraction
  }

  # Загрузочный диск создаётся из образа,
  # найденного через data source по family.
  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.image.id
      size     = var.disk_size
    }
  }

  # Сетевой интерфейс ВМ.
  # Здесь задаются подсеть, внешний NAT и security groups.
  network_interface {
    subnet_id          = var.subnet_id          # Подсеть VPC
    nat                = var.nat                # Публичный IP для доступа из интернета
    security_group_ids = var.security_group_ids # SG с портами 22, 80, 443
  }

  # Service account используется ВМ для доступа
  # к ресурсам Yandex Cloud, например к Container Registry.
  service_account_id = var.service_account_id

  # Metadata виртуальной машины.
  # Сохраняем все metadata, переданные извне,
  # и дополнительно подставляем user-data для cloud-init.
  metadata = merge(
    var.metadata,
    {
      # Включаем serial console для отладки при проблемах с cloud-init.
      serial-port-enable = "1"

      # Cloud-init (задание 2): Docker, Compose, SSH-пользователь.
      # Деплой контейнера — Ansible (ansible/roles/webapp).
      user-data = templatefile("${path.module}/cloud-init.yaml.tftpl", {
        vm_user        = var.vm_user
        ssh_public_key = var.ssh_public_key
      })
    }
  )

  # Labels нужны для удобной группировки и навигации по ресурсам.
  labels = var.labels
}