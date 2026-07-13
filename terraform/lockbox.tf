# terraform/lockbox.tf
#
# Задание 5*: управление паролем БД через Yandex Lockbox.
# Поток данных:
#   1. random_password — генерирует пароль
#   2. yandex_lockbox_secret_version — сохраняет в Lockbox
#   3. data source — читает пароль обратно в Terraform
#   4. local.mysql_password — используется для MySQL user и Ansible (deploy.sh)

# Генерация пароля для пользователя MySQL.
# Ресурс создаётся только если включено использование Lockbox.
resource "random_password" "mysql" {
  count = var.use_lockbox ? 1 : 0

  # Длина 16 символов; special = false — без экранирования в Ansible extra-vars.
  length  = 16
  special = false
}

# Секрет в Yandex Lockbox для хранения пароля БД.
# Создаётся только при включённом use_lockbox.
resource "yandex_lockbox_secret" "mysql" {
  count = var.use_lockbox ? 1 : 0

  name      = "${var.project_name}-mysql-password"
  folder_id = var.folder_id
}

# Версия секрета, содержащая фактическое значение пароля.
# Пароль записывается в payload с ключом "password".
resource "yandex_lockbox_secret_version" "mysql" {
  count = var.use_lockbox ? 1 : 0

  secret_id = yandex_lockbox_secret.mysql[0].id

  entries {
    key        = "password"
    text_value = random_password.mysql[0].result
  }
}

# Чтение актуальной версии секрета из Lockbox.
# depends_on гарантирует, что версия уже записана до чтения.
data "yandex_lockbox_secret_version" "mysql" {
  count     = var.use_lockbox ? 1 : 0
  secret_id = yandex_lockbox_secret.mysql[0].id

  depends_on = [yandex_lockbox_secret_version.mysql]
}

# Извлечение пароля БД из Lockbox для использования в Terraform.
# text_value попадает в local.mysql_password (см. locals.tf).
data "yandex_lockbox_secret_version_entry" "mysql_password" {
  count      = var.use_lockbox ? 1 : 0
  secret_id  = yandex_lockbox_secret.mysql[0].id
  version_id = data.yandex_lockbox_secret_version.mysql[0].id
  key        = "password" # Ключ должен совпадать с entries в secret_version

  depends_on = [yandex_lockbox_secret_version.mysql]
}
