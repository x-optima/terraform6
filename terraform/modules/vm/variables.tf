# terraform/modules/vm/variables.tf
#
# Входные параметры модуля виртуальной машины.
# Все значения передаются из root-модуля (terraform/vm.tf).

# Имя виртуальной машины, которое будет видно в Yandex Cloud Console.
variable "vm_name" {
  type        = string
  description = "Имя виртуальной машины"
}

# Тип платформы ВМ.
# Значение standard-v3 подходит для типовых web-ВМ.
variable "platform_id" {
  type        = string
  description = "Платформа ВМ"
  default     = "standard-v3"
}

# Зона доступности, в которой будет создана виртуальная машина.
variable "zone" {
  type        = string
  description = "Зона доступности ВМ"
}

# Семейство образа операционной системы.
# Используется data source, чтобы получить актуальный image_id по family.
variable "image_family" {
  type        = string
  description = "Семейство образа ВМ"
}

# Количество виртуальных CPU для ВМ.
variable "cores" {
  type        = number
  description = "Количество vCPU"
  default     = 2
}

# Объём оперативной памяти виртуальной машины в ГБ.
variable "memory" {
  type        = number
  description = "Объём RAM в ГБ"
  default     = 2
}

# Гарантированная доля CPU.
# Для небольших ВМ часто достаточно 20%.
variable "core_fraction" {
  type        = number
  description = "Гарантированная доля CPU"
  default     = 20
}

# Размер загрузочного диска ВМ в гигабайтах.
variable "disk_size" {
  type        = number
  description = "Размер загрузочного диска в ГБ"
  default     = 10
}

# Идентификатор подсети, в которую будет подключена ВМ.
variable "subnet_id" {
  type        = string
  description = "ID подсети для ВМ"
}

# Нужно ли назначать ВМ публичный IP-адрес через NAT.
# Для web-сервера обычно true.
variable "nat" {
  type        = bool
  description = "Назначить ли внешний IP"
  default     = true
}

# Список security groups, которые будут назначены ВМ.
variable "security_group_ids" {
  type        = list(string)
  description = "Список security groups для ВМ"
  default     = []
}

# ID сервисного аккаунта, от имени которого работает ВМ.
# Нужен, например, для доступа к Container Registry.
variable "service_account_id" {
  type        = string
  description = "ID service account для ВМ"
}

# Дополнительные metadata ВМ.
# Сюда могут передаваться ssh-keys и другие параметры.
variable "metadata" {
  type        = map(string)
  description = "Дополнительные metadata для ВМ"
  default     = {}
}

# Набор labels для удобной группировки и фильтрации ресурсов.
variable "labels" {
  type        = map(string)
  description = "Labels виртуальной машины"
  default     = {}
}

# Имя пользователя, который будет создан на ВМ через cloud-init.
# Используется также для SSH-подключения.
variable "vm_user" {
  type        = string
  description = "Пользователь для SSH-доступа к ВМ"
}

# Публичный SSH-ключ, который будет добавлен пользователю ВМ
# в authorized_keys через cloud-init.
variable "ssh_public_key" {
  type        = string
  description = "Публичный SSH-ключ для пользователя ВМ"
  sensitive   = true
}