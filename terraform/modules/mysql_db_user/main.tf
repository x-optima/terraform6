# terraform/modules/mysql_db_user/main.tf
#
# Создание базы данных и пользователя в Managed MySQL (задание 4).

terraform {
  required_providers {
    yandex = {
      source = "yandex-cloud/yandex"
    }
  }
}

# Создание базы данных внутри уже существующего Managed MySQL кластера.
# База используется web-приложением для хранения данных.
resource "yandex_mdb_mysql_database_v2" "this" {
  cluster_id = var.cluster_id
  name       = var.database_name
}

# Создание пользователя MySQL для приложения.
# Пользователю назначаются права на созданную базу данных.
resource "yandex_mdb_mysql_user" "this" {
  cluster_id = var.cluster_id
  name       = var.user_name
  password   = var.user_password

  # Для приложения выдан полный набор прав на целевую БД.
  permission {
    database_name = yandex_mdb_mysql_database_v2.this.name
    roles         = ["ALL"]
  }
}