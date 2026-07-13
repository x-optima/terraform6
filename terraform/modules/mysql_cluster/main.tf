# terraform/modules/mysql_cluster/main.tf
#
# Модуль Managed MySQL кластера (задание 1).
# Поддерживает single-host и HA (два хоста в разных зонах).

terraform {
  required_providers {
    yandex = {
      source = "yandex-cloud/yandex"
    }
  }
}

locals {
  # Формируем итоговый набор хостов для кластера MySQL.
  # Если включён режим HA, берём первые два хоста из var.hosts
  # и преобразуем список в map с ключами host-1 / host-2.
  # Если HA отключён, используем только первый хост.
  mysql_hosts = var.ha ? {
    for idx, host in slice(var.hosts, 0, 2) :
    "host-${idx + 1}" => host
    } : {
    "host-1" = var.hosts[0]
  }
}

# Managed MySQL cluster v2.
# Создаёт кластер БД в сети проекта с указанными параметрами ресурсов,
# списком хостов и назначенными security groups.
resource "yandex_mdb_mysql_cluster_v2" "this" {
  name               = var.name
  network_id         = var.network_id
  environment        = "PRESTABLE" # Учебное окружение (дешевле PRODUCTION)
  version            = var.mysql_version
  security_group_ids = var.security_group_ids

  # Конфигурация хостов кластера.
  # Список подготавливается в locals и затем преобразуется
  # в map, ожидаемый ресурсом yandex_mdb_mysql_cluster_v2.
  hosts = {
    for key, host in local.mysql_hosts : key => {
      zone             = host.zone
      subnet_id        = host.subnet_id
      assign_public_ip = false # БД доступна только внутри VPC
    }
  }

  # Вычислительные и дисковые ресурсы кластера.
  resources {
    resource_preset_id = var.resource_preset_id
    disk_type_id       = "network-ssd"
    disk_size          = var.disk_size
  }

  # deletion_protection = false — чтобы terraform destroy проходил без блокировок.
  deletion_protection = false
}