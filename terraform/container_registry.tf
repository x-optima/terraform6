# terraform/container_registry.tf
#
# Container Registry и service account для ВМ.
# Образ собирается локально (scripts/deploy.sh),
# на ВМ скачивается при деплое через Ansible (docker-compose pull).

# Container Registry для хранения Docker-образов приложения.
# После сборки образ публикуется сюда, а затем web-ВМ
# скачивает его при деплое через Docker Compose.
resource "yandex_container_registry" "app" {
  name      = "${var.project_name}-registry" # Имя реестра в консоли YC
  folder_id = var.folder_id                  # Каталог, где создаётся реестр
}

# Отдельный service account для виртуальной машины.
# Используется для выдачи минимально необходимых прав
# на скачивание образов из Container Registry.
resource "yandex_iam_service_account" "vm" {
  name      = "${var.project_name}-vm-sa"
  folder_id = var.folder_id
}

# Права на pull образов из конкретного реестра для service account ВМ.
# IAM: разрешаем ВМ (через SA) скачивать образы только из этого реестра.
resource "yandex_container_registry_iam_binding" "vm_puller" {
  registry_id = yandex_container_registry.app.id
  role        = "container-registry.images.puller" # Минимальная роль для docker pull

  members = [
    "serviceAccount:${yandex_iam_service_account.vm.id}",
  ]
}