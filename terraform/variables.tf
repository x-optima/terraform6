# terraform/variables.tf
#
# Входные переменные root-модуля.
# Значения задаются в terraform.tfvars (не коммитится в Git).

# --- Общие параметры доступа к Yandex Cloud ---

# Идентификатор облака, в котором разворачивается инфраструктура.
variable "cloud_id" {
  type        = string
  description = "ID облака Yandex Cloud"
}

# Идентификатор каталога (folder), где будут создаваться ресурсы.
variable "folder_id" {
  type        = string
  description = "ID каталога Yandex Cloud"
}

# Зона доступности по умолчанию для виртуальной машины
# и других зональных ресурсов проекта.
variable "default_zone" {
  type        = string
  description = "Зона доступности по умолчанию"
}

# Путь к JSON-ключу сервисного аккаунта Terraform.
# Используется провайдером Yandex Cloud для аутентификации.
variable "service_account_key_file" {
  type        = string
  description = "Путь к JSON-ключу сервисного аккаунта Terraform"
}

# Общий префикс имён ресурсов проекта.
# Позволяет удобно группировать ресурсы и избегать хардкода имён.
variable "project_name" {
  type        = string
  description = "Префикс имен ресурсов проекта"
}

# --- Параметры доступа к виртуальной машине ---

# Публичный SSH-ключ, который будет передан в cloud-init
# и добавлен пользователю на виртуальной машине.
variable "ssh_public_key" {
  type        = string
  description = "Публичный SSH-ключ для cloud-init"
}

# Имя пользователя, создаваемого на ВМ через cloud-init.
variable "vm_user" {
  type        = string
  description = "Имя пользователя на ВМ"
  default     = "yc-user"
}

# Семейство образа для создания виртуальной машины.
# По умолчанию используется Ubuntu 22.04 LTS.
variable "vm_image_family" {
  type        = string
  description = "Семейство образа ВМ"
  default     = "ubuntu-2204-lts"
}

# --- Параметры базы данных MySQL ---

# Имя базы данных, используемой web-приложением.
variable "mysql_database_name" {
  type        = string
  description = "Имя базы данных приложения"
  default     = "webapp"
}

# Имя пользователя MySQL для подключения приложения к БД.
variable "mysql_user_name" {
  type        = string
  description = "Имя пользователя MySQL"
  default     = "app"
}

# Флаг высокой доступности MySQL.
# Может использоваться для выбора между single-host и HA-конфигурацией.
variable "mysql_ha" {
  type        = bool
  description = "Режим высокой доступности MySQL"
  default     = false
}

# --- Параметры контейнерного образа приложения ---

# Имя Docker-образа в Yandex Container Registry.
variable "container_image_name" {
  type        = string
  description = "Имя образа в Container Registry"
  default     = "web-app"
}

# Тег Docker-образа.
# Позволяет управлять версиями приложения без изменения Terraform-кода.
variable "container_image_tag" {
  type        = string
  description = "Тег образа в Container Registry"
  default     = "1.0.0"
}

# --- Параметры хранения пароля БД ---

# Флаг использования Yandex Lockbox для хранения пароля MySQL.
# Если true — пароль генерируется и хранится в Lockbox.
# Если false — используется значение mysql_user_password.
variable "use_lockbox" {
  type        = bool
  description = "Использовать Lockbox для хранения пароля БД"
  default     = true
}

# Ручной пароль для пользователя MySQL.
# Применяется только если отключено использование Lockbox.
variable "mysql_user_password" {
  type        = string
  description = "Пароль MySQL, если use_lockbox = false"
  default     = null
  sensitive   = true
}