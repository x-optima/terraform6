# terraform/modules/mysql_cluster/outputs.tf
#
# Идентификатор кластера и FQDN для подключения приложения.

# Идентификатор Managed MySQL кластера.
# Используется в других модулях и ресурсах, например
# при создании базы данных и пользователя.
output "cluster_id" {
  description = "ID кластера Managed MySQL"
  value       = yandex_mdb_mysql_cluster_v2.this.id
}

# Имя кластера MySQL.
output "cluster_name" {
  description = "Имя кластера в консоли YC"
  value       = yandex_mdb_mysql_cluster_v2.this.name
}

# FQDN первого хоста кластера MySQL.
output "mysql_host" {
  description = "Хост для подключения приложения (DB_HOST)"
  value       = values(yandex_mdb_mysql_cluster_v2.this.hosts)[0].fqdn
}