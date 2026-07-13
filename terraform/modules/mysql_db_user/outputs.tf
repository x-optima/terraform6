# terraform/modules/mysql_db_user/outputs.tf
#
# Имена созданных сущностей БД.

# Имя созданной базы данных.
output "database_name" {
  description = "Имя БД приложения"
  value       = yandex_mdb_mysql_database_v2.this.name
}

# Имя созданного пользователя MySQL.
output "user_name" {
  description = "Пользователь для подключения приложения"
  value       = yandex_mdb_mysql_user.this.name
}