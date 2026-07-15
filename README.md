# Итоговый проект модуля «Облачная инфраструктура. Terraform»

**Репозиторий:** https://github.com/x-optima/terraform6

---

## Содержание

1. [О проекте](#о-проекте)
2. [Архитектура](#архитектура)
3. [Структура репозитория](#структура-репозитория)
4. [Как развернуть проект](#как-развернуть-проект)
5. [Задания](#задания)
6. [deploy.sh и Ansible](#deploysh-и-ansible)
7. [Инфраструктура Terraform](#инфраструктура-terraform)
8. [Приложение и БД](#приложение-и-бд)
9. [Lockbox](#lockbox)
10. [Remote State](#remote-state)
11. [Скриншоты](#скриншоты)
12. [Если что-то пошло не так](#если-что-то-пошло-не-так)
13. [Секреты и Git](#секреты-и-git)
14. [Как удалить ресурсы](#как-удалить-ресурсы)
15. [Чек-лист](#чек-лист)
16. [Ссылки](#ссылки)

---

## О проекте

Web-приложение на **FastAPI** в Yandex Cloud. Инфраструктура описана в Terraform, приложение работает в Docker-контейнере на ВМ, данные сохраняются в Managed MySQL, пароль БД хранится в Lockbox.

| Технология | Назначение |
|------------|------------|
| Terraform | Сеть, ВМ, MySQL, Registry, Lockbox, remote state |
| cloud-init | Установка Docker и SSH при первом запуске ВМ |
| Docker | Мультистейдж-образ приложения |
| Container Registry | Хранение образа |
| Ansible | Развёртывание compose и запуск контейнера |
| Lockbox | Хранение пароля MySQL |

Приложение (`app/main.py`) при запросе `GET /` записывает в таблицу `requests` время и IP клиента. Дополнительно доступны `/health` и `/requests`. Снаружи сервис слушает порт **80** на ВМ.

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

Проект разворачивается одной командой:

```text
./scripts/deploy.sh
  → terraform init + apply
  → ожидание SSH на ВМ
  → сборка образа и публикация в Registry
  → запуск контейнера на ВМ через Ansible
  → curl http://<ip>/health
```

### Почему cloud-init и Ansible разделены

| | cloud-init | Ansible |
|---|------------|---------|
| Когда | Первый boot ВМ | После `terraform apply`, из `deploy.sh` |
| Что делает | Docker, docker-compose, SSH | compose.yml, авторизация в Registry, pull/up |
| Пароль БД | В user-data не передаётся | Читается из Lockbox |

Так безопаснее: cloud-init готовит ВМ (Docker), а приложение и секреты настраиваются отдельно через Ansible.

```text
FastAPI + mysql-connector     ← приложение
Docker image + Compose        ← контейнер на ВМ
Ubuntu + cloud-init + Ansible ← виртуальная машина
VPC + SG + MySQL + Registry   ← инфраструктура
Terraform + remote state      ← управление
```

---

## Структура репозитория

```text
terraform6/
├── app/                              # FastAPI + Dockerfile
│   ├── main.py
│   └── Dockerfile
├── terraform/                        # инфраструктура
│   ├── network.tf, security.tf
│   ├── mysql.tf, vm.tf
│   ├── container_registry.tf, lockbox.tf
│   ├── providers.tf, variables.tf, outputs.tf
│   └── modules/
│       ├── vm/cloud-init.yaml.tftpl
│       ├── mysql_cluster/
│       └── mysql_db_user/
├── ansible/
│   ├── playbooks/deploy.yml
│   └── roles/webapp/
├── scripts/
│   ├── deploy.sh                     # полное развёртывание
│   ├── destroy.sh                    # удаление ресурсов
│   └── setup-iam.sh                  # роли SA при PermissionDenied
├── screenshots/
└── README.md
```

---

## Как развернуть проект

### Что нужно установить

Terraform >= 1.12, Yandex CLI (`yc`), Docker, Ansible. Для надёжной публикации образа рекомендуется skopeo:

```bash
sudo apt install ansible skopeo
```

### 1. Конфигурация

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# заполнить: cloud_id, folder_id, ssh_public_key
# создать backend.tfvars — см. раздел Remote State
```

Также потребуются:

- `~/.authorized_key.json` — ключ service account для Terraform;
- `~/.aws/credentials` — доступ к бакету со state.

### 2. Если apply завершается с PermissionDenied

```bash
./scripts/setup-iam.sh <folder_id> <terraform_sa_id>
```

Команда выполняется один раз, если у service account Terraform недостаточно прав.

### 3. Запуск

```bash
cd ~/netology/terraform6
./scripts/deploy.sh
```

Первый запуск, особенно при `mysql_ha = true`, может занять 10–20 минут.

Если инфраструктура уже создана и нужно только пересобрать и развернуть приложение:

```bash
SKIP_TF=1 ./scripts/deploy.sh
# или с явным IP
./scripts/deploy.sh <vm_ip>
```

### 4. Проверка

```bash
IP=$(cd terraform && terraform output -raw web_external_ip)

curl http://$IP/health
curl http://$IP/
curl http://$IP/requests
```

Подключение к ВМ:

```bash
ssh -i ~/.ssh/yandex ubuntu@$IP
docker ps
```

На образе Ubuntu в Yandex Cloud SSH-пользователь обычно **`ubuntu`**, а не `yc-user`.

Пояснение по `GET /`: без reverse proxy заголовок `X-Real-IP` отсутствует, поэтому вместо IP может отображаться подсказка. На работу с БД это не влияет — запись создаётся. Для проверки удобнее `/health` и `/requests`.

---

## Задания

| № | Требование | Реализация |
|---|------------|------------|
| **1** | VPC, SG (22/80/443), ВМ, MySQL, Registry, remote state | `terraform/network.tf`, `security.tf`, `mysql.tf`, `vm.tf`, `container_registry.tf`, `providers.tf` |
| **2** | Docker и Compose через cloud-init | `modules/vm/cloud-init.yaml.tftpl` |
| **3** | Мультистейдж Dockerfile, образ в Registry | `app/Dockerfile`, `scripts/deploy.sh` |
| **4** | Web-приложение + Managed MySQL | `app/main.py`, Ansible → `DB_*` |
| **5*** | Пароль БД в Lockbox | `terraform/lockbox.tf` |

---

## deploy.sh и Ansible

`scripts/deploy.sh` — единая точка входа для полного цикла:

| Шаг | Действие |
|-----|----------|
| Terraform | `init` и `apply -auto-approve` |
| SSH | Ожидание доступности ВМ |
| Outputs / Lockbox | IP, образ, параметры БД и пароль |
| Build & push | Сборка образа и публикация в `cr.yandex` |
| Ansible | Inventory и запуск контейнера |

```bash
./scripts/deploy.sh              # полный цикл
SKIP_TF=1 ./scripts/deploy.sh   # только приложение
./scripts/deploy.sh <vm_ip>
# при необходимости: SSH_KEY=~/.ssh/yandex  SSH_USER=ubuntu
```

**Зачем skopeo.** Обычный `docker push` в Yandex Container Registry иногда завершается ошибкой `Registry not found` (часто из-за переиспользования слоёв). `skopeo copy` позволяет обойти эту ошибку. Без skopeo скрипт использует `docker push`.

### Роль Ansible

1. Устанавливает Docker, если cloud-init ещё не завершил настройку.
2. Авторизуется в Registry через metadata service account ВМ.
3. Размещает `/opt/webapp/docker-compose.yml`.
4. Выполняет `pull` и `up -d --force-recreate`.
5. Проверяет `/health`.

### cloud-init

В `cloud-init.yaml.tftpl`:

- первая строка — строго `#cloud-config`;
- пакеты: `docker.io`, `docker-compose`, `python3`;
- пользователь с SSH-ключом;
- Docker включён в автозапуск.

Пароль БД и имя образа в user-data не передаются.

---

## Инфраструктура Terraform

### Сеть

VPC, NAT для исходящего трафика, подсеть приложения `10.20.1.0/24` и две подсети для Managed MySQL (режим HA).

### Security Groups

- **web** — порты 22, 80, 443 снаружи;
- **mysql** — порт 3306 только из подсети приложения.

### MySQL

Кластер 8.0, БД `webapp`, пользователь `app`. Пароль берётся из Lockbox (или из переменной, если Lockbox отключён).

### Container Registry

Реестр для образа `web-app` и service account ВМ с ролью `container-registry.images.puller`.

### ВМ

Ubuntu 22.04, внешний IP, security group, service account, cloud-init через `templatefile()`.

Модули: `vm`, `mysql_cluster`, `mysql_db_user`. Идентификаторы и секреты вынесены в `terraform.tfvars` и `backend.tfvars`.

---

## Приложение и БД

| URL | Описание |
|-----|----------|
| `GET /` | Запись визита в таблицу `requests` |
| `GET /health` | Ответ `{"status":"ok"}` |
| `GET /requests` | Последние 50 записей |

Переменные окружения контейнера:

| Переменная | Источник |
|------------|----------|
| `DB_HOST` | `terraform output mysql_host` |
| `DB_USER`, `DB_NAME` | Terraform |
| `DB_PASSWORD` | Lockbox → `deploy.sh` → Ansible |

Снаружи порт **80**, внутри контейнера Uvicorn слушает **5000**.

Dockerfile — мультистейдж: stage `builder` устанавливает зависимости, stage `final` — минимальный runtime.

---

## Lockbox

```text
random_password
  → версия секрета в Lockbox
  → чтение обратно в Terraform
  → пароль пользователя MySQL
  → передача пароля в контейнер через deploy.sh / Ansible
```

В `terraform.tfvars`:

```hcl
use_lockbox = true
```

Для отладки без Lockbox:

```hcl
use_lockbox         = false
mysql_user_password = "your-password"
```

После `destroy` в Lockbox могут остаться секреты вида `connection-*` от Managed MySQL. На проект они не влияют; удалять их необязательно.

---

## Remote State

State хранится в Object Storage. В `providers.tf` backend объявлен без параметров:

```hcl
terraform {
  backend "s3" {}
}
```

Параметры задаются в локальном `backend.tfvars` (в Git не коммитится):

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

Ключи доступа к бакету — в `~/.aws/credentials`.

---

## Скриншоты

Каталог: [`screenshots/`](screenshots/).

| № | Описание | Файл |
|---|----------|------|
| 1 | Успешный `terraform apply` и сборка образа | [scr1_1.png](screenshots/scr1_1.png) |
| 2 | Публикация в Container Registry и запуск Ansible | [scr1_2.png](screenshots/scr1_2.png) |
| 3 | Ansible PLAY RECAP | [scr1_3.png](screenshots/scr1_3.png) |
| 4 | Проверка эндпоинтов через curl | [scr1_4.png](screenshots/scr1_4.png) |
| 5 | Приложение в браузере | [scr1_5.png](screenshots/scr1_5.png) |
| 6 | Ресурсы в каталоге Yandex Cloud | [scr1_6.png](screenshots/scr1_6.png) |
| 7 | Container Registry | [scr1_7.png](screenshots/scr1_7.png) |
| 8 | Remote state в Object Storage | [scr1_8.png](screenshots/scr1_8.png) |
| 9 | Lockbox | [scr1_9.png](screenshots/scr1_9.png) |
| 10 | Managed MySQL | [scr1_10.png](screenshots/scr1_10.png) |
| 11 | Каталог после destroy | [scr1_11.png](screenshots/scr1_11.png) |

### 1. Успешный `terraform apply` и сборка образа

![Terraform apply и Docker build](screenshots/scr1_1.png)

Сообщение `Apply complete`, outputs (IP, MySQL, Lockbox, Registry), затем сборка Docker-образа.

### 2. Публикация в Container Registry и запуск Ansible

![Публикация образа и Ansible](screenshots/scr1_2.png)

`skopeo copy` в `cr.yandex`, начало playbook на ВМ.

### 3. Ansible PLAY RECAP

![Ansible PLAY RECAP](screenshots/scr1_3.png)

Итог: `ok=11`, `failed=0`, проверка `/health` на localhost успешна.

### 4. Проверка эндпоинтов через curl

![curl /health / /requests](screenshots/scr1_4.png)

`/health` возвращает `{"status":"ok"}`, `/requests` — записи из MySQL.

### 5. Приложение в браузере

![Открытие приложения в браузере](screenshots/scr1_5.png)

Открытие сервиса по внешнему IP ВМ.

### 6. Ресурсы в каталоге Yandex Cloud

![Дашборд каталога с ресурсами](screenshots/scr1_6.png)

ВМ, VPC, MySQL, Registry, Lockbox, Object Storage.

### 7. Container Registry

![Container Registry web-app](screenshots/scr1_7.png)

Реестр `netology-final-registry`, репозиторий `web-app` с одним образом.

### 8. Remote state в Object Storage

![Бакет Object Storage](screenshots/scr1_8.png)

Бакет со state, префикс `terraform6/`.

### 9. Lockbox

![Секреты Lockbox](screenshots/scr1_9.png)

Секрет `netology-final-mysql-password` (задание 5*). Рядом — служебные `connection-*` от Managed MySQL.

### 10. Managed MySQL

![Кластер Managed MySQL](screenshots/scr1_10.png)

Кластер `netology-final-mysql`, MySQL 8.0, два хоста (HA), статус Alive.

### 11. Каталог после destroy

![Дашборд после удаления инфраструктуры](screenshots/scr1_11.png)

После `./scripts/destroy.sh` остались бакет state и служебные секреты Lockbox.

---

## Если что-то пошло не так

| Симптом | Решение |
|---------|---------|
| `PermissionDenied` при apply | `./scripts/setup-iam.sh` |
| `Registry not found` при push | установить skopeo |
| cloud-init не выполняется | первая строка шаблона должна быть `#cloud-config` |
| SSH denied для `yc-user` | подключаться как `ubuntu@...` |
| Контейнер не запустился | повторить `SKIP_TF=1 ./scripts/deploy.sh` |
| В ответе `/` нет IP | ожидаемо без `X-Real-IP`; проверить `/health` |
| `destroy` не удаляет Registry | сначала удалить образы через `yc` |
| State lock | `terraform force-unlock <LOCK_ID>` |
| Нет outputs / пустой Lockbox | сначала развернуть инфраструктуру: `./scripts/deploy.sh` |

На ВМ:

```bash
sudo cloud-init status
sudo cat /var/log/cloud-init-output.log
```

---

## Секреты и Git

В репозиторий **не** коммитятся:

- `terraform/terraform.tfvars`, `terraform/backend.tfvars`;
- `ansible/inventory/hosts.yml` (создаётся `deploy.sh`);
- `*.tfstate`, ключи service account.

В Git входит только шаблон `terraform.tfvars.example`. Перед push рекомендуется проверить `git status`.

---

## Как удалить ресурсы

```bash
./scripts/destroy.sh        # с подтверждением
./scripts/destroy.sh -y     # без подтверждения
```

Скрипт удаляет образы из Registry (иначе `terraform destroy` не сможет удалить непустой реестр), выполняет `terraform destroy` и удаляет локальный Ansible inventory.

Если state заблокирован:

```bash
cd terraform
terraform force-unlock <LOCK_ID>
```

---

## Чек-лист

- [x] Terraform: VPC, SG (22/80/443), ВМ, MySQL, Registry
- [x] Remote state в Object Storage + `use_lockfile`
- [x] Переменные без хардкода
- [x] cloud-init: Docker + docker-compose
- [x] Dockerfile multistage + публикация образа в Registry
- [x] FastAPI + Managed MySQL
- [x] Lockbox (5*)
- [x] Единая точка входа: `deploy.sh` (terraform + Ansible)
- [x] README.md

---

## Ссылки

**Yandex Cloud:** [VPC](https://yandex.cloud/ru/docs/vpc/) · [Compute](https://yandex.cloud/ru/docs/compute/) · [Managed MySQL](https://yandex.cloud/ru/docs/managed-mysql/) · [Container Registry](https://yandex.cloud/ru/docs/container-registry/) · [Lockbox](https://yandex.cloud/ru/docs/lockbox/) · [Object Storage](https://yandex.cloud/ru/docs/storage/)

**Terraform:** [Документация](https://developer.hashicorp.com/terraform/docs) · [Yandex Provider](https://terraform-provider.yandexcloud.net/)

**Docker:** [Dockerfile](https://docs.docker.com/reference/dockerfile/) · [Multi-stage builds](https://docs.docker.com/build/building/multi-stage/)

**Прочее:** [cloud-init](https://cloudinit.readthedocs.io/) · [Ansible](https://docs.ansible.com/) · [FastAPI](https://fastapi.tiangolo.com/)
