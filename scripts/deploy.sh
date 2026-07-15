#!/usr/bin/env bash
# =============================================================================
# scripts/deploy.sh — полное развёртывание проекта
# =============================================================================
#
# Единая точка входа:
#   1) terraform init + apply  (инфраструктура)
#   2) ожидание SSH на ВМ
#   3) docker build + push в Container Registry
#   4) Ansible: compose, pull, up на ВМ
#
# Использование:
#   ./scripts/deploy.sh              # полный цикл
#   ./scripts/deploy.sh [vm_ip]      # пропустить terraform, деплой на IP
#   SKIP_TF=1 ./scripts/deploy.sh    # только образ + Ansible (infra уже есть)
#
# Требования: terraform, yc, docker, ansible-playbook, skopeo (рекомендуется)
# Переменные: SSH_KEY=~/.ssh/yandex  SSH_USER=ubuntu  SKIP_TF=0|1

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="${SCRIPT_DIR}/.."
TF_DIR="${ROOT_DIR}/terraform"
ANSIBLE_DIR="${ROOT_DIR}/ansible"
APP_DIR="${ROOT_DIR}/app"

SSH_KEY="${SSH_KEY:-$HOME/.ssh/yandex}"
SSH_USER="${SSH_USER:-ubuntu}"
SKIP_TF="${SKIP_TF:-0}"

# -----------------------------------------------------------------------------
# terraform_infra — создать/обновить инфраструктуру
# -----------------------------------------------------------------------------
terraform_infra() {
  [[ -f "${TF_DIR}/terraform.tfvars" ]] || {
    echo "ERROR: нет ${TF_DIR}/terraform.tfvars"
    echo "  cp terraform.tfvars.example terraform.tfvars && заполните значения"
    exit 1
  }
  [[ -f "${TF_DIR}/backend.tfvars" ]] || {
    echo "ERROR: нет ${TF_DIR}/backend.tfvars (параметры Object Storage для state)"
    exit 1
  }

  echo "Terraform init"
  (cd "${TF_DIR}" && terraform init -backend-config=backend.tfvars -input=false)

  echo "Terraform apply"
  (cd "${TF_DIR}" && terraform apply -auto-approve -input=false)

  # Сброс возможного VM_IP из окружения — берём свежий output
  unset VM_IP || true
}

# -----------------------------------------------------------------------------
# wait_for_ssh — ВМ после apply ещё загружается (cloud-init)
# -----------------------------------------------------------------------------
wait_for_ssh() {
  local ip="$1"
  local retries="${SSH_WAIT_RETRIES:-36}"   # ~3 мин (36 * 5s)
  local i

  echo "Waiting for SSH ${SSH_USER}@${ip}"
  for ((i = 1; i <= retries; i++)); do
    if ssh -i "${SSH_KEY}" \
      -o StrictHostKeyChecking=no \
      -o UserKnownHostsFile=/dev/null \
      -o ConnectTimeout=5 \
      -o BatchMode=yes \
      "${SSH_USER}@${ip}" "echo ok" >/dev/null 2>&1; then
      echo "SSH ready (${i}/${retries})"
      return 0
    fi
    sleep 5
  done

  echo "ERROR: SSH ${SSH_USER}@${ip} не отвечает. Проверьте ключ и SG (порт 22)."
  exit 1
}

# -----------------------------------------------------------------------------
# load_deploy_vars — параметры из Terraform state и Lockbox
# -----------------------------------------------------------------------------
load_deploy_vars() {
  VM_IP="${VM_IP:-$(cd "${TF_DIR}" && terraform output -raw web_external_ip)}"

  REGISTRY_ID=$(cd "${TF_DIR}" && terraform output -raw container_registry_id)
  IMAGE=$(cd "${TF_DIR}" && terraform output -raw container_image)
  IMAGE_TAG="${IMAGE##*:}"

  MYSQL_HOST=$(cd "${TF_DIR}" && terraform output -raw mysql_host)
  MYSQL_DB=$(cd "${TF_DIR}" && terraform output -raw mysql_database)
  MYSQL_USER=$(cd "${TF_DIR}" && terraform output -raw mysql_user)

  local lockbox_id secret_name
  lockbox_id=$(cd "${TF_DIR}" && terraform output -json lockbox_secret_id 2>/dev/null \
    | python3 -c 'import json,sys
try:
  v=json.load(sys.stdin)
  print(v if isinstance(v,str) else "")
except Exception:
  print("")' || true)

  MYSQL_PASSWORD=""
  if [[ -n "${lockbox_id}" && ${#lockbox_id} -le 50 ]]; then
    MYSQL_PASSWORD=$(yc lockbox payload get --id "${lockbox_id}" --key password 2>/dev/null || true)
  fi

  if [[ -z "${MYSQL_PASSWORD}" ]]; then
    secret_name=$(yc lockbox secret list --format json 2>/dev/null \
      | python3 -c 'import json,sys
try:
  secrets=json.load(sys.stdin) or []
except Exception:
  secrets=[]
for s in secrets:
  name=s.get("name") or ""
  if name.endswith("mysql-password"):
    print(name); break' || true)
    if [[ -n "${secret_name}" ]]; then
      MYSQL_PASSWORD=$(yc lockbox payload get --name "${secret_name}" --key password 2>/dev/null || true)
    fi
  fi

  if [[ -z "${MYSQL_PASSWORD}" ]]; then
    MYSQL_PASSWORD=$(cd "${TF_DIR}" && terraform show -json 2>/dev/null | python3 -c '
import json,sys
def find_user(mod):
    if not isinstance(mod, dict):
        return None
    for r in mod.get("resources") or []:
        if r.get("type") == "yandex_mdb_mysql_user":
            p=(r.get("values") or {}).get("password")
            if p: return p
    for c in mod.get("child_modules") or []:
        p=find_user(c)
        if p: return p
    return None
try:
    data=json.load(sys.stdin)
except Exception:
    sys.exit(0)
root=(data.get("values") or {}).get("root_module") or {}
print(find_user(root) or "")
' || true)
  fi

  [[ -n "${MYSQL_PASSWORD}" ]] || {
    echo "ERROR: cannot read MySQL password from Lockbox or terraform state"
    echo "Check: terraform output lockbox_secret_id && yc lockbox secret list"
    exit 1
  }
}

# -----------------------------------------------------------------------------
# build_and_push — задание 3: сборка и публикация образа
# -----------------------------------------------------------------------------
build_and_push() {
  local image="cr.yandex/${REGISTRY_ID}/web-app:${IMAGE_TAG}"

  # Удаление локальных образов cr.yandex/*, чтобы push не ссылался на старый registry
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
    # skopeo: надёжный push в Yandex Container Registry
    skopeo copy "docker-daemon:${image}" "docker://${image}" \
      --dest-username iam --dest-password "${iam_token}"
  else
    echo "WARN: install skopeo if docker push fails"
    docker push "${image}"
  fi
  echo "Pushed: ${image}"
}

# -----------------------------------------------------------------------------
# ansible_deploy — задание 4: контейнер на ВМ
# -----------------------------------------------------------------------------
ansible_deploy() {
  command -v ansible-playbook >/dev/null 2>&1 || {
    echo "ERROR: ansible-playbook not found. Install: sudo apt install ansible"
    exit 1
  }

  echo "Ansible deploy to ${VM_IP} (${SSH_USER}) image=${IMAGE}"

  mkdir -p "${ANSIBLE_DIR}/inventory"
  cat > "${ANSIBLE_DIR}/inventory/hosts.yml" <<EOF
all:
  hosts:
    web:
      ansible_host: ${VM_IP}
      ansible_user: ${SSH_USER}
      ansible_ssh_private_key_file: ${SSH_KEY}
EOF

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
# Аргумент = явный IP ⇒ только app-деплой (infra уже есть)
if [[ -n "${1:-}" ]]; then
  export VM_IP="$1"
  SKIP_TF=1
fi

if [[ "${SKIP_TF}" != "1" ]]; then
  echo "=== 1/4 Terraform apply ==="
  terraform_infra
else
  echo "=== 1/4 Terraform skipped (SKIP_TF=1) ==="
fi

echo "=== 2/4 Load outputs ==="
load_deploy_vars
wait_for_ssh "${VM_IP}"

echo "=== 3/4 Build and push ==="
build_and_push

echo "=== 4/4 Ansible deploy ==="
ansible_deploy

echo "=== Done: curl http://${VM_IP}/health ==="
