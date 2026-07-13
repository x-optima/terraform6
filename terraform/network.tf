# terraform/network.tf
#
# Сетевая инфраструктура проекта (задание 1):
# VPC, NAT Gateway, подсети для ВМ и Managed MySQL.

# Основная VPC-сеть проекта.
# В этой сети размещаются все ресурсы: web-ВМ и подсети Managed MySQL.
resource "yandex_vpc_network" "main" {
  name = "${var.project_name}-network"
}

# NAT Gateway для исходящего доступа в интернет из приватной подсети приложения.
# Используется web-ВМ для установки пакетов, скачивания контейнеров
# и доступа к внешним сервисам.
resource "yandex_vpc_gateway" "nat_gateway" {
  name = "${var.project_name}-nat"

  shared_egress_gateway {}
}

# Таблица маршрутизации для app subnet.
# Направляет весь исходящий трафик (0.0.0.0/0) через NAT Gateway.
resource "yandex_vpc_route_table" "app_rt" {
  name       = "${var.project_name}-app-rt"
  network_id = yandex_vpc_network.main.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.nat_gateway.id
  }
}

# Подсеть приложения, в которой размещается web-виртуальная машина.
# Для этой подсети подключена route table с выходом через NAT Gateway.
resource "yandex_vpc_subnet" "app" {
  name           = "${var.project_name}-app-${var.default_zone}"
  zone           = var.default_zone
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = [local.app_subnet_cidr]
  route_table_id = yandex_vpc_route_table.app_rt.id
}

# Первая подсеть для Managed MySQL в основной зоне.
# Используется кластером БД для размещения хоста/узла в зоне default_zone.
resource "yandex_vpc_subnet" "mysql_a" {
  name           = "${var.project_name}-mysql-${var.default_zone}"
  zone           = var.default_zone
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = [local.db_subnet_cidr]
}

# Вторая подсеть для Managed MySQL во второй зоне доступности.
# Нужна для multi-zone конфигурации или совместимости с размещением
# управляемого кластера БД в нескольких зонах.
resource "yandex_vpc_subnet" "mysql_b" {
  name           = "${var.project_name}-mysql-ru-central1-b"
  zone           = "ru-central1-b" # Вторая зона для HA-кластера MySQL
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = [local.db_subnet_b_cidr]
}