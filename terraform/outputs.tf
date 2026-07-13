# terraform/outputs.tf
#
# Выходные значения после terraform apply.
# Используются для проверки деплоя, сборки образа и документации.

# Внешний IP-адрес web-виртуальной машины.
# Используется для SSH-подключения и проверки доступности приложения.
output "web_external_ip" {
  description = "Внешний IP веб-сервера"
  value       = module.web_vm.external_ip
}

# FQDN кластера Managed MySQL.
# Нужен приложению для подключения к базе данных.
output "mysql_host" {
  description = "FQDN Managed MySQL"
  value       = module.mysql_cluster.mysql_host
}

# Имя созданной базы данных.
# Полезно для проверки параметров приложения и документации.
output "mysql_database" {
  description = "Имя базы данных"
  value       = module.mysql_db_user.database_name
}

# Имя пользователя базы данных,
# созданного для работы web-приложения.
output "mysql_user" {
  description = "Пользователь базы данных"
  value       = module.mysql_db_user.user_name
}

# Идентификатор Container Registry,
# который используется в скрипте сборки и публикации образа.
output "container_registry_id" {
  description = "ID Container Registry"
  value       = yandex_container_registry.app.id
}

# Полное имя контейнерного образа в формате,
# удобном для docker push / docker pull.
output "container_image" {
  description = "Полное имя образа для push/pull"
  value       = local.container_image
}

# Идентификатор секрета в Lockbox.
# Возвращается только если включено использование Lockbox,
# иначе output будет равен null.
output "lockbox_secret_id" {
  description = "ID секрета Lockbox с паролем БД"
  value       = var.use_lockbox ? yandex_lockbox_secret.mysql[0].id : null
}

# Готовый URL приложения по внешнему IP web-машины.
# Удобен для быстрого перехода и проверки после terraform apply.
output "app_url" {
  description = "URL приложения"
  value       = "http://${module.web_vm.external_ip}/"
}