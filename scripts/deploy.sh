#!/usr/bin/env bash
# =============================================================================
# scripts/deploy.sh — единственная точка развёртывания приложения
# =============================================================================
#
# Запускать ПОСЛЕ успешного terraform apply.
#
# Шаг 1: build_and_push()
#   - docker build из app/
#   - push в Yandex Container Registry (skopeo copy)
#
# Шаг 2: ansible_deploy()
#   - читает terraform output + Lockbox
#   - генерирует ansible/inventory/hosts.yml
#   - ansible-playbook ansible/playbooks/deploy.yml
#
# Использование:
#   ./scripts/deploy.sh [vm_ip]
#
# Требования: docker, yc, skopeo (рекомендуется), ansible-playbook
# Переменные: SSH_KEY=~/.ssh/yandex  SSH_USER=ubuntu  VM_IP=<ip>

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="${SCRIPT_DIR}/.."
TF_DIR="${ROOT_DIR}/terraform"
ANSIBLE_DIR="${ROOT_DIR}/ansible"
APP_DIR="${ROOT_DIR}/app"

# -----------------------------------------------------------------------------
# load_deploy_vars — параметры из Terraform state и Lockbox
# -----------------------------------------------------------------------------
load_deploy_vars() {
  # IP ВМ: аргумент, env VM_IP или terraform output
  VM_IP="${VM_IP:-$(cd "${TF_DIR}" && terraform output -raw web_external_ip)}"
  SSH_KEY="${SSH_KEY:-$HOME/.ssh/yandex}"
  SSH_USER="${SSH_USER:-ubuntu}"   # на Ubuntu-образе YC ключ часто у ubuntu

  REGISTRY_ID=$(cd "${TF_DIR}" && terraform output -raw container_registry_id)
  IMAGE=$(cd "${TF_DIR}" && terraform output -raw container_image)
  IMAGE_TAG="${IMAGE##*:}"

  MYSQL_HOST=$(cd "${TF_DIR}" && terraform output -raw mysql_host)
  MYSQL_DB=$(cd "${TF_DIR}" && terraform output -raw mysql_database)
  MYSQL_USER=$(cd "${TF_DIR}" && terraform output -raw mysql_user)

  # Пароль: Lockbox (задание 5*) или terraform show -json
  local lockbox_id
  lockbox_id=$(cd "${TF_DIR}" && terraform output -raw lockbox_secret_id 2>/dev/null || true)
  if [[ -n "${lockbox_id}" && "${lockbox_id}" != "null" ]]; then
    MYSQL_PASSWORD=$(yc lockbox payload get --id "${lockbox_id}" --key password)
  else
    MYSQL_PASSWORD=$(cd "${TF_DIR}" && terraform show -json | python3 -c "
import json, sys
def find_user(mod):
    for r in mod.get('resources', []):
        if r.get('type') == 'yandex_mdb_mysql_user':
            return r['values']['password']
    for c in mod.get('child_modules', []):
        p = find_user(c)
        if p: return p
for m in json.load(sys.stdin)['values']['root_module'].get('child_modules', []):
    p = find_user(m)
    if p:
        print(p)
        break
")
  fi
  [[ -n "${MYSQL_PASSWORD}" ]] || { echo "ERROR: cannot read MySQL password"; exit 1; }
}

# -----------------------------------------------------------------------------
# build_and_push — задание 3: сборка и публикация образа
# -----------------------------------------------------------------------------
build_and_push() {
  local image="cr.yandex/${REGISTRY_ID}/web-app:${IMAGE_TAG}"

  # Очистка старых cr.yandex/* — иначе push ссылается на удалённый registry
  mapfile -t OLD < <(docker images --format '{{.Repository}}:{{.Tag}}' | grep '^cr\.yandex/' || true)
  ((${#OLD[@]})) && docker rmi -f "${OLD[@]}" 2>/dev/null || true

  echo "Building ${image}"
  docker build --no-cache --provenance=false -t "${image}" "${APP_DIR}"

  echo "Authenticating to cr.yandex"
  local iam_token docker_cfg
  iam_token=$(yc iam create-token)
  docker_cfg=$(mktemp -d)
  export DOCKER_CONFIG="${docker_cfg}"
  trap 'rm -rf "${docker_cfg}"' RETURN
  echo "${iam_token}" | docker login --username iam --password-stdin cr.yandex

  echo "Pushing ${image}"
  if command -v skopeo >/dev/null 2>&1; then
    # skopeo обходит ошибку docker push "Registry ... not found"
    skopeo copy "docker-daemon:${image}" "docker://${image}" \
      --dest-username iam --dest-password "${iam_token}"
  else
    echo "WARN: install skopeo if docker push fails"
    docker push "${image}"
  fi
  echo "Pushed: ${image}"
}

# -----------------------------------------------------------------------------
# ansible_deploy — деплой на ВМ и запуск контейнера (задание 4)
# -----------------------------------------------------------------------------
ansible_deploy() {
  command -v ansible-playbook >/dev/null 2>&1 || {
    echo "ERROR: ansible-playbook not found. Install: sudo apt install ansible"
    exit 1
  }

  echo "Ansible deploy to ${VM_IP} (${SSH_USER}) image=${IMAGE}"

  # Динамический inventory (в .gitignore)
  cat > "${ANSIBLE_DIR}/inventory/hosts.yml" <<EOF
all:
  hosts:
    web:
      ansible_host: ${VM_IP}
      ansible_user: ${SSH_USER}
      ansible_ssh_private_key_file: ${SSH_KEY}
EOF

  # Extra-vars с секретами — временный файл, chmod 600
  local vars_file
  vars_file=$(mktemp)
  chmod 600 "${vars_file}"
  trap 'rm -f "${vars_file}"' RETURN

  cat > "${vars_file}" <<EOF
container_image: "${IMAGE}"
db_host: "${MYSQL_HOST}"
db_name: "${MYSQL_DB}"
db_user: "${MYSQL_USER}"
db_password: "${MYSQL_PASSWORD}"
EOF

  export ANSIBLE_CONFIG="${ANSIBLE_DIR}/ansible.cfg"
  ansible-playbook "${ANSIBLE_DIR}/playbooks/deploy.yml" -e "@${vars_file}"
}

# --- main ---
[[ -n "${1:-}" ]] && export VM_IP="$1"
load_deploy_vars

echo "=== 1/2 Build and push ==="
build_and_push

echo "=== 2/2 Ansible deploy ==="
ansible_deploy

echo "=== Done: curl http://${VM_IP}/health ==="
