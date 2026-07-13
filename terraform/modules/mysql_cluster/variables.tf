# terraform/modules/mysql_cluster/variables.tf
#
# Параметры Managed MySQL кластера.

# Имя Managed MySQL кластера.
variable "name" {
  type = string
}

# Идентификатор VPC-сети, в которой будет размещён кластер.
variable "network_id" {
  type = string
}

# Флаг высокой доступности.
# Если true, модуль использует два хоста из списка var.hosts.
# Если false, создаётся только один хост.
variable "ha" {
  type    = bool
  default = false
}

# Список хостов кластера с указанием зоны и подсети.
# Для HA-режима ожидается минимум два элемента.
variable "hosts" {
  type = list(object({
    zone      = string
    subnet_id = string
  }))
}

# Версия MySQL для Managed Database.
variable "mysql_version" {
  type    = string
  default = "8.0"
}

# Тип вычислительного пресета для кластера.
# Определяет объём CPU/RAM для хоста MySQL.
variable "resource_preset_id" {
  type    = string
  default = "s2.micro"
}

# Размер диска кластера в гигабайтах.
variable "disk_size" {
  type    = number
  default = 10
}

# Список security groups, применяемых к кластеру MySQL.
# Используется для ограничения доступа к БД по сети.
variable "security_group_ids" {
  type    = list(string)
  default = []
}