# terraform/security.tf
#
# Security Groups (задание 1): порты 22, 80, 443 для ВМ;
# порт 3306 для MySQL — только из подсети приложения.

# Security Group для web-виртуальной машины.
# Разрешает внешний доступ к SSH, HTTP и HTTPS,
# а также исходящий трафик для установки пакетов,
# docker pull, доступа к Registry и внешним сервисам.
resource "yandex_vpc_security_group" "web" {
  name       = "${var.project_name}-web-sg"
  network_id = yandex_vpc_network.main.id
  folder_id  = var.folder_id

  # Доступ по SSH для администрирования ВМ.
  # Порт открыт с любого адреса; в production ограничить доверенными IP.
  ingress {
    description    = "SSH"
    protocol       = "TCP"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 22
  }

  # Порт HTTP для доступа к web-приложению по внешнему IP.
  ingress {
    description    = "HTTP"
    protocol       = "TCP"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 80
  }

  # Порт HTTPS открыт под возможное расширение проекта:
  # подключение TLS, reverse proxy или доменного имени.
  ingress {
    description    = "HTTPS"
    protocol       = "TCP"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 443
  }

  # Исходящий трафик разрешён полностью.
  # Это нужно для:
  # - установки Docker и системных пакетов через cloud-init,
  # - доступа к Container Registry,
  # - работы приложения с внешними сервисами при необходимости.
  egress {
    description    = "All outgoing traffic"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}

# Security Group для Managed MySQL.
# Входящие подключения к БД разрешены только из подсети приложения,
# где размещается web-виртуальная машина.
resource "yandex_vpc_security_group" "mysql" {
  name       = "${var.project_name}-mysql-sg"
  network_id = yandex_vpc_network.main.id
  folder_id  = var.folder_id

  # Разрешаем подключение к MySQL только с app subnet,
  # чтобы БД не была доступна напрямую из интернета.
  ingress {
    description    = "MySQL from app subnet"
    protocol       = "TCP"
    v4_cidr_blocks = [local.app_subnet_cidr]
    port           = 3306
  }

  # Исходящий трафик для Managed MySQL.
  egress {
    description    = "All outgoing traffic"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}