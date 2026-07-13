# terraform/modules/mysql_db_user/variables.tf
#
# Параметры БД и пользователя приложения.

# Идентификатор Managed MySQL кластера,
# в котором будут созданы база данных и пользователь.
variable "cluster_id" {
  type = string
}

# Имя базы данных приложения.
variable "database_name" {
  type = string
}

# Имя пользователя MySQL для подключения приложения к БД.
variable "user_name" {
  type = string
}

# Пароль пользователя MySQL.
# Помечен как sensitive, чтобы уменьшить риск
# случайного отображения в выводе Terraform.
variable "user_password" {
  type      = string
  sensitive = true
}