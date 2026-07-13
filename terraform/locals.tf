# terraform/locals.tf
#
# Локальные вычисляемые значения root-модуля:
# - CIDR подсетей
# - пароль MySQL (из Lockbox или переменной)
# - полное имя Docker-образа в Container Registry

locals {
  # CIDR подсети приложения, где размещается web-виртуальная машина.
  app_subnet_cidr = "10.20.1.0/24"

  # CIDR подсети базы данных в основной зоне.
  db_subnet_cidr = "10.20.2.0/24"

  # CIDR подсети базы данных во второй зоне доступности.
  db_subnet_b_cidr = "10.20.3.0/24"

  # Итоговый пароль MySQL, используемый в проекте.
  # Если включён Lockbox, пароль читается из секрета через data source.
  # Если Lockbox отключён, используется значение переменной mysql_user_password.
  mysql_password = var.use_lockbox ? data.yandex_lockbox_secret_version_entry.mysql_password[0].text_value : var.mysql_user_password

  # Полное имя контейнерного образа в Yandex Container Registry.
  # Используется в outputs и scripts/deploy.sh (build + Ansible).
  container_image = "cr.yandex/${yandex_container_registry.app.id}/${var.container_image_name}:${var.container_image_tag}"
}