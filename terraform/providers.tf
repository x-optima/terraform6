# terraform/providers.tf
#
# Версии Terraform и провайдеров, backend S3 (Object Storage),
# конфигурация провайдера Yandex Cloud.

terraform {
  # Минимальная версия Terraform для проекта.
  # Это позволяет зафиксировать ожидаемое поведение языка,
  # провайдеров и backend-конфигурации.
  required_version = ">= 1.12.0"

  required_providers {
    # Основной провайдер для управления ресурсами Yandex Cloud:
    # VPC, VM, Managed MySQL, Lockbox, Container Registry и др.
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "0.213.0"
    }

    # Провайдер random используется для генерации служебных значений,
    # например пароля пользователя БД для хранения в Lockbox.
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }

  # Backend S3 используется для хранения Terraform state
  # в Yandex Object Storage.
  # Параметры backend передаются отдельно через backend.tfvars,
  # чтобы не хранить чувствительные значения в коде.
  backend "s3" {}
}

# Конфигурация провайдера Yandex Cloud.
# Значения берутся из переменных, что позволяет избежать хардкода
# и использовать один и тот же код в разных окружениях.
provider "yandex" {
  # Идентификатор облака Yandex Cloud.
  cloud_id = var.cloud_id

  # Идентификатор каталога, в котором создаются ресурсы проекта.
  folder_id = var.folder_id

  # Зона доступности по умолчанию для региональных ресурсов,
  # если она не переопределена в конкретных модулях или ресурсах.
  zone = var.default_zone

  # Путь к JSON-ключу service account.
  # pathexpand() нужен для корректной обработки путей вида ~/...
  service_account_key_file = pathexpand(var.service_account_key_file)
}