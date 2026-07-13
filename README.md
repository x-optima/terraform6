# Итоговый проект модуля «Облачная инфраструктура. Terraform»

**Репозиторий:** https://github.com/x-optima/terraform6

---

## Содержание

1. [О проекте](#о-проекте)
2. [Архитектура](#архитектура)
3. [Структура репозитория](#структура-репозитория)
4. [Развёртывание](#развёртывание)
5. [Задания](#задания)
6. [Деплой: deploy.sh и Ansible](#деплой-deploysh-и-ansible)
7. [Инфраструктура Terraform](#инфраструктура-terraform)
8. [Приложение и БД](#приложение-и-бд)
9. [Lockbox](#lockbox)
10. [Remote State](#remote-state)
11. [Скриншоты](#скриншоты)
12. [Устранение неполадок](#устранение-неполадок)
13. [Безопасность](#безопасность)
14. [Уничтожение ресурсов](#уничтожение-ресурсов)
15. [Чек-лист](#чек-лист)
16. [Ссылки](#ссылки)

---

## О проекте

Web-приложение на **FastAPI** в Yandex Cloud: инфраструктура в Terraform, приложение в Docker-образе, Managed MySQL, пароль в Lockbox.

| Технология | Назначение |
|------------|------------|
| Terraform | VPC, ВМ, MySQL, Registry, Lockbox, remote state |
| cloud-init | Docker и SSH на ВМ |
| Docker | Мультистейдж-образ |
| Container Registry | Хранение образа |
| Ansible | Деплой контейнера на ВМ |
| Lockbox | Пароль БД |

Приложение (`app/main.py`) при запросе `GET /` записывает время и IP клиента в MySQL. Эндпоинты: `/health`, `/requests`. Доступ снаружи — по HTTP на порту **80** ВМ.

---

## Архитектура

```mermaid
flowchart TB
    subgraph Internet
        User[Пользователь]
        Dev[Разработчик]
    end

    subgraph YC["Yandex Cloud"]
        subgraph VPC["VPC"]
            VM[Web-ВМ Ubuntu 22.04]
            Container[web-app :5000]
            MySQL[(Managed MySQL)]
            VM --> Container
            Container --> MySQL
        end
        YCR[Container Registry]
        Lockbox[Lockbox]
        S3[Object Storage state]
        SG[SG 22/80/443]
    end

    User -->|"HTTP :80"| VM
    Dev -->|"deploy.sh"| YCR
    Dev -->|"Ansible SSH"| VM
    VM -->|"docker pull"| YCR
    TF[Terraform] --> YC
    TF --> S3
    TF --> Lockbox
```

### Порядок развёртывания

```text
1. terraform init && terraform apply
   → VPC, подсети, NAT, SG
   → Managed MySQL + Lockbox
   → Container Registry, ВМ (cloud-init ставит Docker)

2. ./scripts/deploy.sh
   → docker build + skopeo push в Registry
   → ansible-playbook: compose, pull, up на ВМ

3. curl http://<ip>/health
```

### Слои

```text
FastAPI + mysql-connector     ← приложение
Docker image + Compose        ← контейнер на ВМ
Ubuntu + cloud-init + Ansible ← виртуальная машина
VPC + SG + MySQL + Registry   ← инфраструктура
Terraform + remote state      ← управление
```

Настройка ВМ и деплой приложения разделены:

| | cloud-init | Ansible |
|---|------------|---------|
| Когда | Первый boot ВМ | После `terraform apply` |
| Действие | Docker, docker-compose, SSH | compose.yml, auth Registry, pull/up |
| Пароль БД | Не передаётся | Из Lockbox через `deploy.sh` |

---

## Структура репозитория

```text
terraform6/
├── app/                              # FastAPI + Dockerfile
│   ├── main.py
│   └── Dockerfile
├── terraform/                        # IaC
│   ├── network.tf, security.tf
│   ├── mysql.tf, vm.tf
│   ├── container_registry.tf, lockbox.tf
│   ├── providers.tf, variables.tf, outputs.tf
│   └── modules/
│       ├── vm/cloud-init.yaml.tftpl  # Docker на ВМ
│       ├── mysql_cluster/
│       └── mysql_db_user/
├── ansible/                          # деплой на ВМ
│   ├── playbooks/deploy.yml
│   └── roles/webapp/
├── scripts/
│   ├── deploy.sh                     # build + push + Ansible
│   └── setup-iam.sh                  # IAM при PermissionDenied
├── screenshots/                      # скриншоты
└── README.md
```

---

## Развёртывание

### Зависимости

Terraform >= 1.12, Yandex CLI (`yc`), Docker, Ansible. Для push образа — skopeo:

```bash
sudo apt install ansible skopeo
```

### 1. Переменные

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# cloud_id, folder_id, ssh_public_key
# backend.tfvars — см. раздел Remote State
```

Также нужны `~/.authorized_key.json` (SA для Terraform) и `~/.aws/credentials` (Object Storage).

### 2. IAM (при PermissionDenied)

```bash
./scripts/setup-iam.sh <folder_id> <terraform_sa_id>
```

Однократно, если у service account Terraform не хватает прав.

### 3. Инфраструктура

```bash
cd terraform
terraform init -backend-config=backend.tfvars
terraform plan
terraform apply
```

### 4. Деплой приложения

```bash
cd ..
./scripts/deploy.sh
```

### 5. Проверка

```bash
IP=$(cd terraform && terraform output -raw web_external_ip)

curl http://$IP/health
curl http://$IP/
curl http://$IP/requests
```

SSH: `ssh -i ~/.ssh/yandex ubuntu@$IP` → `docker ps`

> При прямом `curl` без reverse proxy нет заголовка `X-Real-IP` — в ответе `/` может быть подсказка вместо IP. Запись в MySQL при этом создаётся.

---

## Задания

| № | Требование | Где реализовано |
|---|------------|-----------------|
| **1** | VPC, SG (22/80/443), ВМ, MySQL, Registry, remote state | `terraform/network.tf`, `security.tf`, `mysql.tf`, `vm.tf`, `container_registry.tf`, `providers.tf` |
| **2** | Docker и Docker Compose через cloud-init | `modules/vm/cloud-init.yaml.tftpl` |
| **3** | Мультистейдж Dockerfile, образ в Registry | `app/Dockerfile`, `scripts/deploy.sh` |
| **4** | Web-приложение + Managed MySQL | `app/main.py`, Ansible → `DB_*` env |
| **5*** | Пароль БД в Lockbox | `terraform/lockbox.tf` |

---

## Деплой: deploy.sh и Ansible

После `terraform apply` — одна команда `scripts/deploy.sh`:

| Этап | Действие |
|------|----------|
| `load_deploy_vars()` | IP, образ, MySQL из `terraform output`; пароль — из Lockbox |
| `build_and_push()` | `docker build`, auth, `skopeo copy` в `cr.yandex` |
| `ansible_deploy()` | inventory + `ansible-playbook` |

```bash
./scripts/deploy.sh [vm_ip]
# SSH_KEY=~/.ssh/yandex  SSH_USER=ubuntu  VM_IP=<ip>
```

Для push используется **skopeo**: при переиспользовании слоёв `docker push` может падать с «Registry not found». Без skopeo скрипт выполнит обычный `docker push`.

### Ansible (роль webapp)

1. Установка Docker (если cloud-init не успел)
2. Auth в Registry через metadata SA ВМ
3. Шаблон `/opt/webapp/docker-compose.yml`
4. `docker-compose pull && up -d --force-recreate`
5. Healthcheck `GET /health`

### cloud-init

В `terraform/modules/vm/cloud-init.yaml.tftpl`:

- первая строка `#cloud-config` (обязательно);
- пакеты: `docker.io`, `docker-compose`, `python3`;
- пользователь с SSH-ключом;
- `systemctl enable/start docker`.

Пароль БД и образ в user-data не передаются — только через Ansible.

---

## Инфраструктура Terraform

### Сеть (`network.tf`)

| Ресурс | Назначение |
|--------|------------|
| `yandex_vpc_network` | VPC |
| `yandex_vpc_gateway` + route table | NAT для исходящего трафика |
| Подсеть `app` (`10.20.1.0/24`) | Web-ВМ |
| Подсети `mysql_a`, `mysql_b` | Managed MySQL (HA) |

### Security Groups (`security.tf`)

| SG | Порты | Назначение |
|----|-------|------------|
| `web` | 22, 80, 443 | ВМ |
| `mysql` | 3306 из подсети app | Кластер MySQL |

### MySQL (`mysql.tf`)

- `mysql_cluster` — кластер MySQL 8.0
- `mysql_db_user` — БД `webapp`, пользователь `app`
- Пароль через `local.mysql_password` (Lockbox или переменная)

### Container Registry (`container_registry.tf`)

- Registry для образа `web-app`
- SA ВМ с ролью `container-registry.images.puller`

### ВМ (`vm.tf` + `modules/vm`)

- Ubuntu 22.04, внешний IP, SG, SA
- cloud-init через `templatefile()`
- SSH: на образе YC пользователь **`ubuntu`**, не `yc-user`

### Модули

| Модуль | Создаёт |
|--------|---------|
| `vm` | Compute Instance + cloud-init |
| `mysql_cluster` | `yandex_mdb_mysql_cluster_v2` |
| `mysql_db_user` | БД и пользователь MySQL |

Секреты и идентификаторы — в `terraform.tfvars` и `backend.tfvars`, без хардкода в коде.

---

## Приложение и БД

### Эндпоинты

| URL | Описание |
|-----|----------|
| `GET /` | Запись времени и IP в таблицу `requests` |
| `GET /health` | `{"status":"ok"}` |
| `GET /requests` | Последние 50 записей (JSON) |

### Переменные окружения контейнера

| Переменная | Источник |
|------------|----------|
| `DB_HOST` | `terraform output mysql_host` |
| `DB_USER`, `DB_NAME` | Terraform |
| `DB_PASSWORD` | Lockbox → `deploy.sh` → Ansible |

Порт **80** на ВМ → **5000** в контейнере (Uvicorn).

### Dockerfile

Мультистейдж: stage `builder` (venv + pip) → stage `final` (минимальный runtime).

---

## Lockbox

```text
random_password → yandex_lockbox_secret_version (запись)
                → data.yandex_lockbox_secret_version_entry (чтение)
                → local.mysql_password
                → MySQL user + deploy.sh → Ansible → контейнер
```

В `terraform.tfvars`: `use_lockbox = true`.

Отладка без Lockbox:

```hcl
use_lockbox         = false
mysql_user_password = "your-password"
```

---

## Remote State

State в Yandex Object Storage. В `providers.tf`:

```hcl
terraform {
  backend "s3" {}
}
```

Локальный файл `terraform/backend.tfvars` (не коммитится):

```hcl
bucket       = "your-unique-tfstate-bucket-name"
key          = "terraform6/terraform.tfstate"
region       = "ru-central1"
use_lockfile = true

endpoints = {
  s3 = "https://storage.yandexcloud.net"
}

skip_region_validation      = true
skip_credentials_validation = true
skip_requesting_account_id  = true
skip_s3_checksum            = true
```

Доступ к бакету — статические ключи в `~/.aws/credentials`.

---

## Скриншоты

Каталог `screenshots/`:

1. Успешный `terraform apply`
2. Container Registry с образом `web-app:1.0.0`
3. Managed MySQL кластер
4. Lockbox с секретом
5. `./scripts/deploy.sh` — PLAY RECAP `ok=11`
6. `curl http://<ip>/health`
7. `docker ps` на ВМ

---

## Устранение неполадок

| Проблема | Решение |
|----------|---------|
| `PermissionDenied` при apply | `./scripts/setup-iam.sh` |
| `docker push`: Registry not found | Установить skopeo |
| cloud-init не сработал | Первая строка шаблона — `#cloud-config` |
| SSH denied как `yc-user` | Подключение как `ubuntu@<ip>`, ключ `~/.ssh/yandex` |
| Контейнер не стартует | Повторить `./scripts/deploy.sh` |
| IP в ответе `/` — подсказка | Нормально без `X-Real-IP`; проверить `/health` |
| `destroy`: Registry not empty | Удалить образы через `yc`, затем `destroy` |
| Зависший state lock | `terraform force-unlock <LOCK_ID>` |
| Секреты Lockbox после destroy | Бэкапы MySQL ~7 дней |

Проверка cloud-init на ВМ:

```bash
sudo cloud-init status
sudo cat /var/log/cloud-init-output.log
```

---

## Безопасность

**Не коммитить** в Git:

- `terraform/terraform.tfvars`, `terraform/backend.tfvars`
- `ansible/inventory/hosts.yml` (генерируется `deploy.sh`)
- `*.tfstate`, `~/.authorized_key.json`

В репозитории — только `terraform.tfvars.example`. Пароль БД в cloud-init user-data не передаётся.

Перед push:

```bash
git status
```

---

## Уничтожение ресурсов

```bash
cd terraform
REGISTRY_ID=$(terraform output -raw container_registry_id)
yc container image list --registry-id "$REGISTRY_ID" --format json \
  | python3 -c "import json,sys; [print(i['id']) for i in json.load(sys.stdin)]" \
  | xargs -r yc container image delete
terraform destroy
```

При зависшем lock перед `destroy`:

```bash
terraform force-unlock <LOCK_ID>
```

---

## Чек-лист

- [x] Terraform: VPC, SG (22/80/443), ВМ, MySQL, Registry
- [x] Remote state в Object Storage + `use_lockfile`
- [x] Переменные без хардкода
- [x] cloud-init: Docker + docker-compose
- [x] Dockerfile multistage + push в Registry
- [x] FastAPI + Managed MySQL
- [x] Lockbox (5*)
- [x] `deploy.sh` + Ansible
- [x] README.md

---

## Ссылки

**Yandex Cloud:** [VPC](https://yandex.cloud/ru/docs/vpc/) · [Compute](https://yandex.cloud/ru/docs/compute/) · [Managed MySQL](https://yandex.cloud/ru/docs/managed-mysql/) · [Container Registry](https://yandex.cloud/ru/docs/container-registry/) · [Lockbox](https://yandex.cloud/ru/docs/lockbox/) · [Object Storage](https://yandex.cloud/ru/docs/storage/)

**Terraform:** [Документация](https://developer.hashicorp.com/terraform/docs) · [Yandex Provider](https://terraform-provider.yandexcloud.net/)

**Docker:** [Dockerfile](https://docs.docker.com/reference/dockerfile/) · [Multi-stage builds](https://docs.docker.com/build/building/multi-stage/)

**Прочее:** [cloud-init](https://cloudinit.readthedocs.io/) · [Ansible](https://docs.ansible.com/) · [FastAPI](https://fastapi.tiangolo.com/)
