# terraform/mysql.tf
#
# Managed MySQL (задание 1 и 4):
# кластер, база данных и пользователь для web-приложения.

# Модуль Managed MySQL кластера.
# Создаёт сам кластер БД, размещённый в сети проекта
# и защищённый отдельной security group для MySQL.
module "mysql_cluster" {
  source = "./modules/mysql_cluster"

  # Имя кластера MySQL.
  name = "${var.project_name}-mysql"

  # Кластер подключается к общей VPC проекта.
  network_id = yandex_vpc_network.main.id

  # Флаг высокой доступности.
  # Управляет режимом single-host / multi-host в модуле.
  ha = var.mysql_ha

  # Security Group ограничивает доступ к MySQL только из app subnet.
  security_group_ids = [yandex_vpc_security_group.mysql.id]

  # Список хостов кластера по зонам доступности.
  # Даже если HA отключён, структура заранее подготовлена
  # под multi-zone размещение.
  hosts = [
    {
      zone      = var.default_zone
      subnet_id = yandex_vpc_subnet.mysql_a.id
    },
    {
      zone      = "ru-central1-b"
      subnet_id = yandex_vpc_subnet.mysql_b.id
    },
  ]
}

# Модуль создания базы данных и пользователя приложения.
# Выделен отдельно, чтобы логически разделить:
# - инфраструктуру кластера,
# - прикладные сущности БД (database + user).
module "mysql_db_user" {
  source = "./modules/mysql_db_user"

  # Используем ID уже созданного кластера Managed MySQL.
  cluster_id = module.mysql_cluster.cluster_id

  # Имя базы данных приложения.
  database_name = var.mysql_database_name

  # Имя пользователя приложения для подключения к БД.
  user_name = var.mysql_user_name

  # Пароль пользователя.
  # Берётся либо из Lockbox, либо из переменной,
  # в зависимости от конфигурации проекта.
  user_password = local.mysql_password
}